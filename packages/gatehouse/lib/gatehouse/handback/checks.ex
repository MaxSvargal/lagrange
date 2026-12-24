defmodule Gatehouse.Handback.Checks do
  @moduledoc """
  Runs a hand-back's checks and returns their output and exit status. The
  run waits for the checks' own exit, not for every process they started:
  the checks write to a file, not to the port's pipe, since a process they
  leave behind holding the pipe would keep the hand-back waiting, and its
  gate slot held, after the checks exit.
  """
  @moduledoc tier: :internal

  @doc "Runs `argv` in `dir` with `env`: `{output, exit status}`."
  @spec run([String.t()], Path.t(), [{String.t(), String.t() | nil}]) ::
          {String.t(), non_neg_integer()}
  def run(argv, dir, env) do
    Gatehouse.TempPath.with_path("gatehouse-handback", ".log", fn log ->
      {_, status} =
        System.cmd("/bin/sh", ["-c", ~S(exec "$@" >"$0" 2>&1), log | argv], cd: dir, env: env)

      case File.read(log) do
        {:ok, out} -> {out, status}
        {:error, reason} -> {"hand-back: no output from the checks: #{reason}", status}
      end
    end)
  end
end
