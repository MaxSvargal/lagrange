defmodule Lagrange.Loop.InvariantsTest do
  # protects: coding-loop/FR-1956 an alert no inbox read returned reaches the
  # person channel once, and a stale collector heartbeat is a person alert.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Invariants}

  @repo "/srv/loop/lagrange"

  defp channel do
    me = self()
    fn message -> send(me, {:person, message}) end
  end

  defp alert!(key) do
    Inbox.open(@repo, %{
      kind: "alert",
      addressee: "orchestrator",
      reason: "a cause; act: an act",
      evidence: "a file",
      key: "alert:" <> key,
      data: %{"key" => key}
    })
  end

  describe "coding-loop/FR-1956/S1" do
    @describetag scenario: "coding-loop/FR-1956/S1"

    test "an unread alert reaches the person channel" do
      item = alert!("restarts:dev1:lagrange-loop-resher.service")
      now = DateTime.add(item.inserted_at, 31 * 60)

      assert ["alert:restarts:dev1:lagrange-loop-resher.service"] =
               Invariants.route(@repo, [], now, channel())

      assert_received {:person, message}
      assert message =~ "restarts:dev1:lagrange-loop-resher.service"

      assert Invariants.route(@repo, [], DateTime.add(now, 120), channel()) == []
      refute_received {:person, _}
    end

    test "an alert an inbox read returned after its raise stays with the orchestrator" do
      item = alert!("disk:/srv")
      Invariants.read!(@repo, DateTime.add(item.inserted_at, 60))

      assert Invariants.route(@repo, [], DateTime.add(item.inserted_at, 31 * 60), channel()) ==
               []

      refute_received {:person, _}
    end

    test "a read before the raise does not count" do
      before = DateTime.add(DateTime.utc_now(), -3600)
      Invariants.read!(@repo, before)
      item = alert!("disk:/home")

      assert ["alert:disk:/home"] =
               Invariants.route(@repo, [], DateTime.add(item.inserted_at, 31 * 60), channel())
    end
  end

  describe "coding-loop/FR-1956/S2" do
    @describetag scenario: "coding-loop/FR-1956/S2"

    test "a stale heartbeat is a person alert", %{dir: dir} do
      now = ~U[2026-12-01 12:00:00Z]
      path = Path.join(dir, "heartbeat.txt")
      File.write!(path, "#{DateTime.to_unix(now) - 11 * 60}\n")

      assert [alert] = Invariants.heartbeat(path, "130", now)
      assert alert.person
      assert alert.key == "heartbeat:130"
      assert alert.cause =~ "130" and alert.cause =~ "11 min old"

      File.write!(path, "#{DateTime.to_unix(now) - 9 * 60}\n")
      assert Invariants.heartbeat(path, "130", now) == []
    end
  end
end
