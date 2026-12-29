defmodule Lagrange.Loop.ClaimsLapseMergedTest do
  # protects: a claim ends by itself once its branch's work is on the
  # mirror's main or once its holder stops committing, so the loop resumes
  # the change with no person releasing anything.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Claims, HostProfile, Inbox}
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
    {remote, lane}
  end

  defp commit!(lane, name) do
    write!(lane, "notes/#{name}.txt", name)
    git!(lane, ["add", "-A"])
    git!(lane, ["commit", "-q", "-m", name])
    git!(lane, ["rev-parse", "HEAD"])
  end

  defp plant!(dir, remote, change, branch, minutes_ago, head, base) do
    time =
      DateTime.utc_now() |> DateTime.add(-minutes_ago * 60, :second) |> DateTime.to_iso8601()

    file = Path.join(dir, "blob-#{change}")
    lines = [branch, "laptop", "", time, "n#{change}", "", head, base]
    File.write!(file, Enum.join(lines, "\n") <> "\n")
    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
  end

  defp reported(dir, text) do
    write!(dir, "reports/x.report", text)

    [
      profile: %{
        HostProfile.load!(dir, %{"HOME" => dir})
        | lane_reports: Path.join(dir, "reports")
      }
    ]
  end

  defp lapsed(root),
    do: Event |> Ash.read!() |> Enum.filter(&(&1.repo_root == root and &1.kind == "claim_lapsed"))

  defp lapse_items(root), do: Enum.filter(Inbox.items(root), &((&1.key || "") =~ "claim_lapsed"))

  @tag scenario: "coding-loop/FR-611/S1"
  test "a landed branch drops its claim with one event and no item", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, lane} = shared!(dir, root)
    m0 = git!(root, ["rev-parse", "HEAD"])
    h1 = commit!(lane, "h1")
    git!(lane, ["push", "-q", "server", "lane/x:main"])
    plant!(dir, remote, "c", "lane/x", 5, h1, m0)

    decision = tick(root, reported(dir, "x-READY #{h1}\nx-DONE #{h1}\n"))

    assert decision.start == [["c"]]
    refute Claims.read(root)["c"] =~ "lane/x"
    assert [event] = lapsed(root)
    assert event.change == "c"
    assert event.data["holder"] =~ "lane/x"
    assert event.data["reason"] == "merged"
    assert event.data["head"] == h1
    assert lapse_items(root) == []
  end

  @tag scenario: "coding-loop/FR-611/S5"
  test "a landed hand-back keeps the claim of a lane that works on, until its time", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, lane} = shared!(dir, root)
    m0 = git!(root, ["rev-parse", "HEAD"])
    h1 = commit!(lane, "h1")
    git!(lane, ["push", "-q", "server", "lane/x:main"])

    for reports <- [[], reported(dir, "x-DONE #{m0}\nx-RELAUNCHED pass 2\nx-READY #{h1}\n")] do
      plant!(dir, remote, "c", "lane/x", 5, h1, m0)
      assert tick(root, reports).start == []
      assert Claims.read(root)["c"] == "lane/x on laptop"
      assert lapsed(root) == []
    end

    plant!(dir, remote, "c", "lane/x", 7 * 60, h1, m0)
    assert tick(root).start == [["c"]]
    assert [%{data: %{"reason" => "merged"}}] = lapsed(root)
    assert lapse_items(root) == []
  end

  @tag scenario: "coding-loop/FR-611/S2"
  test "a claim with no commit yet does not count as landed", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, _lane} = shared!(dir, root)
    m0 = git!(root, ["rev-parse", "HEAD"])
    plant!(dir, remote, "c", "lane/y", 1, m0, m0)

    assert tick(root).start == []
    assert Claims.read(root)["c"] == "lane/y on laptop"
    assert lapsed(root) == []
  end

  @tag scenario: "coding-loop/FR-611/S3"
  test "a branch that landed and went on keeps its claim", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, lane} = shared!(dir, root)
    m0 = git!(root, ["rev-parse", "HEAD"])
    commit!(lane, "h1")
    git!(lane, ["push", "-q", "server", "lane/x:main"])
    h2 = commit!(lane, "h2")
    git!(lane, ["push", "-q", "server", "lane/x"])
    plant!(dir, remote, "c", "lane/x", 5, h2, m0)

    assert tick(root).start == []
    assert Claims.read(root)["c"] == "lane/x on laptop"
    assert lapsed(root) == []
  end

  @tag scenario: "coding-loop/FR-611/S4"
  test "an idle claim lapses once with its reason and one item", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, lane} = shared!(dir, root)
    m0 = git!(root, ["rev-parse", "HEAD"])
    h1 = commit!(lane, "h1")
    git!(lane, ["push", "-q", "server", "lane/x"])
    plant!(dir, remote, "c", "lane/z", 7 * 60, h1, m0)

    assert tick(root).start == [["c"]]
    assert [item] = lapse_items(root)
    assert item.change == "c"
    tick(root)

    assert [event] = lapsed(root)
    assert event.data["reason"] == "idle"
    assert lapse_items(root) == []
  end

  @tag scenario: "coding-loop/FR-611/S1"
  test "a claim taken by the lane records its head and the mirror's main as base", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, lane} = shared!(dir, root)
    m0 = git!(root, ["rev-parse", "HEAD"])
    h1 = commit!(lane, "h1")

    assert Claims.claim(lane, "c", "lane/x") == :ok

    text =
      git!(Path.dirname(remote), ["--git-dir", remote, "cat-file", "-p", "refs/claims/c"])

    assert [_branch, _host, _root, _time, _nonce, _pid, ^h1, ^m0 | _] = String.split(text, "\n")
  end
end
