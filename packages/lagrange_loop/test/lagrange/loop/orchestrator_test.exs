defmodule Lagrange.Loop.OrchestratorTest do
  # protects: coding-loop/FR-196 the orchestrator's notes live in the loop
  # database, and one brief prints the same picture to every client.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Orchestrator
  alias Lagrange.Loop.Store.{Event, Item, LedgerEntry, Loop, TaskRun}

  defp fixture(dir, config \\ "[]") do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: config)
    File.cd!(root, fn -> File.cwd!() end)
  end

  defp body(out), do: out |> String.split("state-hash:") |> hd()
  defp hash_line(out), do: Regex.run(~r/^state-hash: .*$/m, out)

  defp seed_loop!(root, change) do
    loop = Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main"}, action: :start)

    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          task: "1.1",
          branch: "loop/#{change}"
        },
        action: :start
      )

    {loop, run}
  end

  defp item!(root, kind, addressee, reason, data \\ %{}) do
    Ash.create!(
      Item,
      %{repo_root: root, kind: kind, addressee: addressee, reason: reason, data: data},
      action: :open
    )
  end

  defp acted!(root, person, at) do
    Ash.Seed.seed!(Event, %{
      repo_root: root,
      kind: "ledger",
      data: %{"person" => person},
      inserted_at: at
    })
  end

  defp entry!(root, kind, key, state, text, at) do
    Ash.Seed.seed!(LedgerEntry, %{
      repo_root: root,
      kind: kind,
      key: key,
      state: state,
      text: text,
      data: %{},
      person: "ann",
      surface: "cli",
      rev: 0,
      inserted_at: at,
      updated_at: at
    })
  end

  defp loop!(root, cmd, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run([cmd | args]) end) end)
  end

  defp as(person, fun) do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => person})
    fun.()
  end

  @tag scenario: "coding-loop/FR-196/S1"
  test "another person's notes are in the brief", %{dir: dir} do
    root = fixture(dir)

    as("ann", fn ->
      loop!(root, "ledger", ["put", "lane", "x", "lane/x from origin/main"])

      loop!(root, "ledger", [
        "put",
        "decision",
        "d1",
        "x before y: y needs x's table",
        "--data",
        ~s({"what":"w","why":"y","evidence":["a.ex"],"undo":"none"})
      ])

      loop!(root, "ledger", ["put", "plan", "p1", "land x, then ask q2"])
    end)

    out = as("bo", fn -> loop!(root, "brief", ["--orchestrator"]) end)

    assert out =~ "lane x running rev 0 by ann: lane/x from origin/main"
    assert out =~ "decision d1 rev 0 by ann: x before y: y needs x's table"
    assert out =~ "plan p1 open rev 0 by ann: land x, then ask q2"
    assert out =~ ~r/^state-hash: [0-9a-f]{16}$/m
  end

  @tag scenario: "coding-loop/FR-196/S2"
  test "the picture survives a restart", %{dir: dir} do
    root = fixture(dir)
    at = ~U[2026-11-07 10:00:00.000000Z]

    # Five entries of one instant, written in reverse key order.
    for key <- ["e", "d", "c", "b", "a"],
        do: entry!(root, "lane", key, "running", "lane/#{key}", at)

    {:ok, _} = Orchestrator.put(root, "merge", "a", "after b", person: "ann")

    {:ok, _} =
      Orchestrator.put(root, "decision", "d1", "a first",
        person: "ann",
        data: %{"what" => "w", "why" => "y", "evidence" => ["a.ex"], "undo" => "none"}
      )

    {:ok, _} = Orchestrator.put(root, "plan", "p1", "land a", person: "ann")
    {_, one} = seed_loop!(root, "c")
    seed_loop!(root, "c2")
    Ash.update!(one, %{ask: "which table?"}, action: :park)
    item!(root, "question", "person", "pick a name", %{"recommended" => "stock"})

    first = Orchestrator.brief(root)
    second = Orchestrator.brief(root)

    assert first.body == second.body
    assert first.hash == second.hash
    assert first.body =~ "lane a running rev 0 by ann: lane/a\n  lane b running"
    assert first.body =~ "lane d running rev 0 by ann: lane/d\n  lane e running"
    assert first.body =~ "waiting (2: orchestrator 1, person 1):"
    assert first.body =~ "orchestrator ask c 1.1"
    assert first.body =~ "pick a name; recommended: stock"
  end

  @tag scenario: "coding-loop/FR-196/S3"
  test "a client that joins mid-run sees what an old one sees", %{dir: dir} do
    root = fixture(dir)
    {_, run} = seed_loop!(root, "c")
    {:ok, _} = Orchestrator.put(root, "lane", "x", "lane/x", person: "ann")

    ann = as("ann", fn -> loop!(root, "brief", ["--orchestrator"]) end)
    bo = as("bo", fn -> loop!(root, "brief", ["--orchestrator", "--read-only"]) end)
    assert body(ann) == body(bo)
    assert hash_line(ann) == hash_line(bo)

    json = JSON.decode!(loop!(root, "brief", ["--orchestrator", "--json"]))
    assert json["body"] == body(ann)
    assert ["state-hash: #{json["state_hash"]}"] == hash_line(ann)

    Ash.update!(run, %{}, action: :converge)

    ann2 = as("ann", fn -> loop!(root, "brief", ["--orchestrator"]) end)
    bo2 = as("bo", fn -> loop!(root, "brief", ["--orchestrator"]) end)
    assert body(ann2) == body(bo2)
    assert hash_line(ann2) == hash_line(bo2)
    refute hash_line(ann2) == hash_line(ann)
  end

  @tag scenario: "coding-loop/FR-196/S4"
  test "presence stays outside the hashed body", %{dir: dir} do
    root = fixture(dir, "[orchestrator: [presence_minutes: 30]]")
    now = ~U[2026-11-07 12:00:00.000000Z]
    acted!(root, "bo", DateTime.add(now, -5, :minute))
    acted!(root, "ann", DateTime.add(now, -40, :minute))

    first = Orchestrator.brief(root, now: now)
    later = Orchestrator.brief(root, now: DateTime.add(now, 10, :minute))

    assert first.presence == "present: bo 5m ago"
    assert later.presence == "present: bo 15m ago"
    assert first.body == later.body
    assert first.hash == later.hash
    refute first.body =~ "present:"
    assert String.ends_with?(first.text, "state-hash: #{first.hash}\npresent: bo 5m ago\n")
  end

  @tag scenario: "coding-loop/FR-196/S5"
  test "a body over the cap drops old rows, not waiting items", %{dir: dir} do
    root = fixture(dir, "[orchestrator: [brief_bytes: 4096]]")
    at = ~U[2026-11-07 10:00:00.000000Z]

    for n <- 1..300, do: item!(root, "notice", "person", "notice #{n} of the watch")

    for n <- 1..200 do
      key = "d" <> String.pad_leading("#{n}", 3, "0")
      entry!(root, "decision", key, nil, "decision #{n} with its reason", DateTime.add(at, n))
    end

    waiting = for n <- 1..3, do: "waiting item #{n} " <> String.duplicate("w", 100)
    for reason <- waiting, do: item!(root, "question", "person", reason)

    brief = Orchestrator.brief(root)

    assert byte_size(brief.body) <= 4096
    assert brief.body =~ ~r/notices:\n(  .*\n)*  \+\d+ more: mix lagrange\.loop inbox\n/

    assert brief.body =~
             ~r/decisions:\n(  .*\n)*  \+\d+ more: mix lagrange\.loop ledger list --kind decision\n/

    for reason <- waiting, do: assert(brief.body =~ reason)
    assert brief.body =~ "notice 300 of the watch"
    assert brief.body =~ "decision 200 with its reason"
    refute brief.body =~ "notice 1 of the watch\n"
    refute brief.body =~ "over the cap"

    [_, waiting_section] = String.split(brief.body, ~r/^waiting \(/m, parts: 2)
    [waiting_rows, after_waiting] = String.split(waiting_section, "\nnotices:\n", parts: 2)
    refute waiting_rows =~ "notice"
    assert after_waiting =~ ~r/\A(  .*\n)*\nholds and budget:\n/
  end

  @tag scenario: "coding-loop/FR-196/S6"
  test "open entries alone exceed the cap", %{dir: dir} do
    root = fixture(dir, "[orchestrator: [brief_bytes: 2560]]")

    for n <- 1..9,
        do: {:ok, _} = Orchestrator.put(root, "plan", "p#{n}", String.duplicate("p", 270))

    for n <- 1..9,
        do: item!(root, "question", "orchestrator", "waiting #{n} #{String.duplicate("w", 300)}")

    body = Orchestrator.brief(root).body

    assert byte_size(body) <= 2560
    assert body =~ "waiting (9: orchestrator 9):"
    assert body =~ "waiting 9 www"

    assert shown(body, ~r/^  orchestrator question since/m) +
             more(body, "orchestrator question: mix lagrange.loop inbox --for orchestrator") == 9

    assert shown(body, ~r/^  plan p\d/m) +
             more(body, "plan: mix lagrange.loop ledger list --kind plan") == 9
  end

  @tag scenario: "coding-loop/FR-196/S9"
  test "hundreds of waiting items keep the cap, counted by addressee and kind", %{dir: dir} do
    root = fixture(dir)

    for n <- 1..65,
        do:
          alert!(
            root,
            "hold-expired:#{n}",
            "hold #{n} deferred to v3 #{String.duplicate("h", 330)}"
          )

    alert!(root, "tick-step:sweep", "the sweep step fails since noon")

    for n <- 1..200,
        do: item!(root, "question", "person", "ask #{n} #{String.duplicate("q", 330)}")

    for n <- 1..234,
        do: item!(root, "review", "orchestrator", "review #{n} #{String.duplicate("r", 330)}")

    body = Orchestrator.brief(root).body

    assert byte_size(body) <= 8192
    assert body == Orchestrator.brief(root).body
    assert body =~ "waiting (500: orchestrator 234, person 266):"
    assert body =~ "ask 200 qqq"
    refute body =~ "ask 1 qqq"

    [critical, rest] = String.split(body, ~r/^waiting \(/m, parts: 2)
    assert critical =~ ~r/critical:\n  tick-step:sweep: the sweep step fails since noon\n/

    assert shown(critical, ~r/^  hold-expired:\d/m) +
             more(critical, "hold-expired: mix lagrange.loop inbox --critical") == 65

    for {who, kind, n} <- [
          {"person", "question", 200},
          {"orchestrator", "review", 234}
        ] do
      label = "#{who} #{kind}"
      rows = shown(rest, ~r/^  #{label} since/m)
      assert rows in 1..3
      assert rows + more(rest, "#{label}: mix lagrange.loop inbox --for #{who}") == n
    end

    assert rest =~ "66 of them critical, listed above"
    refute rest =~ "deferred to v3"

    assert :binary.match(rest, "person question") < :binary.match(rest, "orchestrator review")
  end

  @tag scenario: "coding-loop/FR-196/S9"
  test "five hundred waiting items name every person's ask once", %{dir: dir} do
    root = fixture(dir)
    long = String.duplicate("q", 330)

    for n <- 1..165, do: item!(root, "wait", "orchestrator", "wait #{n} #{long}")
    for n <- 1..134, do: item!(root, "run_ended", "orchestrator", "ended #{n} #{long}")
    for n <- 1..66, do: alert!(root, "hold-expired:#{n}", "hold #{n} #{long}")

    items = for n <- 1..100, do: item!(root, "question", "person", "ask #{n} #{long}")
    names = Enum.map(items, &String.slice(&1.id, 0, 8))

    keyed =
      for n <- 1..35 do
        Ash.create!(
          Item,
          %{
            repo_root: root,
            kind: "scr",
            addressee: "person",
            reason: "decide #{n} #{long}",
            key: "scr:c#{n}"
          },
          action: :open
        ).key
      end

    body = Orchestrator.brief(root).body

    assert byte_size(body) <= 8192
    assert body =~ "waiting (500: orchestrator 299, person 201):"

    for name <- names ++ keyed,
        do: assert(length(Regex.scan(~r/(?<![\w:])#{name}(?!\w)/, body)) == 1, name)

    for reason <- ["wait", "ended", "hold", "ask", "decide"],
        do: assert(shown(body, ~r/: #{reason} \d+ q/) in 1..3, reason)
  end

  @tag scenario: "coding-loop/FR-196/S9"
  test "a short brief prints three examples of a kind and nothing twice", %{dir: dir} do
    root = fixture(dir)
    for n <- 1..5, do: item!(root, "wait", "orchestrator", "wait #{n}")
    alert!(root, "tick-step:sweep", "the sweep step fails")

    body = Orchestrator.brief(root).body

    assert shown(body, ~r/: wait \d$/m) == 3
    assert more(body, "orchestrator wait: mix lagrange.loop inbox --for orchestrator") == 2
    assert shown(body, ~r/the sweep step fails/) == 1
  end

  defp shown(text, row), do: length(Regex.scan(row, text))

  defp more(text, label) do
    [_, n] = Regex.run(~r/^  \+(\d+) more #{Regex.escape(label)}(?:;.*)?$/m, text)
    String.to_integer(n)
  end

  defp alert!(root, key, reason) do
    Ash.create!(
      Item,
      %{repo_root: root, kind: "alert", addressee: "person", reason: reason, key: key},
      action: :open
    )
  end

  @tag scenario: "coding-loop/FR-196/S7"
  test "the ledger refuses what is not a pointer, through the command and the store", %{dir: dir} do
    root = fixture(dir)
    long = String.duplicate("a", 281)

    for put <- [
          fn kind, key, text, state ->
            loop!(root, "ledger", ["put", kind, key, text] ++ state)
          end,
          fn kind, key, text, state ->
            opts = if state == [], do: [], else: [state: List.last(state)]

            case Orchestrator.put(root, kind, key, text, opts) do
              {:ok, _} -> :ok
              {:error, reason} -> raise Mix.Error, message: reason
            end
          end
        ] do
      assert_raise Mix.Error, ~r/kind "notes" is not a ledger kind/, fn ->
        put.("notes", "n", "text", [])
      end

      assert_raise Mix.Error, ~r/state "finished" is not a state of lane/, fn ->
        put.("lane", "x", "text", ["--state", "finished"])
      end

      assert_raise Mix.Error, ~r/over the limit of 280/, fn -> put.("plan", "p", long, []) end
      put.("plan", "p", String.duplicate("a", 280), [])
    end

    {:ok, _} =
      Orchestrator.put(root, "decision", "d", "keep x",
        person: "ann",
        data: %{"what" => "w", "why" => "y", "evidence" => ["a.ex"], "undo" => "none"}
      )

    assert_raise Mix.Error, ~r/decision d is unchangeable/, fn ->
      loop!(root, "ledger", ["put", "decision", "d", "drop x"])
    end

    assert {:error, reason} = Orchestrator.put(root, "decision", "d", "drop x")
    assert reason =~ "decision d is unchangeable"

    assert [%{kind: "decision", text: "keep x", rev: 0}, %{kind: "plan", rev: 1}] =
             root |> Orchestrator.list() |> Enum.sort_by(& &1.kind)

    refute Enum.any?(Ash.read!(LedgerEntry), &(&1.kind == "notes" or &1.state == "finished"))
  end

  @tag scenario: "coding-loop/FR-196/S8"
  test "lane mode needs no runner", %{dir: dir} do
    root = fixture(dir)

    for key <- ["a", "b", "c"],
        do: {:ok, _} = Orchestrator.put(root, "lane", key, "lane/#{key}", person: "ann")

    {:ok, _} = Orchestrator.put(root, "merge", "a", "after b", person: "ann")

    body = loop!(root, "brief", ["--orchestrator"])

    assert body =~ "loops:\n  (none)\n"
    assert body =~ "lanes:\n  lane a running rev 0 by ann: lane/a\n  lane b running"
    assert body =~ "merge queue:\n  merge a queued rev 0 by ann: after b\n"
    assert Ash.read!(Loop) == [] and Ash.read!(TaskRun) == []
  end
end
