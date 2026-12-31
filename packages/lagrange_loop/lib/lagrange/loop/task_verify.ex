defmodule Lagrange.Loop.TaskVerify do
  @moduledoc """
  A task's own tests, the check of a task commit under `loop: [task_gate:
  :end]` (`coding-loop/FR-2145`): each backticked `mix test` command of the
  task's Verify text runs in the worktree, and a non-zero exit is one blocking
  finding with the command and the tail of its output. A task without such a
  command is checked by the test files its text names and its turn changed, in
  one `mix lagrange.focus` run (`coding-loop/FR-12495`). A run that ends
  without a verdict holds no task, the finish gate judges the head: a busy seat
  (exit 75), or a focused run past ten minutes, whose time holds the wait for a
  seat.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{FocusedTests, Git}

  require Logger

  @verify ~r/\bVerify\b(.*?)(?=Fault-injection|\z)/s
  @command ~r/`((?:cd [^`&]+&& )?mix test\b[^`]*)`/
  @named ~r{[A-Za-z0-9._/-]+_test\.exs}
  @tail 20
  @timeout :timer.minutes(10)
  @no_seat 75
  @timed_out 124

  @doc "The `mix test` commands of `text`'s Verify part, in order."
  @spec commands(String.t()) :: [String.t()]
  def commands(text) do
    for [_, part] <- Regex.scan(@verify, text || ""),
        [_, command] <- Regex.scan(@command, part),
        do: command
  end

  @doc """
  The test files of a task in the checkout `dir`: those `text` names in front of
  its records and those the working tree changes, each one there is to run.
  """
  @spec files(Path.t(), String.t() | nil) :: [String.t()]
  def files(dir, text) do
    [text | _records] = String.split(text || "", "Fault-injection:", parts: 2)
    named = @named |> Regex.scan(text) |> List.flatten()

    (named ++ Enum.filter(Git.changed(dir), &String.ends_with?(&1, "_test.exs")))
    |> Enum.uniq()
    |> Enum.filter(fn path ->
      match?({:ok, _}, FocusedTests.gate(dir, [path])) and File.regular?(Path.join(dir, path))
    end)
  end

  @doc """
  Runs the task's own tests in `dir`; a check map the runner judges as a gate's.
  `:execute` (`(command, dir, env) -> {output, status}`) replaces the shell.
  """
  @spec run(Path.t(), map(), keyword()) :: map()
  def run(dir, task, opts \\ []) do
    execute = Keyword.get(opts, :execute, &execute/3)

    findings =
      for command <- own(dir, task[:text]),
          {out, status} = execute.(command, dir, opts[:env] || []),
          red?(command, status),
          do: %{
            step: "verify",
            file: nil,
            line: nil,
            message: "#{command} exited #{status}:\n#{tail(out)}",
            fix: "make the task's own tests pass",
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

  defp own(dir, text) do
    with [] <- commands(text), [_ | _] = files <- files(dir, text) do
      ["mix lagrange.focus " <> Enum.join(files, " ")]
    end
  end

  defp red?(command, @no_seat), do: unproved(command, @no_seat)
  defp red?("mix lagrange.focus " <> _ = command, @timed_out), do: unproved(command, @timed_out)
  defp red?(_command, status), do: status != 0

  defp unproved(command, status) do
    Logger.warning("no verdict of a task's own tests (exit #{status}): #{command}")
    false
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
      _ -> {"timed out", @timed_out}
    end
  end

  defp tail(out), do: out |> String.split("\n") |> Enum.take(-@tail) |> Enum.join("\n")
end
