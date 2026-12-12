defmodule Ops.Land.Queue do
  @moduledoc """
  The heavy-run queue as a landing calls it: `mix gatehouse.heavy enqueue`
  prints a run's id, `mix gatehouse.heavy wait ID` exits with that run's
  status (`testing/FR-1239`, `testing/FR-1240`). The verdict is the waited
  run's status, never the enqueue's.
  """

  @tail 40

  @doc "Queues `command` from `dir` with the enqueue `flags` and returns its run id."
  @spec enqueue(Path.t(), [String.t()], [{String.t(), String.t() | nil}], String.t(), [String.t()]) ::
          {:ok, String.t()} | {:error, String.t()}
  def enqueue(dir, command, env, mix \\ "mix", flags \\ []) do
    case System.cmd(mix, ["gatehouse.heavy", "enqueue" | flags] ++ ["--" | command],
           cd: dir,
           env: Ops.Land.child_env(env)
         ) do
      {out, 0} ->
        case out |> String.split("\n", trim: true) |> List.last() do
          nil -> {:error, "`mix gatehouse.heavy enqueue` printed no run id in #{dir}"}
          id -> {:ok, String.trim(id)}
        end

      {out, status} ->
        {:error,
         "`mix gatehouse.heavy enqueue` exited #{status} in #{dir}:\n" <> String.trim(out)}
    end
  end

  @doc "Waits on run `id` and returns its exit status and the last #{@tail} lines of its output."
  @spec wait(Path.t(), String.t(), [{String.t(), String.t() | nil}], String.t()) ::
          {:ok, integer(), String.t()}
  def wait(dir, id, env, mix \\ "mix") do
    {out, status} =
      System.cmd(mix, ["gatehouse.heavy", "wait", id],
        cd: dir,
        env: Ops.Land.child_env(env),
        stderr_to_stdout: true
      )

    IO.write(out)
    {:ok, status, out |> String.split("\n", trim: true) |> Enum.take(-@tail) |> Enum.join("\n")}
  end
end
