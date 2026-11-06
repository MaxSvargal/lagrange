defmodule Gatehouse.OpenSpec.SessionsTest do
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-168, every agent's token use and price is
  # recorded once per message, attributed to its lane and parent, and no
  # transcript text reaches the events file

  alias Gatehouse.Events
  alias Gatehouse.OpenSpec.Sessions

  @moduletag :tmp_dir

  @fixture Path.expand("../../fixtures/sessions/subagent.jsonl", __DIR__)
  @prices %{"a" => %{input: 3, cache_write: 3.75, cache_read: 0.3, output: 15}}
  @as_of "2026-11-01"

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "main")
    File.mkdir_p!(main)
    git!(main, ~w(init -q -b main))
    File.write!(Path.join(main, "a.txt"), "a")
    git!(main, ~w(add -A))
    git!(main, ~w(-c user.name=t -c user.email=t@t commit -q -m c))
    lane = Path.join(dir, "lane")
    git!(main, ["worktree", "add", "-q", "-b", "lane/x", lane])

    File.write!(
      Path.join(String.trim(git!(lane, ~w(rev-parse --absolute-git-dir))), "gatehouse-lane.json"),
      JSON.encode!(%{"change" => "x", "task" => "1.2"})
    )

    %{main: main, lane: lane, projects: Path.join(dir, "projects")}
  end

  @tag subject: "coding-loop/FR-168/S1"
  test "usage is counted once per message", %{main: main, lane: lane, projects: projects} do
    subagent(projects, "s1", "a1", lane, "a")

    assert {:ok, %{events: 1}} = ingest(main, projects)
    assert [event] = usage(main)

    assert %{"agent" => "a1", "messages" => 2, "input" => 110, "output" => 55} = event["data"]
    assert %{"cache_write" => 0, "cache_read" => 0, "tool_uses" => 1} = event["data"]
    assert event["model"] == "a"
    assert event["effort"] == "high"
  end

  @tag subject: "coding-loop/FR-168/S2"
  test "priced and unpriced models", %{main: main, lane: lane, projects: projects} do
    subagent(projects, "s1", "a1", lane, "a")
    subagent(projects, "s1", "b1", lane, "b")

    assert {:ok, %{events: 2}} = ingest(main, projects)
    by_agent = Map.new(usage(main), &{&1["data"]["agent"], &1["data"]})

    assert by_agent["a1"]["usd"] == 0.001155
    assert by_agent["a1"]["prices_as_of"] == @as_of
    assert by_agent["b1"]["usd"] == nil
    assert by_agent["b1"]["input"] == 110
  end

  @tag subject: "coding-loop/FR-168/S3"
  test "idempotent, with a delta for growth", %{main: main, lane: lane, projects: projects} do
    path = subagent(projects, "s1", "a1", lane, "a")
    assert {:ok, %{events: 1}} = ingest(main, projects)

    tool_result = path |> File.read!() |> String.split("\n", trim: true) |> Enum.at(4)
    File.write!(path, tool_result <> "\n", [:append])
    assert {:ok, %{events: 0}} = ingest(main, projects)

    grown =
      path
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.find(&String.contains?(&1, ~s("id":"m2")))
      |> String.replace(~s("id":"m2"), ~s("id":"m3"))
      |> String.replace(~s("input_tokens":10,), ~s("input_tokens":7,))

    File.write!(path, grown <> "\n", [:append])
    assert {:ok, %{events: 1}} = ingest(main, projects)

    assert [_, delta] = usage(main)
    assert %{"agent" => "a1", "messages" => 1, "seen" => 3, "input" => 7} = delta["data"]
  end

  @tag subject: "coding-loop/FR-168/S4"
  test "attribution to the lane and the parent", %{main: main, lane: lane, projects: projects} do
    session(projects, "s1", main)
    subagent(projects, "s1", "a1", lane, "a")

    assert {:ok, %{events: 2}} = ingest(main, projects)
    by_agent = Map.new(usage(main), &{&1["data"]["agent"], &1})

    assert %{"actor" => "orchestrator", "lane" => "main", "change" => nil} = by_agent["s1"]
    assert by_agent["s1"]["data"]["parent"] == nil

    assert %{"actor" => "subagent", "lane" => "lane/x", "change" => "x", "task" => "1.2"} =
             by_agent["a1"]

    assert by_agent["a1"]["data"]["parent"] == "s1"
    assert by_agent["a1"]["data"]["finished"] == true
  end

  @tag subject: "coding-loop/FR-168/S5"
  test "other repositories and text are left out", %{main: main, lane: lane} = context do
    outside = Path.join(context.tmp_dir, "outside")
    File.mkdir_p!(outside)
    git!(outside, ~w(init -q -b main))

    subagent(context.projects, "s1", "a1", lane, "a")
    subagent(context.projects, "s2", "o1", outside, "a")

    assert {:ok, %{events: 1}} = ingest(main, context.projects)
    assert ["a1"] = for(event <- usage(main), do: event["data"]["agent"])
    refute main |> Events.path() |> File.read!() |> String.contains?("SECRET-TEXT-42")
  end

  defp ingest(root, projects),
    do: Sessions.ingest(root, dir: projects, prices: @prices, prices_as_of: @as_of, env: %{})

  defp usage(root), do: Events.read(root, kind: "agent_usage", with_test: true)

  defp subagent(projects, session, agent, cwd, model) do
    dir = Path.join([projects, "project", session, "subagents"])
    File.mkdir_p!(dir)

    text =
      @fixture
      |> File.read!()
      |> String.replace("@AGENT@", agent)
      |> String.replace("@SESSION@", session)
      |> String.replace("@CWD@", cwd)
      |> String.replace("@MODEL@", model)

    File.write!(Path.join(dir, "agent-#{agent}.meta.json"), ~s({"agentType":"x","finished":true}))
    path = Path.join(dir, "agent-#{agent}.jsonl")
    File.write!(path, text)
    path
  end

  defp session(projects, session, cwd) do
    dir = Path.join(projects, "project")
    File.mkdir_p!(dir)

    line = %{
      "type" => "assistant",
      "isSidechain" => false,
      "sessionId" => session,
      "cwd" => cwd,
      "gitBranch" => "main",
      "timestamp" => "2026-11-06T09:59:00.000Z",
      "message" => %{
        "id" => "s-m1",
        "model" => "a",
        "content" => [
          %{"type" => "tool_use", "id" => "t0", "name" => "Agent", "input" => %{"prompt" => "x"}}
        ],
        "usage" => %{"input_tokens" => 5, "output_tokens" => 1}
      }
    }

    File.write!(Path.join(dir, "#{session}.jsonl"), JSON.encode!(line) <> "\n")
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end
end
