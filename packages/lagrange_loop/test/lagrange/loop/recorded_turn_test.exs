defmodule Lagrange.Loop.RecordedTurnTest do
  # protects: a coder turn recorded on a server host replays through the
  # real agent CLI adapter and the runner, so its accounting is checked
  # on any machine in seconds.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ReplayCli

  @turns Path.expand("../../fixtures/loop/turns", __DIR__)
  @budget "[session_tokens: 220_000, soft_share: 0.8]"

  defp recorded(name) do
    @turns
    |> Path.join("#{name}.jsonl")
    |> File.stream!()
    |> Enum.map(&JSON.decode!/1)
  end

  @tag scenario: "coding-loop/FR-242/S3"
  test "a recorded server turn that stopped at 35350 tokens parks with its reason", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Declare the tools", "1.2 Then"])}},
        config: @budget
      )

    executable =
      ReplayCli.install!(Path.join(dir, "replay"), [
        %{stream: recorded("stopped-short-6.2"), write: %{}},
        ReplayCli.turn("s2", "two", write: %{"lib/b.ex" => "b"})
      ])

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [],
        agent: Lagrange.Loop.Agent.Cli,
        agent_opts: [executable: executable]
      )

    [run, next] = runs(loop)

    assert run.ask ==
             "blocked: task 1.1: Everything in 6.2: it waits for task 6.1 and for the environment outcome of another change."

    assert events(loop, "overflow") == []
    assert [%{data: %{"peak" => 35_350, "soft" => 176_000}}] = events(loop, "stopped")
    assert next.state == :converged
  end
end
