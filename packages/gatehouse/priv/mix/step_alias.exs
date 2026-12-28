defmodule Gatehouse.StepAlias do
  @moduledoc """
  The `gatehouse.step` and `lagrange.loop` aliases a project's `mix.exs` loads before its
  dependencies compile:

      Code.require_file("deps/gatehouse/priv/mix/step_alias.exs", __DIR__)
      # in project/0: aliases: Gatehouse.StepAlias.aliases() ++ [...]

  Mix compiles stale dependencies before it can load a task a dependency
  defines, and that compile prints to stdout: `==> dep` headers, a C build's
  `CC` and `LD` lines. `mix gatehouse.step NAME --format json` promises one
  JSON object on stdout, so the alias runs that compile with its output on
  stderr, then the task. `mix lagrange.loop mcp` promises protocol frames
  only on stdout (`coding-loop/FR-513`), so its alias does the same.

  A run of commit guards only loads the build in place and compiles nothing
  (`testing/FR-9166`), and so does `mix gatehouse.openspec.task`, a text
  check of `tasks.md` (`testing/FR-12193`); with no built Gatehouse it compiles as above and says how much.
  A build a killed compile left half written is no built Gatehouse: Mix trusts its manifest and
  never writes the lost files again, so that package is compiled anew.
  """

  @guards ~w(readonly test_integrity task_ledger)

  @doc "The alias rows: each runs the dependency compile on stderr, then its task."
  @spec aliases() :: keyword()
  def aliases,
    do: ["gatehouse.step": &step/1, "lagrange.loop": &loop/1, "gatehouse.openspec.task": &task/1]

  @doc false
  @spec step([String.t()]) :: term()
  def step([names | _] = args) when is_binary(names) do
    guards = String.split(names, ",", trim: true)

    if guards != [] and guards -- @guards == [] do
      Mix.Task.run("loadpaths", ["--no-deps-check", "--no-compile"])
      built?(Mix.Tasks.Gatehouse.Step) || compile_before(names)
      Mix.Task.run("gatehouse.step", args)
    else
      step_compiled(args)
    end
  end

  def step(args), do: step_compiled(args)

  @doc false
  @spec task([String.t()]) :: term()
  def task(args) do
    Mix.Task.run("loadpaths", ["--no-deps-check", "--no-compile"])

    built?(Mix.Tasks.Gatehouse.Openspec.Task) || compile_before("gatehouse.openspec.task")

    Mix.Task.run("gatehouse.openspec.task", args)
  end

  defp step_compiled(args) do
    on_stderr(fn -> Mix.Task.run("deps.loadpaths") end)
    Mix.Task.run("gatehouse.step", args)
  end

  defp compile_before(names) do
    started = System.os_time(:second)

    on_stderr(fn ->
      for package <- half_written(), do: Mix.Task.rerun("deps.compile", [package, "--force"])
      Mix.Task.rerun("deps.loadpaths")
    end)

    built =
      Path.join(Mix.Project.build_path(), "lib/*/ebin/*.beam")
      |> Path.wildcard()
      |> Enum.count(&(File.stat!(&1, time: :posix).mtime >= started))

    IO.puts(
      :stderr,
      "gatehouse.step #{names}: compiled #{built} files in #{System.os_time(:second) - started} s before the guard"
    )
  end

  defp built?(task), do: half_written() == [] and Code.ensure_loaded?(task)

  # The Gatehouse packages whose `.app` lists a module with no file beside it.
  defp half_written do
    for app <- Path.wildcard(Path.join(Mix.Project.build_path(), "lib/gatehouse*/ebin/*.app")),
        {:ok, [{:application, name, properties}]} <- [:file.consult(app)],
        files = app |> Path.dirname() |> File.ls!() |> MapSet.new(),
        Enum.any?(properties[:modules], &("#{&1}.beam" not in files)),
        do: Atom.to_string(name)
  end

  @doc false
  @spec loop([String.t()]) :: term()
  def loop(args) do
    on_stderr(fn -> Mix.Task.run("deps.loadpaths") end)
    Mix.Task.run("lagrange.loop", args)
  end

  # Mix's shell and a make run streamed into `IO.stream/2` both write to the
  # group leader, which the processes the compile spawns inherit.
  defp on_stderr(fun) do
    leader = Process.group_leader()
    Process.group_leader(self(), Process.whereis(:standard_error))

    try do
      fun.()
    after
      Process.group_leader(self(), leader)
    end
  end
end
