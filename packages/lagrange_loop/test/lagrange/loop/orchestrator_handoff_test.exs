defmodule Lagrange.Loop.OrchestratorHandoffTest do
  # protects: coding-loop/FR-198 a client hands off to a fresh session at a
  # trigger, and the fresh session resumes from the same brief.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO
  require Ash.Query

  alias Lagrange.Loop.{ClientHandoff, Decide, Orchestrator}
  alias Lagrange.Loop.Store.{Event, Item, LedgerEntry}

  defp fixture(dir, config \\ "[]") do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: config)
    File.cd!(root, fn -> File.cwd!() end)
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  defp as(person, fun) do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => person, "GATEHOUSE_ACTOR" => nil})
    fun.()
  end

  defp landed!(root, at) do
    Ash.Seed.seed!(Event, %{
      repo_root: root,
      change: "c",
      kind: "landed",
      data: %{"merge" => "m"},
      inserted_at: at
    })
  end

  defp client_file(root, session),
    do: Path.join([root, ".git", "gatehouse", "orchestrator-client-" <> session])

  defp hash_line(out),
    do: Regex.run(~r/^state-hash: [0-9a-f]{16}$/m, out)

  @tag scenario: "coding-loop/FR-198/S1"
  test "a compaction is due", %{dir: dir} do
    root = fixture(dir, "[orchestrator: [handoff: [on_compaction: true]]]")

    assert loop!(root, ["handoff", "--check", "--compacted"]) =~ ~r/^due: compaction\b/m
    assert loop!(root, ["handoff", "--check"]) =~ ~r/^due: none\b/m

    off = fixture(Path.join(dir, "off"), "[orchestrator: [handoff: [on_compaction: nil]]]")
    assert loop!(off, ["handoff", "--check", "--compacted"]) =~ ~r/^due: none\b/m
  end

  @tag scenario: "coding-loop/FR-198/S2"
  test "context size decides", %{dir: dir} do
    root = fixture(dir, "[orchestrator: [handoff: [context_tokens: 250000]]]")

    assert loop!(root, ["handoff", "--check", "--context-tokens", "249999"]) =~
             ~r/^due: none\b/m

    assert loop!(root, ["handoff", "--check", "--context-tokens", "250000"]) =~
             ~r/^due: context: 250000 tokens of 250000$/m

    off = fixture(Path.join(dir, "off"), "[orchestrator: [handoff: [context_tokens: nil]]]")

    assert loop!(off, ["handoff", "--check", "--context-tokens", "999999"]) =~
             ~r/^due: none \(.*context off/m

    # The defaults, and a setting that is not a count.
    assert Enum.sort(Lagrange.Loop.Config.validate([])[:orchestrator][:handoff]) ==
             [context_tokens: nil, landings: nil, on_compaction: false]

    for bad <- [[context_tokens: 0], [landings: "5"], [on_compaction: 1]] do
      assert_raise ArgumentError, ~r/handoff: \[\w+: .*\]\]\] is not/, fn ->
        Lagrange.Loop.Config.validate(orchestrator: [handoff: bad])
      end
    end
  end

  @tag scenario: "coding-loop/FR-198/S3"
  test "a batch of landings is due", %{dir: dir} do
    root = fixture(dir, "[orchestrator: [handoff: [landings: 5]]]")
    t = ~U[2026-11-07 10:00:00.000000Z]
    landed!(root, DateTime.add(t, -60))
    for n <- 1..4, do: landed!(root, DateTime.add(t, n * 60))
    since = DateTime.to_iso8601(t)

    first = loop!(root, ["handoff", "--check", "--since", since])
    assert first =~ ~r/^due: none\b/m
    assert first =~ "landings 4 of 5"

    landed!(root, DateTime.add(t, 300))

    assert loop!(root, ["handoff", "--check", "--since", since]) =~
             ~r/^due: landings: 5 of 5 since #{Regex.escape(since)}$/m

    assert_raise Mix.Error, ~r/--since .* is not an ISO 8601 time/, fn ->
      loop!(root, ["handoff", "--check", "--since", "yesterday"])
    end
  end

  @tag scenario: "coding-loop/FR-198/S10"
  test "the defaults raise no trigger", %{dir: dir} do
    root = fixture(dir)
    t = ~U[2026-11-07 10:00:00.000000Z]
    for n <- 1..6, do: landed!(root, DateTime.add(t, n * 60))

    out =
      loop!(root, [
        "handoff",
        "--check",
        "--compacted",
        "--context-tokens",
        "300000",
        "--since",
        DateTime.to_iso8601(t)
      ])

    assert out =~ ~r/^due: none\b/m
  end

  @tag scenario: "coding-loop/FR-198/S4"
  test "the hand-off prints the resume command", %{dir: dir} do
    root = fixture(dir)
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_SESSION_ID" => "s-ann"})

    as("ann", fn ->
      loop!(root, ["ledger", "put", "plan", "p1", "land lane x"])
      loop!(root, ["brief", "--orchestrator"])
      assert File.exists?(client_file(root, "s-ann"))
      File.write!(client_file(root, "s-ann") <> ".context", "")

      out =
        loop!(root, ["handoff", "--reason", "compaction", "--next", "land lane x, then ask q2"])

      lines = String.split(out, "\n", trim: true)

      assert [state, resume] = Enum.take(lines, -2)
      assert state =~ ~r/^state-hash: [0-9a-f]{16}$/
      assert resume =~ ~r/^resume: cd '#{Regex.escape(root)}' && claude '.*'$/
      assert resume =~ "gatehouse-openspec:lagrange-orchestrator"
      assert resume =~ "mix lagrange.loop brief --orchestrator"
    end)

    # The hand-off ends the session as a client: the hook is silent for it.
    assert Path.wildcard(client_file(root, "s-ann") <> "*") == []

    assert %{text: "land lane x, then ask q2", person: "ann", state: "open"} =
             Ash.read_one!(Ash.Query.filter(LedgerEntry, kind == "plan" and key == "next:ann"))

    # A coder or the runner is not a client and may not hand off.
    LagrangeTestKit.Env.with_env(%{"GATEHOUSE_ACTOR" => "agent"})

    assert_raise Mix.Error, ~r/GATEHOUSE_ACTOR is agent.*handoff is refused/, fn ->
      loop!(root, ["handoff", "--reason", "x", "--next", "y"])
    end
  end

  @tag scenario: "coding-loop/FR-198/S5"
  test "the fresh session sees the same picture", %{dir: dir} do
    root = fixture(dir)

    handoff =
      as("ann", fn ->
        loop!(root, ["ledger", "put", "plan", "p1", "land lane x"])
        loop!(root, ["handoff", "--reason", "compaction", "--next", "land lane x, then ask q2"])
      end)

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_SESSION_ID" => "fresh"})
    briefed = System.system_time(:second)
    fresh = as("ann", fn -> loop!(root, ["brief", "--orchestrator"]) end)
    read = System.system_time(:second)

    assert hash_line(fresh) == hash_line(handoff)

    # The fresh session is the hook's client from its first brief, with
    # the settings exported beside its file; a read-only brief writes none.
    assert {:ok, at, _} =
             DateTime.from_iso8601(String.trim(File.read!(client_file(root, "fresh"))))

    assert DateTime.to_unix(at) in briefed..read
    assert ClientHandoff.started_at(root, "fresh") == at

    assert %{"on_compaction" => false, "context_tokens" => nil, "landings" => nil} =
             JSON.decode!(File.read!(Path.join(root, ".git/gatehouse/orchestrator-handoff.json")))

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_SESSION_ID" => "reader"})
    loop!(root, ["brief", "--orchestrator", "--read-only"])
    refute File.exists?(client_file(root, "reader"))
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_SESSION_ID" => "fresh"})
    assert fresh =~ "plan next:ann open rev 0 by ann: land lane x, then ask q2"

    # A write since the hand-off shows in the hash.
    {:ok, _} = Orchestrator.put(root, "plan", "p2", "ask q3", person: "bo")

    refute hash_line(as("ann", fn -> loop!(root, ["brief", "--orchestrator"]) end)) ==
             hash_line(handoff)
  end

  @tag scenario: "coding-loop/FR-198/S6"
  test "another person's client is untouched", %{dir: dir} do
    root = fixture(dir)

    item =
      Ash.create!(
        Item,
        %{
          repo_root: root,
          kind: "question",
          addressee: "orchestrator",
          reason: "which lane first?"
        },
        action: :open
      )

    as("bo", fn -> loop!(root, ["brief", "--orchestrator"]) end)

    as("ann", fn ->
      loop!(root, ["handoff", "--reason", "landings", "--next", "ann's next step"])
    end)

    as("bo", fn ->
      assert loop!(root, [
               "ledger",
               "put",
               "decision",
               "d1",
               "x before y",
               "--data",
               ~s({"what":"w","why":"y","evidence":["a.ex"],"undo":"none"})
             ]) =~ "decision d1"

      assert loop!(root, ["decide", String.slice(item.id, 0, 8), "x"]) =~ "decided x"
      loop!(root, ["handoff", "--reason", "context", "--next", "bo's next step"])
    end)

    next = for e <- Orchestrator.list(root, kind: "plan"), into: %{}, do: {e.key, e.text}
    assert next == %{"next:ann" => "ann's next step", "next:bo" => "bo's next step"}
    assert %{decision: "x", decided_by: "bo"} = Ash.get!(Item, item.id)
    assert {:ok, :already_applied} = Decide.decide(root, {:item, item.id}, "x", person: "bo")
  end

  # guards: coding-loop/FR-1899 the brief marks a ledger writer silent for
  # over a day as history, so a stale peer is not read as a live one.
  defp written!(root, person, key, inserted, updated) do
    Ash.Seed.seed!(LedgerEntry, %{
      repo_root: root,
      kind: "note",
      key: key,
      text: "t",
      person: person,
      surface: "cli",
      inserted_at: inserted,
      updated_at: updated
    })
  end

  @tag scenario: "coding-loop/FR-1899/S1"
  test "an old writer is labelled", %{dir: dir} do
    root = fixture(dir)
    now = DateTime.utc_now()
    three_days = DateTime.add(now, -3, :day)
    hour = DateTime.add(now, -1, :hour)

    written!(root, "a", "k-a", three_days, three_days)
    written!(root, "b", "k-b", hour, hour)
    # An entry made 3 days ago and edited an hour ago is a live write.
    written!(root, "c", "k-c", three_days, hour)

    body = Orchestrator.brief(root, now: now).body
    lines = String.split(body, "\n")

    line = fn person ->
      Enum.find(lines, &String.starts_with?(&1, "  #{person} (cli): last write"))
    end

    assert line.("a") =~ "3d ago"
    assert line.("a") =~ "history, not a live peer"
    assert line.("b") =~ "1h ago"
    refute line.("b") =~ "history, not a live peer"
    refute line.("c") =~ "history, not a live peer"
  end
end
