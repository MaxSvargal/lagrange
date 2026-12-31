# protects: coding-loop/FR-10326 every hold carries an until, a limit hold its reset;
# coding-loop/FR-10327 the watch lifts a self-lifting hold past its until and makes any other
# one a critical person item, closed once the hold is lifted.
defmodule Lagrange.Loop.HoldExpiryTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{HoldExpiry, LimitHold}
  alias Lagrange.Loop.Store.{Hold, Item}

  defp place!(attrs),
    do: Ash.create!(Hold, Map.merge(%{reason: "r", by: "loop"}, attrs), action: :place)

  defp items(root) do
    Item
    |> Ash.Query.filter(repo_root == ^root and is_nil(closed_at))
    |> Ash.Query.load(:severity)
    |> Ash.read!()
    |> Enum.filter(&String.starts_with?(&1.key || "", "hold-expired:"))
  end

  @tag scenario: "coding-loop/FR-10326/S1"
  test "a hold placed without until gets one; a limit hold carries its reset" do
    now = DateTime.utc_now()
    reset = DateTime.add(now, 3600) |> DateTime.truncate(:second)
    :ok = LimitHold.place("acct-a", reset, "usage refused", "loop")
    [limit] = Ash.read!(Hold) |> Enum.filter(&(&1.target == "limit:acct-a"))
    assert DateTime.compare(limit.until, reset) == :eq

    room = place!(%{target: "load:x", lifts: "itself when the machine has room"})
    assert DateTime.diff(room.until, now) in 86_000..86_500

    pause = place!(%{target: "all", lifts: "resume", by: "ann"})
    assert DateTime.diff(pause.until, now) in (7 * 86_400 - 100)..(7 * 86_400 + 100)
  end

  @tag scenario: "coding-loop/FR-10327/S1"
  test "expired holds are lifted or escalated, never left standing silently", %{dir: dir} do
    root = Path.join(dir, "repo")
    past = DateTime.add(DateTime.utc_now(), -60)

    limit =
      place!(%{
        target: "limit:acct-b",
        lifts: "itself at " <> DateTime.to_iso8601(past),
        until: past
      })

    person = place!(%{repo_root: root, target: "all", lifts: "resume", by: "ann", until: past})
    future = place!(%{repo_root: root, target: "stream:s", lifts: "resume --stream s"})

    assert HoldExpiry.tick(root, DateTime.utc_now()) == 1
    assert Ash.get!(Hold, limit.id).lifted_by == "watch"
    assert Ash.get!(Hold, future.id).lifted_at == nil
    assert [%{severity: "critical", addressee: "person"} = item] = items(root)
    assert item.key == "hold-expired:" <> person.id

    Ash.update!(person, %{lifted_by: "ann"}, action: :lift)
    HoldExpiry.tick(root, DateTime.utc_now())
    assert items(root) == []
  end

  @tag scenario: "coding-loop/FR-10327/S2"
  @tag subject: "coding-loop/FR-10327/S2/a-hold-of-a-changes-file"
  test "a hold of a change's file has no bound to pass, and its open item closes", %{dir: dir} do
    root = Path.join(dir, "repo")
    past = DateTime.add(DateTime.utc_now(), -60)
    lifts = "commit removing `hold:`"
    file = %{repo_root: root, target: "change:c", reason: "to v3", lifts: lifts, until: past}
    hold = place!(Map.put(file, :by, "file"))

    Lagrange.Loop.Inbox.open(root, %{
      kind: "alert",
      addressee: "person",
      key: "hold-expired:" <> hold.id,
      reason: "opened before"
    })

    assert [_] = items(root)
    HoldExpiry.tick(root, DateTime.utc_now())
    assert items(root) == []
    assert Ash.get!(Hold, hold.id).lifted_at == nil
  end

  @tag scenario: "coding-loop/FR-10326/S2"
  test "a limit hold whose lifts names no time never raises in a turn" do
    place!(%{
      target: "limit:acct-c",
      lifts: "resume",
      until: DateTime.add(DateTime.utc_now(), 600)
    })

    assert %DateTime{} = LimitHold.until("acct-c")

    place!(%{
      target: "limit:acct-d",
      lifts: "resume",
      until: DateTime.add(DateTime.utc_now(), -1)
    })

    assert LimitHold.until("acct-d") == nil
  end
end
