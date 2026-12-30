defmodule Lagrange.Loop.MixAlias do
  @moduledoc """
  The `lagrange.loop` alias a project's `mix.exs` loads before its
  dependencies compile (`coding-loop/FR-509`):

      Code.require_file("deps/lagrange_loop/priv/mix/loop_alias.exs", __DIR__)
      # in project/0: aliases: Lagrange.Loop.MixAlias.aliases() ++ [...]

  Mix checks the dependencies under the build lock before it can load a
  task a dependency defines, and recompiles every path dependency there, so
  each loop command waits on any compile of the checkout. A read-only
  command (`status`, `inbox`, `log`, `results`, `roadmap`, `metrics`,
  `sessions`) on a current build, where no path dependency has a source
  newer than its compile manifest, loads the code paths without that check
  and runs without the lock. `reap`, a run unit's stop step, and `help` load the
  build as it is, stale or not, and never take the lock. Any other command, or a
  stale build, goes the usual way.

  `lagrange.focus` loads the build in place and compiles only when the task is
  not built (`coding-loop/FR-10458`): it builds nothing itself, and a turn as a
  pool account cannot recompile a slot another account built.
  """

  @read_only ~w(status inbox log results roadmap metrics sessions)
  @lockless ~w(reap help)

  @doc "The alias rows: `lagrange.loop` and `lagrange.focus`."
  @spec aliases() :: keyword()
  def aliases, do: ["lagrange.loop": &loop/1, "lagrange.focus": &focus/1]

  @doc false
  @spec focus([String.t()]) :: term()
  def focus(args) do
    Mix.Task.run("loadpaths", ["--no-deps-check", "--no-compile"])
    Code.ensure_loaded?(Mix.Tasks.Lagrange.Focus) || Mix.Task.run("deps.loadpaths")
    Mix.Task.run("lagrange.focus", args)
  end

  @doc false
  @spec loop([String.t()]) :: term()
  def loop([command | _] = args) when command in @lockless do
    Mix.Task.run("loadpaths", ["--no-deps-check", "--no-compile"])
    Code.ensure_loaded?(Mix.Tasks.Lagrange.Loop) || Mix.Task.run("deps.loadpaths")
    Mix.Task.run("lagrange.loop", args)
  end

  def loop(args) do
    if read_only?(args) and stale(path_deps(), Mix.Project.build_path()) == [] do
      Mix.Task.run("loadpaths", ["--no-deps-check"])
      apply(Mix.Tasks.Lagrange.Loop, :command, [args, [read_only: true]])
    else
      Mix.Task.run("lagrange.loop", args)
    end
  end

  @doc "Whether `args` name a loop command that only reads."
  @spec read_only?([String.t()]) :: boolean()
  def read_only?(["sessions" | rest]), do: Enum.all?(rest, &String.starts_with?(&1, "-"))
  def read_only?([command | _]), do: command in @read_only
  def read_only?([]), do: false

  @doc """
  The apps of `deps` (`[{app, dir}]`) whose `mix.exs`, `lib/` or `src/`
  holds a file or directory not older than the app's compile manifest
  under `build`, by the second, or that have no manifest.
  """
  @spec stale([{atom(), Path.t()}], Path.t()) :: [atom()]
  def stale(deps, build) do
    for {app, dir} <- deps,
        manifest = Path.join([build, "lib", to_string(app), ".mix", "compile.elixir"]),
        stale?(dir, manifest),
        do: app
  end

  defp stale?(dir, manifest) do
    case File.stat(manifest, time: :posix) do
      {:ok, %{mtime: built}} ->
        ["mix.exs", "lib", "lib/**/*", "src", "src/**/*"]
        |> Enum.flat_map(&Path.wildcard(Path.join(dir, &1), match_dot: true))
        |> Enum.any?(&newer?(&1, built))

      {:error, _} ->
        true
    end
  end

  defp newer?(path, built) do
    case File.lstat(path, time: :posix) do
      {:ok, %{mtime: mtime}} -> mtime >= built
      {:error, _} -> true
    end
  end

  defp path_deps do
    scms = Mix.Project.deps_scms()

    for {app, dir} <- Mix.Project.deps_paths(), scms[app] == Mix.SCM.Path, do: {app, dir}
  end
end
