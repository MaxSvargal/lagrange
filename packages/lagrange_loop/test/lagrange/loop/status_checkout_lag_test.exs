# protects: coding-loop/FR-967 the status and the daily metrics show how far
# the loop's checkout lags its followed branch, and an old lag of loop code
# is one item until the lag is gone.
defmodule Lagrange.Loop.StatusCheckoutLagTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Status}

  defmodule Units do
    @moduledoc false
    def turns(_root, _opts), do: 0
    def run(_argv, _opts), do: {"", 0}
  end

  # A checkout detached at its fixture commit, and `origin/green` three
  # commits on: the oldest, `hours_ago` hours old, touches loop code, the
  # other two only docs, one hour old and new.
  defp lagging!(dir, hours_ago) do
    root = repo!(dir, %{})
    a = commit(root, "HEAD")
    now = System.os_time(:second)

    for {path, age} <- [
          {"packages/lagrange_loop/lib/x.ex", hours_ago * 3600 + 60},
          {"docs/a.md", 3600},
          {"docs/b.md", 0}
        ] do
      write!(root, path, "landed\n")
      git!(root, ["add", "-A"])
      at = "@#{now - age} +0000"

      git!(root, ["commit", "-q", "-m", "land #{path}"], [
        {"GIT_COMMITTER_DATE", at},
        {"GIT_AUTHOR_DATE", at}
      ])
    end

    git!(root, ["update-ref", "refs/remotes/origin/green", commit(root, "main")])
    git!(root, ["checkout", "-q", "--detach", a])
    root
  end

  defp watch_tick(root), do: tick(root, code_follow: [units: Units, compile: ["true"]])

  defp lag_items(root),
    do: root |> Inbox.items() |> Enum.filter(&String.starts_with?(&1.key || "", "checkout-lag:"))

  defp lag_line(root) do
    root |> Status.report() |> String.split("\n") |> Enum.find(&(&1 =~ "checkout:"))
  end

  defp today(root) do
    root |> Status.health_metrics(1, DateTime.utc_now()) |> hd()
  end

  @tag scenario: "coding-loop/FR-967/S1"
  test "the lag line counts commits and hours", %{dir: dir} do
    root = lagging!(dir, 7)

    line = lag_line(root)
    assert line =~ "checkout: 3 commits, 7 h behind origin/green"
    assert line =~ "(1 of loop code)"

    watch_tick(root)
    watch_tick(root)

    assert [item] = lag_items(root)
    assert item.key == "checkout-lag:" <> root

    day = today(root)
    assert day["checkout_lag_commits"] == 1
    assert day["checkout_lag_hours"] >= 7.0
  end

  @tag scenario: "coding-loop/FR-967/S2"
  test "no lag, no item", %{dir: dir} do
    root = lagging!(dir, 7)
    watch_tick(root)
    assert [_] = lag_items(root)

    git!(root, ["checkout", "-q", "--detach", "origin/green"])
    watch_tick(root)

    assert lag_line(root) =~ "checkout: 0 commits, 0 h behind origin/green"
    assert lag_items(root) == []
  end
end
