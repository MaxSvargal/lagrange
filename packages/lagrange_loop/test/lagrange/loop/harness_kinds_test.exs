defmodule Lagrange.Loop.HarnessKindsTest do
  # protects: each harness kind meets the adapter contract it declares - one
  # turn from a prompt with a validated closing note, no project MCP server,
  # only the given tools, the product's deny hooks - and reports usage per
  # model or `:not_reported`, never zeros (model-access/FR-075, FR-076).
  # The `claude_cli` turns are replayed by a stand-in CLI over turns in the
  # shapes of the recorded streams of `fixtures/loop/streams` (2.1.280); the
  # stand-in keeps the argv-dependent behaviour those recordings show.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.{Cli, Kind}
  alias Lagrange.Loop.Test.FakeKinds.{Bare, Unguarded}

  @kinds_dir Path.expand("../../fixtures/loop/kinds", __DIR__)
  @claude Path.join([@kinds_dir, "claude_cli", "2.1.280"])
  @schema %{
    "type" => "object",
    "required" => ["status", "summary"],
    "properties" => %{"status" => %{"type" => "string"}, "summary" => %{"type" => "string"}}
  }

  defp turn(cwd, fixture, extra \\ %{}) do
    request =
      Map.merge(
        %{
          prompt: "do the task",
          system: "system",
          settings: "{}",
          cwd: cwd,
          model: [model: "opus"],
          resume: nil,
          schema: @schema,
          env: [{"FAKE_TURN", fixture}],
          on_call: fn _, _ -> :cont end
        },
        extra
      )

    {:ok, turn} = Cli.turn(request, executable: Path.join(@claude, "claude.sh"), silent_ms: nil)
    turn
  end

  defp init(turn), do: Enum.find(turn.events, &(&1["subtype"] == "init"))

  defp results(turn) do
    for %{"type" => "user", "message" => %{"content" => content}} <- turn.events,
        %{"type" => "tool_result"} = r <- content,
        do: r
  end

  defp valid?(note, schema),
    do: is_map(note) and Enum.all?(schema["required"], &is_binary(note[&1]))

  @tag scenario: "model-access/FR-075/S1"
  test "the claude_cli kind returns the session, the final text and a note that validates",
       %{dir: dir} do
    assert Cli.kind() == :claude_cli
    assert Kind.check(Cli) == :ok

    turn = turn(dir, "edit_note.jsonl")
    assert turn.session_id == "7a2b0c3d-0000-4000-8000-000000000750"
    assert turn.text == "Edited lib/a.ex."
    assert valid?(turn.note, @schema)
  end

  @tag scenario: "model-access/FR-075/S2"
  test "a worktree whose .mcp.json names lagrange-loop starts no lagrange-loop server",
       %{dir: dir} do
    server = %{"mcpServers" => %{"lagrange-loop" => %{"command" => "mix"}}}
    File.write!(Path.join(dir, ".mcp.json"), JSON.encode!(server))
    File.mkdir_p!(Path.join(dir, ".cursor"))
    File.write!(Path.join([dir, ".cursor", "mcp.json"]), JSON.encode!(server))

    turn = turn(dir, "edit_note.jsonl")
    init = init(turn)
    refute Enum.any?(init["tools"], &String.contains?(&1, "lagrange-loop"))
    assert init["mcp_servers"] == []
    refute File.exists?(Path.join(dir, ".lagrange-loop-started"))
  end

  @tag scenario: "model-access/FR-075/S3"
  test "a turn given read and edit tools has its shell call denied and goes on", %{dir: dir} do
    turn = turn(dir, "bash_call.jsonl", %{tools: "Read,Edit"})
    assert [%{"is_error" => true, "content" => denied}] = results(turn)
    assert denied =~ "No such tool available: Bash"
    assert turn.text == "Went on."
    assert init(turn)["tools"] == ["Read", "Edit"]
  end

  @tag scenario: "model-access/FR-075/S4"
  test "the product's deny hook denies the read; a kind with no guards is refused, naming it",
       %{dir: dir} do
    hooks = Path.join([dir, ".claude", "hooks"])
    File.mkdir_p!(hooks)

    File.write!(Path.join(hooks, "deny.sh"), """
    grep -q '"secret/' && { echo "secret/ is not for agents" >&2; exit 2; }
    exit 0
    """)

    settings = Path.join([dir, ".claude", "settings.json"])

    File.write!(
      settings,
      JSON.encode!(%{
        "hooks" => %{
          "PreToolUse" => [
            %{
              "matcher" => "Read",
              "hooks" => [%{"type" => "command", "command" => "sh .claude/hooks/deny.sh"}]
            }
          ]
        }
      })
    )

    turn = turn(dir, "secret_read.jsonl")
    assert [%{"is_error" => true, "content" => denied}] = results(turn)
    assert denied =~ "secret/ is not for agents"
    refute Enum.any?(turn.events, &(inspect(&1) =~ "s3cret"))

    assert Kind.refusal(Cli, settings) == :ok
    assert Kind.refusal(Unguarded, settings) == {:error, "sh .claude/hooks/deny.sh"}
    assert Kind.refusal(Unguarded, Path.join(dir, "none.json")) == :ok
  end

  @tag scenario: "model-access/FR-076/S5"
  test "a turn with no usage reports :not_reported, never zeros", %{dir: dir} do
    assert Cli.usage(turn(dir, "no_usage.jsonl").events) == :not_reported

    assert Cli.usage(turn(dir, "edit_note.jsonl").events) == %{
             "claude-opus-4-1" => %{
               input: 4,
               output: 90,
               cache_read: 40_000,
               cache_creation: 1000
             }
           }
  end

  test "a kind with no declaration, or one leaving an item :none, is refused by item" do
    assert Kind.check(Unguarded) == :ok
    assert {:error, items} = Kind.check(Bare)
    assert items == [:turn, :tools, :mcp, :limits, :usage, :skill]
  end
end
