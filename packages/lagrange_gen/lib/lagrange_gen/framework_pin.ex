defmodule LagrangeGen.FrameworkPin do
  @moduledoc """
  Whether a product's Lagrange pin is on the framework's `main` (`platform/FR-277`).
  The framework checkout's `origin main` is fetched first; when that fails the
  existing `origin/main` is read and the answer says so.
  """
  @moduledoc tier: :internal

  @type answer :: {:ok, String.t() | nil} | {:off_main, [String.t()], String.t() | nil}

  @doc "The commit the `mix.lock` under `root` pins Lagrange to, or `:path` when it pins none."
  @spec locked(Path.t()) :: {:git, String.t()} | :path
  def locked(root) do
    case Map.get(Mix.Dep.Lock.read(Path.join(root, "mix.lock")), :lagrange) do
      {:git, _url, sha, _opts} -> {:git, sha}
      _path_or_none -> :path
    end
  end

  @doc """
  Checks `ref` against `origin/main` of the framework `checkout`: `{:ok, note}`, or
  `{:off_main, branches, note}` naming the remote branches that hold `ref`. `note`
  names a failed fetch.
  """
  @spec check(Path.t(), String.t()) :: answer()
  def check(checkout, ref) do
    note =
      case git(checkout, ["fetch", "--quiet", "origin", "main"]) do
        {:ok, _out} -> nil
        :error -> "fetching origin main failed, so the existing origin/main was read"
      end

    if on_main?(checkout, ref),
      do: {:ok, note},
      else: {:off_main, branches(checkout, ref), note}
  end

  @doc "The warning or failure text of an `{:off_main, branches, note}` answer for `ref`."
  @spec message(String.t(), [String.t()], String.t() | nil) :: String.t()
  def message(ref, branches, note) do
    held =
      case branches do
        [] -> "no branch of the framework's origin holds it"
        _some -> "it is on " <> Enum.join(branches, ", ")
      end

    "the Lagrange pin #{ref} is not on the framework's main (origin/main): #{held}. " <>
      "Merge it into main and pin a commit of main" <> if(note, do: " (#{note})", else: "")
  end

  defp on_main?(checkout, ref),
    do: match?({:ok, _out}, git(checkout, ["merge-base", "--is-ancestor", ref, "origin/main"]))

  defp branches(checkout, ref) do
    git(checkout, ["fetch", "--quiet", "origin"])

    case git(checkout, ["branch", "-r", "--contains", ref, "--format=%(refname:short)"]) do
      {:ok, out} -> out |> String.split("\n", trim: true) |> Enum.map(&String.trim/1)
      :error -> []
    end
  end

  defp git(checkout, args) do
    case System.cmd("git", ["-C", checkout | args],
           env: [{"GIT_TERMINAL_PROMPT", "0"}],
           stderr_to_stdout: true
         ) do
      {out, 0} -> {:ok, out}
      {_out, _status} -> :error
    end
  end
end

if Code.ensure_loaded?(Gatehouse.Check) do
  defmodule LagrangeGen.FrameworkPin.Check do
    @moduledoc """
    `LagrangeGen.FrameworkPin` as the `framework_pin` gate step of a product
    (`platform/FR-277`): a Lagrange pin that the framework's `origin/main` does
    not hold fails the step; a path pin passes.
    """
    @moduledoc tier: :public
    @behaviour Gatehouse.Check

    alias LagrangeGen.FrameworkPin

    @impl Gatehouse.Check
    def blocking?, do: true

    @impl Gatehouse.Check
    def findings(root) do
      with {:git, sha} <- FrameworkPin.locked(root),
           {:off_main, branches, note} <- FrameworkPin.check(checkout(root), sha) do
        [
          struct(Gatehouse.Finding,
            rule: "framework_pin",
            file: "mix.lock",
            message: FrameworkPin.message(sha, branches, note),
            blocking: true
          )
        ]
      else
        _path_or_on_main -> []
      end
    end

    # ⚠️ The loaded project's deps are the product's only when the root is that project.
    defp checkout(root) do
      if Path.expand(root) == File.cwd!(),
        do: Map.get(Mix.Project.deps_paths(), :lagrange, Path.join(root, "deps/lagrange")),
        else: Path.join(root, "deps/lagrange")
    end
  end
end
