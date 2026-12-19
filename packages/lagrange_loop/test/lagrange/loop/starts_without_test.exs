# protects: coding-loop/FR-10464 a dependent that starts without a change the
# person deferred by scope is recorded once; plain ExUnit because the item is
# kept by the inbox's sync, which no example table of a resource action reads
defmodule Lagrange.Loop.StartsWithoutTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox

  defp items(root), do: for(i <- Inbox.rows(root), i.kind == "starts_without", do: i)

  @tag scenario: "coding-loop/FR-10464/S1"
  test "coding-loop/FR-10464/S1 one item per dependent, kept across ticks and closed with the hold",
       %{dir: dir} do
    root = Path.join(dir, "repo")
    hold = "1C parity goldens, deferred to v3 by the owner"

    rows = [
      %{id: "reports", starts_without: %{"goldens" => hold}},
      %{id: "ledger", starts_without: %{}},
      %{id: "plain"}
    ]

    Inbox.starts_without(root, rows)
    Inbox.starts_without(root, rows)

    assert [%{change: "reports", key: "starts_without:reports", reason: reason}] = items(root)
    assert reason == "starts without goldens: goldens deferred by the owner, " <> hold

    Inbox.starts_without(root, [%{id: "reports", starts_without: %{}}])
    assert items(root) == []
  end
end
