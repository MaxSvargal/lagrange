defmodule Lagrange.Loop.TaskVerify do
  @moduledoc """
  A task's own Verify tests, the check of a task commit under `loop:
  [task_gate: :end]` (`coding-loop/FR-2145`): each backticked `mix test`
  command of the task's Verify text runs in the worktree, and a non-zero exit
  is one blocking finding with the command and the tail of its output.
  """
  @moduledoc tier: :internal

  @verify ~r/\bVerify\b(.*?)(?=Fault-injection|\z)/s
  @command ~r/`((?:cd [^`&]+&& )?mix test\b[^`]*)`/
  @tail 20
  @timeout :timer.minutes(10)

  @doc "The `mix test` commands of `text`'s Verify part, in order."
  @spec commands(String.t()) :: [String.t()]
  def commands(text) do
    for [_, part] <- Regex.scan(@verify, text || ""),
        [_, command] <- Regex.scan(@command, part),
        do: command
  end

  @doc "Runs the task's Verify commands in `dir`; a check map the runner judges as a gate's."
  @spec run(Path.t(), map(), keyword()) :: map()
  def run(dir, task, opts \\ []) do
    findings =
      for command <- commands(task[:text]),
          {out, status} = execute(command, dir, opts[:env] || []),
          status != 0,
          do: %{
            step: "verify",
            file: nil,
            line: nil,
            message: "#{command} exited #{status}:\n#{tail(out)}",
            fix: "make the task's Verify command pass",
            owner: :agent
          }

    %{
      passed: findings == [],
      gaming: false,
      findings: findings,
      failing: if(findings == [], do: [], else: ["verify"]),
      environment: nil
    }
  end

  defp execute(command, dir, env) do
    task =
      Task.async(fn ->
        Lagrange.Loop.Spawn.cmd("sh", ["-c", command],
          deadline: 600_000,
          cd: dir,
          env: [{"MIX_ENV", "test"} | env],
          stderr_to_stdout: true
        )
      end)

    case Task.yield(task, @timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      _ -> {"timed out", 124}
    end
  end

  defp tail(out), do: out |> String.split("\n") |> Enum.take(-@tail) |> Enum.join("\n")
end
