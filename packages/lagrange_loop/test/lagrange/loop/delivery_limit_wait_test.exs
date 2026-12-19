# protects: coding-loop/FR-10328 a usage limit or egress refusal while an answer is delivered
# is a wait: the run keeps waiting, the decision stays recorded and no try is counted.
defmodule Lagrange.Loop.DeliveryLimitWaitTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.{Decide, Delivery}
  alias Lagrange.Loop.Store.{Item, TaskRun}

  @scr "openspec/changes/c/scr/001-why.md"
  @blocked "API Error: Request blocked before it reached Anthropic's API (HTTP 403). " <>
             "The network this request came from isn't allowed"

  defp cli!(dir) do
    events = [
      %{"type" => "system", "subtype" => "init", "session_id" => "s1"},
      %{
        "type" => "assistant",
        "session_id" => "s1",
        "message" => %{
          "id" => "m1",
          "usage" => %{"input_tokens" => 0, "output_tokens" => 0},
          "content" => [%{"type" => "text", "text" => @blocked}]
        }
      },
      %{
        "type" => "result",
        "subtype" => "success",
        "is_error" => true,
        "result" => @blocked,
        "session_id" => "s1"
      }
    ]

    lines =
      Enum.map_join(events, "\n", &"echo '#{String.replace(JSON.encode!(&1), "'", "'\\''")}'")

    path = Path.join(dir, "claude")
    File.write!(path, "#!/bin/sh\ncat > /dev/null\n" <> lines <> "\nexit 1\n")
    File.chmod!(path, 0o755)
    path
  end

  defp decision(run) do
    target = "ask:" <> run.id
    Item |> Ash.Query.filter(target == ^target and is_nil(closed_at)) |> Ash.read_one!()
  end

  @tag scenario: "coding-loop/FR-10328/S1"
  test "an answer refused by a limit is kept through every retry", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", @scr => "evidence"}},
        %{write: %{"lib/a.ex" => "a"}}
      ])

    [run] = runs(loop)
    assert {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "go on", person: "ann")

    opts = [
      agent: Cli,
      agent_opts: [executable: cli!(dir), egress: false],
      check: fn d, _, _, _ -> check(d) end
    ]

    for _ <- 1..4 do
      assert {:error, reason} = Delivery.deliver(root, String.slice(run.id, 0, 8), opts)
      assert reason =~ "limit refused"
      assert Ash.get!(TaskRun, run.id).state == :waiting
      assert %{decision: "go on", decided_by: "ann"} = decision(run)
    end
  end
end
