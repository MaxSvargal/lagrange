defmodule Lagrange.Loop.SlotDeps do
  @moduledoc """
  Brings each git dependency checked out under a checkout's `deps/` to the
  commit its `mix.lock` names (`coding-loop/FR-2241`) and each hex package to
  its version (`coding-loop/FR-12490`), before a turn and before the check
  behind it: from a local source that holds it, else by the runner's own
  `mix deps.get`. A dependency `deps/` lacks is left to the preparation. What
  the runner wrote there is shared with the pool group (`Slot.share/2`), so a
  turn run as a pool user writes it (`coding-loop/FR-10196`). First each dangling link of the
  checkout's build roots is pointed at its own `deps/` (`Gatehouse.OpenSpec.Warm.relink/1`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Clone, DepsOwn}
  alias Gatehouse.OpenSpec.{DepsCache, Warm}
  alias Lagrange.Loop.{Git, Prepared, Slot}

  require Logger

  @type action :: :keep | {:local, Path.t()} | :fetch

  @doc """
  The action for one dependency: `locked` is the commit or version the lock
  names, `held` the one `deps/` holds, `source` the first local checkout
  holding `locked`, or nil.
  """
  @spec action(String.t(), String.t() | nil, Path.t() | nil) :: action()
  def action(locked, locked, _source), do: :keep
  def action(_locked, _held, nil), do: :fetch
  def action(_locked, _held, source), do: {:local, source}

  @doc """
  The checkouts whose `deps/` may hold a locked commit for `dir`: `root`,
  the other slots of `dir`'s pool and the seeds under `warm`.
  """
  @spec sources(Path.t(), Path.t(), Path.t() | nil) :: [Path.t()]
  def sources(dir, root, warm) do
    slots = if Slot.slot?(dir), do: Path.wildcard(Path.join(Path.dirname(dir), "*")), else: []
    seeds = if warm, do: Path.wildcard(Path.join(warm, "*")), else: []
    dirs = Enum.filter([root | slots ++ seeds], &File.dir?(Path.join(&1, "deps")))
    Enum.uniq(Enum.map(dirs, &Path.expand/1)) -- [Path.expand(dir)]
  end

  @doc """
  Brings `dir`'s dependencies to its `mix.lock`: `{:ok, synced}`, one
  `%{"name", "from", "to", "via"}` per dependency moved (`via` the source's
  path or `deps.get`), or `{:error, reason}` naming each one still off the
  lock. Options: `:sources` (`sources/3`) and `:fetch`, `fn dir -> :ok | {:error, reason} end`
  run when a dependency has no local source, by default `mix deps.get`.
  """
  @spec sync(Path.t(), keyword()) :: {:ok, [map()]} | {:error, String.t()}
  def sync(dir, opts \\ []) do
    relinked(dir)

    case behind(dir) do
      [] -> {:ok, []}
      stale -> bring(dir, stale, opts)
    end
  end

  # `coding-loop/FR-10191`: a build link into a deps cache that is gone reaches the slot's own `deps/`.
  defp relinked(dir) do
    case Warm.relink(dir) do
      [] ->
        :ok

      links ->
        Logger.info("slot #{dir}: repointed #{length(links)} dangling build link(s) at its deps/")
    end
  end

  # testing/FR-1109: the shared cache is never written; the slot moves its own copy.
  defp bring(dir, stale, opts) do
    DepsCache.own(dir)
    sources = opts[:sources] || []

    moved =
      for dep <- stale do
        source = Enum.find(sources, &has?(dep.kind, Path.join([&1, "deps", dep.name]), dep.to))

        case action(dep.to, dep.from, source) do
          {:local, source} ->
            {dep, local(dep.kind, dir, dep, Path.join([source, "deps", dep.name]))}

          :fetch ->
            {dep, nil}
        end
      end

    fetch = if Enum.any?(moved, &(elem(&1, 1) == nil)), do: (opts[:fetch] || (&deps_get/1)).(dir)
    Slot.share(dir)

    case behind(dir) do
      [] ->
        {:ok, for({dep, via} <- moved, do: synced(dep, via || "deps.get"))}

      left ->
        {:error,
         "deps/ is off mix.lock after the local fetch and the refetch: " <>
           Enum.map_join(
             left,
             ", ",
             &"#{&1.name} holds #{&1.from || "nothing"}, locked #{&1.to}"
           ) <>
           tail(fetch)}
    end
  end

  defp synced(dep, via),
    do: %{"name" => dep.name, "from" => dep.from, "to" => dep.to, "via" => via}

  defp local(:git, dir, dep, repo) do
    checkout = Path.join([dir, "deps", dep.name])

    with {:ok, _} <- dep_git(checkout, ["fetch", "-q", repo, dep.to]),
         {:ok, _} <- dep_git(checkout, ["checkout", "-q", "--detach", dep.to]),
         do: repo,
         else: (_ -> nil)
  end

  # Copied beside the package and moved into its place, so a copy cut short leaves the old
  # one. A new `.fetch` makes mix build the package again: the copy keeps its source's times.
  defp local(:hex, dir, dep, package) do
    held = Path.join([dir, "deps", dep.name])
    copy = Path.join([dir, "deps", ".#{dep.name}-to-lock"])
    File.rm_rf!(copy)

    with {_, 0} <- Clone.copy(package, copy),
         true <- DepsOwn.hex_version(copy) == dep.to do
      File.touch!(Path.join(copy, ".fetch"))
      File.rm_rf!(held)
      File.rename!(copy, held)
      package
    else
      _ ->
        File.rm_rf!(copy)
        nil
    end
  end

  defp deps_get(dir) do
    case Prepared.run_mix(["mix", "deps.get"], dir, [{"MIX_ENV", "test"}]) do
      {_, 0} -> :ok
      {out, status} -> {:error, "mix deps.get exited #{status}: " <> last(out)}
    end
  end

  defp tail({:error, reason}) when is_binary(reason), do: "; " <> reason
  defp tail({:error, reason}), do: "; " <> inspect(reason, limit: 10)
  defp tail(_), do: ""

  defp last(out), do: out |> String.split("\n", trim: true) |> List.last("")

  @doc """
  The dependencies of `dir` that `deps/` holds off its `mix.lock`:
  `%{name, kind, from, to}` each, `kind` `:git` (commits) or `:hex` (versions).
  """
  @spec behind(Path.t()) :: [
          %{name: String.t(), kind: :git | :hex, from: String.t() | nil, to: String.t()}
        ]
  def behind(dir) do
    for {name, kind, to} <- locked(dir),
        checkout = Path.join([dir, "deps", name]),
        File.dir?(checkout),
        held <- [held(kind, checkout)],
        held != to,
        do: %{name: name, kind: kind, from: held, to: to}
  end

  defp locked(dir) do
    with {:ok, text} <- File.read(Path.join(dir, "mix.lock")),
         {:ok, {:%{}, _, pairs}} <- Code.string_to_quoted(text, emit_warnings: false) do
      for {name, {:{}, _, [kind, _source, to | _]}} <- pairs,
          kind in [:git, :hex] and is_binary(to),
          do: {to_string(name), kind, to}
    else
      _ -> []
    end
  end

  defp held(:git, checkout), do: head(checkout)
  defp held(:hex, checkout), do: DepsOwn.hex_version(checkout)

  defp head(checkout) do
    case dep_git(checkout, ["rev-parse", "--verify", "--quiet", "HEAD"]) do
      {:ok, rev} -> rev
      {:error, _} -> nil
    end
  end

  defp has?(:hex, package, version), do: DepsOwn.hex_version(package) == version

  defp has?(:git, repo, rev),
    do:
      File.dir?(repo) and match?({:ok, _}, dep_git(repo, ["cat-file", "-e", rev <> "^{commit}"]))

  defp dep_git(checkout, args), do: Git.run(checkout, ["--git-dir=.git" | args])
end
