defmodule Lagrange.Loop.SteerRevTest do
  # protects: coding-loop/FR-207 a steering command carries the rev it
  # read, and a stale one is refused with the fresh state.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO
  require Ash.Query

  alias Lagrange.Loop.{Orchestrator, Steer}
  alias Lagrange.Loop.Store.{Event, LedgerEntry, Subject}

  defp fixture(dir) do
    root = repo!(dir, %{"a" => planned(), "b" => planned()})
    root = File.cd!(root, fn -> File.cwd!() end)
    {:ok, _} = Lagrange.Loop.Priority.set(root, "b", 1, actor: :person)
    {:ok, _} = Lagrange.Loop.Priority.set(root, "a", 2, actor: :person)
    root
  end

  defp subject!(root, subject, rev, value, person, ago \\ 0) do
    at = DateTime.add(DateTime.utc_now(), -ago, :second)

    Ash.Seed.seed!(Subject, %{
      repo_root: root,
      subject: subject,
      value: value,
      rev: rev,
      person: person,
      updated_at: at
    })
  end

  defp rev(root, subject) do
    case Ash.get(Subject, %{repo_root: root, subject: subject}) do
      {:ok, s} -> s.rev
      _ -> 0
    end
  end

  defp stale_events(root) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == "steer_stale")
    |> Ash.read!()
  end

  defp head(root), do: git!(root, ["rev-parse", "HEAD"])

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  defp as(person), do: LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => person})

  defp at_once(acts) do
    tasks =
      for act <- acts do
        Task.async(fn ->
          receive do
            :go -> act.()
          end
        end)
      end

    Enum.each(tasks, &send(&1.pid, :go))
    Task.await_many(tasks, 30_000)
  end

  @tag scenario: "coding-loop/FR-207/S1"
  test "a stale steer is refused with the fresh state", %{dir: dir} do
    root = fixture(dir)
    set = subject!(root, "priority", 3, "b 1, a 2", "bo", 600)
    before = head(root)

    assert {:error, refusal} = Steer.priority(root, "a", 1, rev: 2, person: "ann")

    assert refusal =~ "stale"
    assert refusal =~ "priority is at rev 3"
    assert refusal =~ "b 1, a 2"

    assert refusal =~
             "set by bo at #{DateTime.to_iso8601(DateTime.truncate(set.updated_at, :second))}"

    assert head(root) == before
    assert Steer.order(root) == "b 1, a 2"
    assert rev(root, "priority") == 3
    assert [%{data: %{"subject" => "priority", "person" => "ann"}}] = stale_events(root)
  end

  @tag scenario: "coding-loop/FR-207/S2"
  test "a matching rev applies and raises it", %{dir: dir} do
    root = fixture(dir)
    subject!(root, "priority", 3, "b 1, a 2", "bo")

    assert {:ok, :applied, %{rev: 4, value: "a 1, b 1", person: "ann"}} =
             Steer.priority(root, "a", 1, rev: 3, person: "ann")

    assert Orchestrator.brief(root, base: "main").text =~ "rev: limits 0, priority 4\n"
    assert loop!(root, ["status"]) =~ "Rev: limits 0, priority 4\n"
    assert stale_events(root) == []
  end

  @tag :real_schemas
  @tag scenario: "coding-loop/FR-207/S3"
  test "two clients read the same rev", %{dir: dir} do
    for n <- 1..20 do
      root = Path.join(dir, "product#{n}")
      subject!(root, "limits", 5, "turns 3", "cy")

      results =
        at_once([
          fn -> Steer.limits(root, 4, rev: 5, person: "ann") end,
          fn -> Steer.limits(root, 6, rev: 5, person: "bo") end
        ])

      assert [{:ok, :applied, %{rev: 6} = won}] = Enum.filter(results, &match?({:ok, _, _}, &1))
      assert [{:error, refusal}] = Enum.filter(results, &match?({:error, _}, &1))
      assert refusal =~ "stale"
      assert refusal =~ "limits is at rev 6, #{won.value}, set by #{won.person}"
      assert rev(root, "limits") == 6
      assert [_] = stale_events(root)
    end
  end

  @tag :real_schemas
  @tag scenario: "coding-loop/FR-207/S4"
  test "different subjects do not conflict", %{dir: dir} do
    root = fixture(dir)
    subject!(root, "priority", 3, "b 1, a 2", "cy")
    subject!(root, "limits", 5, "turns 3", "cy")

    results =
      at_once([
        fn -> Steer.priority(root, "a", 1, rev: 3, person: "ann") end,
        fn -> Steer.limits(root, 4, rev: 5, person: "bo") end
      ])

    assert [{:ok, :applied, %{rev: 4}}, {:ok, :applied, %{rev: 6}}] = results
    assert stale_events(root) == []
  end

  @tag scenario: "coding-loop/FR-207/S5"
  test "a retry is idempotent", %{dir: dir} do
    root = fixture(dir)
    subject!(root, "priority", 3, "b 1, a 2", "bo")

    assert {:ok, :applied, %{rev: 4}} = Steer.priority(root, "a", 1, rev: 3, person: "ann")
    after_first = head(root)

    assert {:ok, :already_applied, %{rev: 4}} =
             Steer.priority(root, "a", 1, rev: 3, person: "ann")

    assert rev(root, "priority") == 4
    assert head(root) == after_first
    assert stale_events(root) == []
  end

  @tag scenario: "coding-loop/FR-207/S6"
  test "no rev from a chat is refused", %{dir: dir} do
    root = fixture(dir)
    before = head(root)

    assert {:error, refusal} = Steer.priority(root, "a", 1, surface: "mcp", person: "ann")
    assert refusal =~ "no rev"

    as("ann")

    error =
      assert_raise Mix.Error, fn ->
        loop!(root, ["priority", "a", "1", "--by", "orchestrator"])
      end

    assert error.message =~ "no rev"
    assert error.message =~ "--rev"
    assert head(root) == before
    assert Steer.order(root) == "b 1, a 2"
    assert rev(root, "priority") == 0
  end

  @tag scenario: "coding-loop/FR-207/S7"
  test "a person at a terminal may omit it", %{dir: dir} do
    root = fixture(dir)
    subject!(root, "priority", 3, "b 1, a 2", "bo")
    as("ann")

    out = loop!(root, ["priority", "a", "1"])

    assert out =~ "a: priority 1"
    assert out =~ "rev 4"
    assert Steer.order(root) == "a 1, b 1"

    assert {:ok, %{rev: 4, person: "ann"}} =
             Ash.get(Subject, %{repo_root: root, subject: "priority"})

    assert loop!(root, ["limits", "--turns", "2", "--rev", "0"]) =~ "turns: 2"
    assert rev(root, "limits") == 1
  end

  @tag scenario: "coding-loop/FR-207/S8"
  test "a ledger entry is a subject too", %{dir: dir} do
    root = fixture(dir)
    {:ok, _} = Orchestrator.put(root, "lane", "x", "lane/x first", person: "ann")
    {:ok, entry} = Orchestrator.put(root, "lane", "x", "lane/x from origin/main", person: "ann")
    assert entry.rev == 1

    assert {:error, refusal} =
             Orchestrator.put(root, "lane", "x", "lane/x mine", person: "bo", rev: 0)

    assert refusal =~ "stale"
    assert refusal =~ "lane x is at rev 1, lane/x from origin/main, set by ann"
    assert [%{text: "lane/x from origin/main", rev: 1}] = Ash.read!(LedgerEntry)
    assert [%{data: %{"subject" => "lane x", "person" => "bo"}}] = stale_events(root)

    as("bo")

    error =
      assert_raise Mix.Error, fn ->
        loop!(root, ["ledger", "put", "lane", "x", "lane/x mine", "--by", "orchestrator"])
      end

    assert error.message =~ "no rev"

    assert loop!(root, ["ledger", "put", "lane", "x", "lane/x mine", "--rev", "1"]) =~
             "lane/x mine"
  end
end
