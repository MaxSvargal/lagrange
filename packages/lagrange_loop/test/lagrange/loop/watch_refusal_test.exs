# protects: coding-loop/FR-312 the watch backs off an identical refusal
defmodule Lagrange.Loop.WatchRefusalTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Inbox, Runner}
  alias Lagrange.Loop.Store.{Event, Item, Loop}

  @models "models: [coder: \"opus\", planner: \"opus\", reviewer: \"sonnet\", fallback: \"sonnet\"]"
  @unknown "fails openspec validate --strict: Unknown item"

  defp fixture(dir, changes \\ %{"c" => planned()}) do
    repo!(dir, Map.put(changes, "d", unplanned()),
      config: "[plan_approval: :auto, #{@models}]",
      openspec: "[validate: [\"true\"]]"
    )
  end

  # The watch's start seam: each start runs the runner's preflight, refused with `why`
  # while `why` returns text, and otherwise leaves the watch's loop live (one live loop
  # per change, `coding-loop/FR-293`); it records the start to the test.
  defp starts(root, why) do
    test = self()

    fn kind, changes, o ->
      send(test, {:started, kind, changes})

      case why.() do
        nil ->
          :ok

        text ->
          mode = if kind == "plan", do: :plan, else: :code
          validate = fn _root, change -> {:error, "#{change} #{text}"} end

          Runner.run(
            root,
            changes,
            Keyword.merge(o,
              mode: mode,
              preflight: [validate: validate],
              prepare: false,
              agent: ScriptedAgent,
              agent_opts: [script: ScriptedAgent.start([])]
            )
          )
      end
    end
  end

  defp watch(root, at, why) do
    tick(root, now: at, start: starts(root, why))
  end

  defp last_refusal(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "refused_start")
    |> Ash.read!()
    |> Enum.map(& &1.inserted_at)
    |> Enum.max(DateTime, fn -> nil end)
  end

  defp loops(root),
    do: Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()

  defp started?(kind \\ "code") do
    receive do
      {:started, ^kind, _} -> true
    after
      0 -> false
    end
  end

  defp refuse_once(root, why \\ fn -> @unknown end) do
    at = last_refusal(root)
    now = if at, do: DateTime.add(at, 5 * 3600), else: DateTime.utc_now()
    watch(root, now, why)
    assert started?()
    last_refusal(root)
  end

  @tag scenario: "coding-loop/FR-312/S1"
  test "a base move does not repeat a refusal", %{dir: dir} do
    root = fixture(dir)
    t = refuse_once(root)
    [refused] = loops(root)

    write!(root, "openspec/changes/d/proposal.md", "# d\n\nMore.\n")
    git!(root, ["commit", "-q", "-am", "d: more"])

    decision = watch(root, DateTime.add(t, 300), fn -> @unknown end)

    refute started?()
    assert length(loops(root)) == 1
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ String.slice(refused.id, 0, 8)
    assert reason =~ "Unknown item"
    assert reason =~ "1 identical"
    assert reason =~ t |> DateTime.add(900) |> DateTime.truncate(:second) |> DateTime.to_iso8601()
  end

  @tag scenario: "coding-loop/FR-312/S2"
  test "the backoff doubles and is capped", %{dir: dir} do
    root = fixture(dir)
    refuse_once(root)
    t = refuse_once(root)

    watch(root, DateTime.add(t, 29 * 60), fn -> @unknown end)
    refute started?()
    watch(root, DateTime.add(t, 31 * 60), fn -> @unknown end)
    assert started?()

    for _ <- 1..6, do: refuse_once(root)
    last = last_refusal(root)

    watch(root, DateTime.add(last, 4 * 3600 - 60), fn -> @unknown end)
    refute started?()
    watch(root, DateTime.add(last, 4 * 3600 + 60), fn -> @unknown end)
    assert started?()
  end

  @tag scenario: "coding-loop/FR-312/S3"
  test "a changed change or reason starts at once", %{dir: dir} do
    root = fixture(dir)
    refuse_once(root)
    t = refuse_once(root)

    write!(root, "openspec/changes/c/tasks.md", tasks(["1.1 Do the work again {tokens: 1000}"]))
    git!(root, ["commit", "-q", "-am", "c: tasks"])

    watch(root, DateTime.add(t, 60), fn -> "fails openspec validate --strict: Missing spec" end)
    assert started?()
    t2 = last_refusal(root)

    decision = watch(root, DateTime.add(t2, 60), fn -> nil end)
    refute started?()
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ "Missing spec"
    assert reason =~ "1 identical"

    assert reason =~
             t2 |> DateTime.add(900) |> DateTime.truncate(:second) |> DateTime.to_iso8601()
  end

  @tag scenario: "coding-loop/FR-312/S4"
  test "a refused plan run is retried after its backoff", %{dir: dir} do
    root = fixture(dir, %{"c" => unplanned("status: approved\n")})

    watch(root, DateTime.utc_now(), fn -> @unknown end)
    assert started?("plan")
    t = last_refusal(root)

    decision = watch(root, DateTime.add(t, 10 * 60), fn -> @unknown end)
    assert decision.plan == []
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    refute reason =~ "without landing"
    assert reason =~ "Unknown item"

    assert watch(root, DateTime.add(t, 16 * 60), fn -> @unknown end).plan == ["c"]
  end

  @tag scenario: "coding-loop/FR-312/S5"
  test "the orchestrator hears of a repeated refusal once", %{dir: dir} do
    root = fixture(dir)
    refused = fn -> Enum.filter(Inbox.items(root), &(&1.key == "refused:c:code")) end

    t = refuse_once(root)
    watch(root, DateTime.add(t, 60), fn -> @unknown end)
    assert refused.() == []

    t = refuse_once(root)
    watch(root, DateTime.add(t, 60), fn -> @unknown end)
    assert [item] = refused.()
    assert item.addressee == "orchestrator"
    assert item.reason =~ "2 times"
    assert item.reason =~ "Unknown item"

    t = refuse_once(root)
    watch(root, DateTime.add(t, 60), fn -> @unknown end)
    assert [again] = refused.()
    assert again.id == item.id
    assert again.reason =~ "3 times"

    watch(root, DateTime.add(t, 5 * 3600), fn -> nil end)
    assert started?()
    watch(root, DateTime.add(t, 5 * 3600 + 60), fn -> nil end)
    assert refused.() == []

    assert [%{closed_at: closed}] =
             Item
             |> Ash.Query.for_read(:keyed, %{repo_root: root, key: "refused:c:code"})
             |> Ash.read!()

    assert closed
  end

  @tag scenario: "coding-loop/FR-10246/S1"
  test "changed settings end the backoff of an identical refusal", %{dir: dir} do
    root = fixture(dir)
    refuse_once(root)
    t = refuse_once(root)

    watch(root, DateTime.add(t, 60), fn -> @unknown end)
    refute started?()

    gatehouse = Path.join(root, ".gatehouse.exs")

    File.write!(
      gatehouse,
      String.replace(
        File.read!(gatehouse),
        "plan_approval: :auto",
        "plan_approval: :auto, session_tokens: 123_456"
      )
    )

    git!(root, ["commit", "-q", "-am", "settings"])

    watch(root, DateTime.add(t, 120), fn -> @unknown end)
    assert started?()
  end
end
