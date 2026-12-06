defmodule Lagrange.Loop.ClaimAutoTest do
  # protects: coding-loop/FR-612 - an automatic claim takes a free change or
  # refreshes the branch's own with the commit as head, and never takes from
  # another holder: it reports the conflict once and exits 0.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{ClaimAuto, Claims, Inbox}
  alias Lagrange.Loop.Store.Event

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    lane = Path.join(dir, "lane")
    git!(dir, ["clone", "-q", "-o", "server", remote, lane])
    git!(lane, ["config", "user.email", "lane@example.com"])
    git!(lane, ["config", "user.name", "Lane"])
    git!(lane, ["config", "commit.gpgsign", "false"])
    git!(lane, ["checkout", "-q", "-b", "lane/x"])
    write!(lane, "notes/h.txt", "h")
    git!(lane, ["add", "-A"])
    git!(lane, ["commit", "-q", "-m", "h"])
    {remote, lane, git!(lane, ["rev-parse", "HEAD"])}
  end

  defp host, do: System.cmd("hostname", []) |> elem(0) |> String.trim()

  defp plant!(dir, remote, change, branch, host, minutes_ago, head, base) do
    time =
      DateTime.utc_now() |> DateTime.add(-minutes_ago * 60, :second) |> DateTime.to_iso8601()

    file = Path.join(dir, "blob-#{change}")

    File.write!(
      file,
      Enum.join([branch, host, "", time, "n#{change}", "", head, base], "\n") <> "\n"
    )

    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
  end

  defp ref_lines(dir, remote, change),
    do:
      String.split(
        git!(dir, ["--git-dir", remote, "cat-file", "-p", "refs/claims/#{change}"]),
        "\n"
      )

  defp conflicts(root),
    do:
      Event |> Ash.read!() |> Enum.filter(&(&1.repo_root == root and &1.kind == "claim_conflict"))

  defp conflict_items(root),
    do: Enum.filter(Inbox.items(root), &((&1.key || "") =~ "claim_conflict"))

  @tag scenario: "coding-loop/FR-612/S3"
  test "an automatic claim takes a free change and refreshes its own with the commit as head",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    {remote, lane, h} = shared!(dir, root)
    m0 = git!(root, ["rev-parse", "main"])
    plant!(dir, remote, "d", "lane/x", host(), 30, m0, m0)

    assert ClaimAuto.run(lane, "c", "lane/x") == :taken
    assert ClaimAuto.run(lane, "d", "lane/x") == :refreshed

    for change <- ["c", "d"] do
      assert [branch, _host, _root, _time, _nonce, _pid, ^h, ^m0 | _] =
               ref_lines(dir, remote, change)

      assert branch == "lane/x"
    end

    assert tick(root).start == []
  end

  @tag scenario: "coding-loop/FR-612/S4"
  test "an automatic claim never takes from another holder and reports it once", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, _lane, _h} = shared!(dir, root)
    m0 = git!(root, ["rev-parse", "main"])
    plant!(dir, remote, "c", Claims.loop(root), host(), 5, m0, m0)
    before = ref_lines(dir, remote, "c")

    assert ClaimAuto.run(root, "c", "main@laptop") == :conflict
    assert ClaimAuto.run(root, "c", "main@laptop") == :conflict

    assert ref_lines(dir, remote, "c") == before
    assert [event] = conflicts(root)
    assert event.change == "c"
    assert event.data["holder"] =~ Claims.loop(root)
    assert event.data["claimant"] == "main@laptop"
    assert event.data["commit"] =~ ~r/\A[0-9a-f]{40}\z/
    assert [item] = conflict_items(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "c"
    assert item.reason =~ "main@laptop"
  end
end
