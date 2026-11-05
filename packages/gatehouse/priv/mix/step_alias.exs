defmodule Gatehouse.StepAlias do
  @moduledoc """
  The `gatehouse.step` alias a project's `mix.exs` loads before its
  dependencies compile:

      Code.require_file("deps/gatehouse/priv/mix/step_alias.exs", __DIR__)
      # in project/0: aliases: Gatehouse.StepAlias.aliases() ++ [...]

  Mix compiles stale dependencies before it can load a task a dependency
  defines, and that compile prints to stdout: `==> dep` headers, a C build's
  `CC` and `LD` lines. `mix gatehouse.step NAME --format json` promises one
  JSON object on stdout, so the alias runs that compile with its output on
  stderr, then the task.
  """

  @doc "The alias rows: `gatehouse.step` with the dependency compile on stderr."
  @spec aliases() :: keyword()
  def aliases, do: ["gatehouse.step": &step/1]

  @doc false
  @spec step([String.t()]) :: term()
  def step(args) do
    on_stderr(fn -> Mix.Task.run("deps.loadpaths") end)
    Mix.Task.run("gatehouse.step", args)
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
