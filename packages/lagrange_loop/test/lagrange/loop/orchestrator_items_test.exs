defmodule Lagrange.Loop.OrchestratorItemsTest do
  # protects: coding-loop/FR-1618 the inbox wait and its durable cursor.
  # protects: coding-loop/FR-1620 host faults and check-host run ends.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  alias Lagrange.Loop.{HostFaults, Inbox}
  alias Lagrange.Loop.Store.{InboxCursor, Item, LedgerEntry}

  defp open!(root, addressee, reason),
    do:
      Ash.create!(
        Item,
        %{repo_root: root, kind: "question", addressee: addressee, reason: reason},
        action: :open
      )

  defp wait(root, seconds, opts \\ []),
    do:
      Inbox.wait_from(
        root,
        "orchestrator",
        seconds,
        Keyword.merge([client: "dev2", poll_ms: 20], opts)
      )

  defp cursor(root) do
    InboxCursor |> Ash.read!() |> Enum.find(&(&1.repo_root == root and &1.client == "dev2"))
  end

  describe "coding-loop/FR-1618" do
    @describetag :fr1618

    @tag scenario: "coding-loop/FR-1618/S1"
    test "a wait returns at the first new item of its addressee", %{dir: dir} do
      root = repo!(dir, %{})
      open!(root, "orchestrator", "old")
      assert [%{reason: "old"}] = wait(root, 1, from_start: true)

      waiter = Task.async(fn -> wait(root, 30) end)
      open!(root, "person", "someone else's")
      assert Task.yield(waiter, 200) == nil
      new = open!(root, "orchestrator", "new")

      assert [%{id: id}] = Task.await(waiter, 5000)
      assert id == new.id
      assert Map.has_key?(cursor(root).seen, new.id)
    end

    @tag scenario: "coding-loop/FR-1618/S2"
    test "a new session reads from the old cursor", %{dir: dir} do
      root = repo!(dir, %{})
      open!(root, "orchestrator", "A")
      open!(root, "orchestrator", "B")
      assert [_, _] = wait(root, 1, from_start: true)
      open!(root, "orchestrator", "C")

      assert [%{reason: "C"}] = Task.await(Task.async(fn -> wait(root, 1) end))
      assert wait(root, 0) == []
    end

    @tag scenario: "coding-loop/FR-1618/S2"
    test "an item that changed after the cursor prints again", %{dir: dir} do
      root = repo!(dir, %{})
      item = open!(root, "orchestrator", "first")
      assert [_] = wait(root, 1, from_start: true)
      Ash.update!(item, %{reason: "second"}, action: :revise)
      assert [%{reason: "second"}] = wait(root, 1)
    end

    @tag scenario: "coding-loop/FR-1618/S3"
    test "a wait that times out prints nothing and keeps the cursor", %{dir: dir} do
      root = repo!(dir, %{})
      open!(root, "orchestrator", "A")
      assert [_] = wait(root, 1, from_start: true)
      before = cursor(root)

      {micros, []} = :timer.tc(fn -> wait(root, 1) end)
      assert micros >= 900_000
      assert cursor(root).seen == before.seen
      assert cursor(root).seen_at == before.seen_at
    end

    test "a first wait with no cursor reads from the items open now", %{dir: dir} do
      root = repo!(dir, %{})
      open!(root, "orchestrator", "before")
      assert wait(root, 0) == []
      open!(root, "orchestrator", "after")
      assert [%{reason: "after"}] = wait(root, 1)
    end

    test "the command takes --for, --client and --from-start", %{dir: dir} do
      root = repo!(dir, %{})
      open!(root, "orchestrator", "waiting item")

      out =
        ExUnit.CaptureIO.capture_io(fn ->
          File.cd!(root, fn ->
            Mix.Tasks.Lagrange.Loop.command(
              ~w(inbox --for orchestrator --wait 1 --client dev2 --from-start),
              []
            )
          end)
        end)

      assert out =~ "waiting item"
    end
  end

  defp keys(root), do: root |> Inbox.rows() |> Enum.map(& &1.key) |> Enum.sort()

  defp host(name, opts \\ []),
    do: %{
      name: name,
      accounts: [%{name: "dev1", user: true}],
      ignore_units: Keyword.get(opts, :ignore, [])
    }

  defp units(table) do
    fn host, account ->
      case Agent.get(table, &Map.get(&1, host.name)) do
        :unreachable -> :unreachable
        list -> {:ok, Map.get(list, account.name, [])}
      end
    end
  end

  defp table!(state), do: start_supervised!({Agent, fn -> state end})

  describe "coding-loop/FR-1620" do
    @describetag :fr1620

    @tag scenario: "coding-loop/FR-1620/S1"
    test "a failed user unit opens one item and closes when it recovers", %{dir: dir} do
      root = repo!(dir, %{})
      table = table!(%{"H" => %{"dev1" => ["lagrange-answer@x.service"]}})
      opts = [fleet: [host("H")], units: units(table)]

      HostFaults.tick(root, opts)
      HostFaults.tick(root, opts)
      assert keys(root) == ["unit:H:dev1:lagrange-answer@x.service"]
      assert [%{addressee: "orchestrator"}] = Inbox.rows(root)

      Agent.update(table, &%{&1 | "H" => %{"dev1" => []}})
      HostFaults.tick(root, opts)
      assert keys(root) == []
    end

    @tag scenario: "coding-loop/FR-1620/S1"
    test "a closed fault does not open again within one hour", %{dir: dir} do
      root = repo!(dir, %{})
      table = table!(%{"H" => %{"dev1" => ["a.service"]}})
      now = DateTime.utc_now()
      opts = [fleet: [host("H")], units: units(table), now: now]

      HostFaults.tick(root, opts)
      Agent.update(table, &%{&1 | "H" => %{"dev1" => []}})
      HostFaults.tick(root, opts)
      Agent.update(table, &%{&1 | "H" => %{"dev1" => ["a.service"]}})
      HostFaults.tick(root, opts)
      assert keys(root) == []

      HostFaults.tick(root, Keyword.put(opts, :now, DateTime.add(now, 3700)))
      assert keys(root) == ["unit:H:dev1:a.service"]
    end

    @tag scenario: "coding-loop/FR-1620/S2"
    test "an ignored unit and an unreachable host", %{dir: dir} do
      root = repo!(dir, %{})
      table = table!(%{"H" => %{"dev1" => ["docker.service"]}, "K" => :unreachable})

      HostFaults.tick(root,
        fleet: [host("H", ignore: ["docker.service"]), host("K")],
        units: units(table)
      )

      assert keys(root) == ["host_unreachable:K"]
    end

    @tag scenario: "coding-loop/FR-1620/S2"
    test "an unreachable host keeps the unit items it had", %{dir: dir} do
      root = repo!(dir, %{})
      table = table!(%{"K" => %{"dev1" => ["a.service"]}})
      opts = [fleet: [host("K")], units: units(table)]
      HostFaults.tick(root, opts)
      Agent.update(table, &%{&1 | "K" => :unreachable})
      HostFaults.tick(root, opts)
      assert keys(root) == ["host_unreachable:K", "unit:K:dev1:a.service"]
    end

    @tag scenario: "coding-loop/FR-1620/S3"
    test "a queue with no lander is named; a live lander is not", %{dir: dir} do
      root = repo!(dir, %{})
      now = DateTime.utc_now()
      old = %{"branch" => "lane/x", "queued" => DateTime.to_iso8601(DateTime.add(now, -3000))}
      limits = %{settle_s: 300, max_wait_s: 1200}
      base = [fleet: [], now: now, land_limits: limits]

      HostFaults.tick(root, [{:land, fn _ -> %{lander: %{"pid" => "1"}, queue: [old]} end} | base])

      assert keys(root) == []

      HostFaults.tick(root, [{:land, fn _ -> %{lander: nil, queue: [old]} end} | base])
      assert [%{key: key, reason: reason}] = Inbox.rows(root)
      assert key == "lander:#{Path.basename(root)}"
      assert reason =~ "lane/x" and reason =~ "3000"

      HostFaults.tick(root, [{:land, fn _ -> %{lander: nil, queue: []} end} | base])
      assert keys(root) == []
    end

    @tag scenario: "coding-loop/FR-1620/S4"
    test "a recorded check-host run that ended is named once", %{dir: dir} do
      root = repo!(dir, %{})

      Ash.create!(
        LedgerEntry,
        %{
          repo_root: root,
          kind: "lane",
          key: "x",
          state: "running",
          text: "x",
          person: "p",
          data: %{"gate_run" => "R"}
        },
        action: :write
      )

      opts = [fleet: [], gate_status: fn _repo, "R" -> {:ended, 0, "2"} end]
      HostFaults.tick(root, opts)
      HostFaults.tick(root, opts)
      assert keys(root) == ["gate:R"]
      assert [%{reason: reason}] = Inbox.rows(root)
      assert reason =~ "exit 0" and reason =~ "seat 2"

      Ash.update!(hd(Inbox.rows(root)), %{}, action: :close)
      HostFaults.tick(root, opts)
      assert keys(root) == []
    end

    @tag scenario: "coding-loop/FR-1620/S4"
    test "a run still going opens nothing", %{dir: dir} do
      root = repo!(dir, %{})

      Ash.create!(
        LedgerEntry,
        %{
          repo_root: root,
          kind: "lane",
          key: "x",
          state: "running",
          text: "x",
          person: "p",
          data: %{"gate_run" => "R"}
        },
        action: :write
      )

      HostFaults.tick(root, fleet: [], gate_status: fn _, _ -> :running end)
      assert keys(root) == []
    end
  end
end
