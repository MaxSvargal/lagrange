defmodule Gatehouse.OpenSpec.SessionsTest do
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-168 to FR-170, each agent's tokens, price,
  # hand-back, resumes, nudges, questions, stalls and person waits are
  # recorded once, by lane and parent, and no transcript text is kept

  alias Gatehouse.Events
  alias Gatehouse.OpenSpec.Sessions

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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

    assert {:ok, %{usage: 1}} = ingest(main, projects)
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

    assert {:ok, %{usage: 2}} = ingest(main, projects)
    by_agent = Map.new(usage(main), &{&1["data"]["agent"], &1["data"]})

    assert by_agent["a1"]["usd"] == 0.001155
    assert by_agent["a1"]["prices_as_of"] == @as_of
    assert by_agent["b1"]["usd"] == nil
    assert by_agent["b1"]["input"] == 110
  end

  @tag subject: "coding-loop/FR-168/S3"
  test "idempotent, with a delta for growth", %{main: main, lane: lane, projects: projects} do
    path = subagent(projects, "s1", "a1", lane, "a")
    assert {:ok, %{usage: 1}} = ingest(main, projects)

    tool_result = path |> File.read!() |> String.split("\n", trim: true) |> Enum.at(4)
    File.write!(path, tool_result <> "\n", [:append])
    assert {:ok, %{usage: 0}} = ingest(main, projects)

    grown =
      path
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.find(&String.contains?(&1, ~s("id":"m2")))
      |> String.replace(~s("id":"m2"), ~s("id":"m3"))
      |> String.replace(~s("input_tokens":10,), ~s("input_tokens":7,))

    File.write!(path, grown <> "\n", [:append])
    assert {:ok, %{usage: 1}} = ingest(main, projects)

    assert [_, delta] = usage(main)
    assert %{"agent" => "a1", "messages" => 1, "seen" => 3, "input" => 7} = delta["data"]
  end

  @tag subject: "coding-loop/FR-168/S4"
  test "attribution to the lane and the parent", %{main: main, lane: lane, projects: projects} do
    session(projects, "s1", main)
    subagent(projects, "s1", "a1", lane, "a")

    assert {:ok, %{usage: 2}} = ingest(main, projects)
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

    assert {:ok, %{usage: 1}} = ingest(main, context.projects)
    assert ["a1"] = for(event <- usage(main), do: event["data"]["agent"])
    refute main |> Events.path() |> File.read!() |> String.contains?("SECRET-TEXT-42")
  end

  @tag subject: "coding-loop/FR-170/S1"
  test "a hand-back with no text fails", %{main: main, lane: lane, projects: projects} do
    free = Path.join(Path.dirname(lane), "free")
    git!(main, ["worktree", "add", "-q", "-b", "lane/free", free])
    brief = {:user, "10:00:00", "Report back."}

    transcript(projects, "s1", "h1", free, "lane/free", [
      brief,
      {:tool, "10:00:05", "m1", "t1", "Bash", %{}}
    ])

    transcript(projects, "s1", "h2", free, "lane/free", [
      brief,
      {:text, "10:00:05", "m1", "Done."}
    ])

    transcript(projects, "s1", "h3", lane, "lane/x", [brief, {:text, "10:00:05", "m1", "Done."}])
    transcript(projects, "s1", "h4", lane, "lane/r", [brief, {:text, "10:00:05", "m1", "Done."}])
    :ok = Events.append(main, "lane_reported", %{}, context: %{"lane" => "lane/r"}, env: %{})

    ingest(main, projects)
    by_agent = reliability(main)

    assert by_agent["h1"]["handback_failed"] == true
    assert by_agent["h2"]["handback_failed"] == false
    assert by_agent["h3"]["handback_failed"] == true
    assert by_agent["h4"]["handback_failed"] == false
  end

  @tag subject: "coding-loop/FR-170/S2"
  test "resumes and nudges", %{main: main, lane: lane, projects: projects} do
    parent(projects, "s1", main, [
      {:tool, "10:01:00", "p1", "u1", "SendMessage", %{"to" => "nb"}},
      {:tool, "10:05:00", "p2", "u2", "SendMessage", %{"to" => "ra"}}
    ])

    transcript(projects, "s1", "ra", lane, "lane/x", [
      {:user, "10:00:00", "Go."},
      {:text, "10:00:05", "m1", "Done."},
      {:user, "10:05:01", "More."},
      {:text, "10:05:05", "m2", "Done again."}
    ])

    transcript(projects, "s1", "nb", lane, "lane/x", [
      {:user, "10:00:00", "Go."},
      {:tool, "10:00:05", "m1", "t1", "Bash", %{}},
      {:result, "10:00:30", "t1"},
      {:user, "10:01:01", "Hurry."},
      {:text, "10:02:00", "m2", "Done."}
    ])

    ingest(main, projects)
    by_agent = reliability(main)

    assert %{"resumes" => 1, "nudges" => 0} = by_agent["ra"]
    assert %{"resumes" => 0, "nudges" => 1} = by_agent["nb"]
  end

  @tag subject: "coding-loop/FR-170/S3"
  test "questions under a never-ask brief", %{main: main, lane: lane, projects: projects} do
    transcript(projects, "s1", "q1", lane, "lane/x", [
      {:user, "10:00:00", "Fix it. Do not stop to ask."},
      {:tool, "10:00:05", "m1", "t1", "AskUserQuestion", %{}},
      {:result, "10:01:00", "t1"},
      {:text, "10:01:05", "m2", "Shall I continue?"}
    ])

    ingest(main, projects)

    assert %{"questions" => 2, "never_ask" => true} = reliability(main)["q1"]
  end

  @tag subject: "coding-loop/FR-170/S4"
  test "a long tool call is not a stall", %{main: main, lane: lane, projects: projects} do
    transcript(projects, "s1", "st", lane, "lane/x", [
      {:user, "10:00:00", "Go."},
      {:tool, "10:00:05", "m1", "t1", "Bash", %{}},
      {:result, "10:20:05", "t1"},
      {:text, "10:40:05", "m2", "Done."}
    ])

    ingest(main, projects)

    assert %{"stalls" => 1, "never_ask" => false} = reliability(main)["st"]
  end

  @tag subject: "coding-loop/FR-169/S2"
  test "a question's answer time", %{main: main, projects: projects} do
    parent(projects, "o1", main, [
      {:user, "09:59:00", "Plan the week."},
      {:tool, "10:00:00", "p1", "q1", "AskUserQuestion", %{}},
      {:result, "10:07:30", "q1"},
      {:text, "10:07:35", "p2", "Planned."}
    ])

    ingest(main, projects)
    ingest(main, projects)

    assert [%{"actor" => "orchestrator", "data" => data}] =
             Events.read(main, kind: "wait", with_test: true)

    assert %{"on" => "person", "ms" => 450_000, "agent" => "o1"} = data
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

  defp reliability(root) do
    for event <- Events.read(root, kind: "agent_reliability", with_test: true),
        into: %{},
        do: {event["data"]["agent"], event["data"]}
  end

  # A subagent transcript in the harness's format, from short entries.
  defp transcript(projects, session, agent, cwd, branch, entries) do
    dir = Path.join([projects, "project", session, "subagents"])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "agent-#{agent}.meta.json"), ~s({"agentType":"x","finished":true}))
    base = %{"isSidechain" => true, "agentId" => agent, "sessionId" => session}
    write_lines(Path.join(dir, "agent-#{agent}.jsonl"), base, cwd, branch, entries)
  end

  # A top-level session transcript.
  defp parent(projects, session, cwd, entries) do
    dir = Path.join(projects, "project")
    File.mkdir_p!(dir)
    base = %{"isSidechain" => false, "sessionId" => session}
    write_lines(Path.join(dir, "#{session}.jsonl"), base, cwd, "main", entries)
  end

  defp write_lines(path, base, cwd, branch, entries) do
    lines =
      for entry <- entries do
        base
        |> Map.merge(%{"cwd" => cwd, "gitBranch" => branch})
        |> Map.merge(entry(entry))
        |> JSON.encode!()
      end

    File.write!(path, Enum.map_join(lines, "", &(&1 <> "\n")))
  end

  defp entry({:user, time, text}),
    do: %{
      "type" => "user",
      "timestamp" => at(time),
      "message" => %{"role" => "user", "content" => text}
    }

  defp entry({:result, time, tool}),
    do: %{
      "type" => "user",
      "timestamp" => at(time),
      "message" => %{
        "role" => "user",
        "content" => [%{"type" => "tool_result", "tool_use_id" => tool, "content" => "ok"}]
      }
    }

  defp entry({:text, time, id, text}),
    do: assistant(time, id, %{"type" => "text", "text" => text})

  defp entry({:tool, time, id, tool, name, input}),
    do:
      assistant(time, id, %{"type" => "tool_use", "id" => tool, "name" => name, "input" => input})

  defp assistant(time, id, block),
    do: %{
      "type" => "assistant",
      "timestamp" => at(time),
      "message" => %{
        "id" => id,
        "model" => "a",
        "role" => "assistant",
        "content" => [block],
        "usage" => %{"input_tokens" => 1, "output_tokens" => 1}
      }
    }

  defp at(time), do: "2026-11-06T#{time}.000Z"

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    out
  end
end
