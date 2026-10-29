defmodule Lagrange.Hosting.Publish.TierClassifier do
  @moduledoc """
  Plans the application tier for one deployment from the shape of its diff and
  the capability of its mechanism.

  Three tiers, named as `Lagrange.Hosting.Deployment`'s `tier` constraint names
  them: `:reload` replaces changed modules in the running node, `:restart`
  restarts the application behind a drain, `:replace` provisions a new sandbox.
  The customer is never asked to choose.

  ## It reads structure, and it never parses an AST to decide

  It looks at changed **paths** and greps changed **contents** for `defstruct`,
  `use Application`, `use Supervisor`, `child_spec(`, NIF loading and
  `@on_load`. Diffing ASTs to judge whether state shape changed can be silently
  wrong and corrupt live process state; a grep over-reports and costs seconds.

  ## Every uncertainty resolves upward

  An unrecognised path, missing new contents, a deletion, a rename, a template
  with no module to name — each **leaves** the reload tier, and the reason names
  the uncertainty. No branch answers `:reload` because it ran out of checks.

  ## The mechanism floor is not keyed on the diff

  A mechanism that cannot reload modules has **no reload tier at all**,
  whatever the diff. "Can reload" means it exports `call/5`, as
  `ExSandbox.Mechanism.Beam` does: a reload is `:code.purge/1` plus
  `:code.load_binary/3` routed through it, so the check needs no list of
  mechanism names.

  ## The reason is produced here, always

  `Deployment`'s `tier_reason` is not null. It is returned beside the tier from
  the same decision, so a caller cannot re-derive a sentence that disagrees.
  """

  defmodule Change do
    @moduledoc """
    One file an artifact differs from the pinned artifact in.

    `source` is the **new** contents, or `nil` where they could not be read —
    which is not an error here, it is the input that makes the classifier fail
    upward. `status` is what git says happened to the
    path.
    """

    @enforce_keys [:path]
    defstruct [:path, :source, status: :modified]

    @type status :: :added | :modified | :deleted | :renamed

    @type t :: %__MODULE__{
            path: String.t(),
            source: String.t() | nil,
            status: status()
          }
  end

  alias Lagrange.Hosting.Publish.TierClassifier.Change

  # Cheapest first. The order is the comparison: the planned tier is the
  # highest any single changed file demands, and the mechanism floor raises the
  # whole answer rather than any one file's.
  @tiers [:reload, :restart, :replace]

  @typedoc "The tier a deployment applies at, matching `Deployment`'s constraint."
  @type tier :: :reload | :restart | :replace

  @doc """
  The tier a deployment applies at and the reason it was chosen.

  `mechanism` is the module backing the target environment's stack, as resolved
  by `Lagrange.Hosting.Registry.fetch!/1`. `changes` are the files this artifact
  differs from the pinned one in.
  """
  @spec classify(module(), [Change.t()]) :: {tier(), String.t()}
  def classify(mechanism, changes) when is_atom(mechanism) and is_list(changes) do
    {tier, reason} = from_diff(changes)

    if tier == :reload and not reloads_modules?(mechanism) do
      {:restart,
       "this environment's mechanism (#{inspect(mechanism)}) cannot reload modules into a " <>
         "running node, so there is no reload tier here whatever the diff contains"}
    else
      {tier, reason}
    end
  end

  @doc """
  Whether `mechanism` can reload modules into a running node.

  Read off `call/5` rather than off a name: that function is how a reload gets
  `:code.load_binary/3` into the sandbox, so a mechanism that does not export
  it cannot perform the tier.
  """
  @spec reloads_modules?(module()) :: boolean()
  def reloads_modules?(mechanism) when is_atom(mechanism) do
    Code.ensure_loaded?(mechanism) and function_exported?(mechanism, :call, 5)
  end

  defp from_diff([]) do
    # Not an error and not a refusal. Re-publishing an unchanged workspace is
    # an ordinary press; there is simply nothing
    # a reload would have to carry.
    {:reload, "the artifact is identical to the pinned one, so no module changes"}
  end

  defp from_diff(changes) do
    changes
    |> Enum.map(&demand/1)
    |> Enum.max_by(fn {tier, _reason} -> Enum.find_index(@tiers, &(&1 == tier)) end)
  end

  # ── what one changed file demands ──────────────────────────────────────

  defp demand(%Change{status: status, path: path}) when status in [:deleted, :renamed] do
    {:restart,
     "#{path} was #{status}, and the reload tier can only load a module in, never take one out"}
  end

  defp demand(%Change{source: source, path: path}) when not is_binary(source) do
    {:restart,
     "the new contents of #{path} could not be read, so the tier cannot be lowered below restart"}
  end

  defp demand(%Change{path: path, source: source} = change) do
    cond do
      String.valid?(source) == false ->
        {:restart,
         "#{path} is not readable as text, so what it changes cannot be categorised and the " <>
           "tier cannot be lowered below restart"}

      dependency_manifest?(path) ->
        {:replace, "#{path} changes the dependency list, which a running node cannot take on"}

      native_source?(path) ->
        {:replace, "#{path} is native code, and a loaded NIF outlives the application"}

      configuration?(path) ->
        {:restart, "#{path} is configuration, which is read when the application starts"}

      elixir_source?(path) ->
        elixir_demand(change)

      template?(path) ->
        {:restart,
         "#{path} is a template, which has no module of its own for the reload tier to name"}

      static_asset?(path) ->
        {:reload, "#{path} is a static asset, served from the checkout rather than from a module"}

      true ->
        {:restart,
         "#{path} is not a kind of file this classifier reads, so what it changes cannot be " <>
           "categorised and the tier cannot be lowered below restart"}
    end
  end

  defp elixir_demand(%Change{path: path, source: source}) do
    cond do
      marker?(source, ["@on_load", ":erlang.load_nif", "load_nif("]) ->
        {:replace, "#{path} loads native code, and a loaded NIF outlives the application"}

      marker?(source, ["use Application", "use Supervisor", "child_spec("]) ->
        {:restart, "#{path} touches the supervision tree"}

      marker?(source, ["defstruct"]) ->
        {:restart,
         "#{path} defines a struct, and a running process may be holding the old shape of it"}

      true ->
        {:reload, "#{path} changes module bodies only"}
    end
  end

  # ── the structural reads, each one a path or a substring ───────────────

  defp marker?(source, markers), do: Enum.any?(markers, &String.contains?(source, &1))

  defp dependency_manifest?(path), do: Path.basename(path) in ["mix.exs", "mix.lock"]

  defp native_source?(path) do
    Path.extname(path) in [".c", ".h", ".cpp", ".cc", ".rs", ".zig"] or
      Path.basename(path) in ["Makefile", "Cargo.toml", "Cargo.lock"] or
      segment?(path, "c_src") or segment?(path, "native")
  end

  defp configuration?(path) do
    segment?(path, "config") or segment?(path, "rel") or
      Path.basename(path) in ["Dockerfile", ".env", "runtime.exs"]
  end

  defp elixir_source?(path), do: Path.extname(path) in [".ex", ".exs"]

  defp template?(path), do: Path.extname(path) in [".heex", ".eex", ".leex"]

  defp static_asset?(path) do
    segment?(path, "assets") or String.starts_with?(path, "priv/static/") or
      segment?(path, "static")
  end

  defp segment?(path, segment), do: segment in Path.split(path)
end
