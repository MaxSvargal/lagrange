# protects: coding-loop/FR-10323 two claimants of overlapping locks, claiming at once from two
# clones, never both hold their claims, and reading or taking claims neither reads nor writes the
# shared root's FETCH_HEAD, which another fetch there may overwrite
defmodule Lagrange.Loop.ClaimsRaceTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Claims

  @locks ["path:ops/lib/shared.ex"]

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    lane = Path.join(dir, "lane")
    git!(dir, ["clone", "-q", "-o", "server", remote, lane])
    {remote, lane}
  end

  defp plant!(dir, remote, change, head, base) do
    time = DateTime.utc_now() |> DateTime.add(-300, :second) |> DateTime.to_iso8601()
    file = Path.join(dir, "blob-#{change}")
    lines = ["lane/x", "laptop", "", time, "n#{change}", "", head, base]
    File.write!(file, Enum.join(lines, "\n") <> "\n")
    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
  end

  @tag scenario: "coding-loop/FR-10323/S1"
  @tag timeout: 180_000
  test "two claimants of overlapping locks claiming at once never both hold", %{dir: dir} do
    root = repo!(dir, %{"a" => planned(), "b" => planned()})
    {_remote, lane} = shared!(dir, root)

    for round <- 1..8 do
      [a, b] =
        Task.await_many(
          [
            Task.async(fn -> Claims.claim(root, "a", "lane/a", locks: @locks) end),
            Task.async(fn -> Claims.claim(lane, "b", "lane/b", locks: @locks) end)
          ],
          60_000
        )

      live = Claims.live(root) |> Enum.map(& &1.change) |> Enum.sort()
      refute {a, b} == {:ok, :ok}, "round #{round}: both claims passed"
      refute live == ["a", "b"], "round #{round}: both claims stand"

      Claims.release(root, "a", "lane/a", true)
      Claims.release(lane, "b", "lane/b", true)
    end
  end

  @tag scenario: "coding-loop/FR-10323/S2"
  test "reading and taking claims leaves the shared root's FETCH_HEAD as it was", %{dir: dir} do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    {remote, _lane} = shared!(dir, root)
    base = git!(root, ["rev-parse", "HEAD"])
    plant!(dir, remote, "c", String.duplicate("1", 40), base)
    fetch_head = Path.expand(git!(root, ["rev-parse", "--git-path", "FETCH_HEAD"]), root)
    File.write!(fetch_head, "another fetch\n")

    assert [%{change: "c"}] = Claims.live(root)
    assert Claims.claim(root, "c", "lane/y", locks: []) == {:taken, "lane/x on laptop"}
    assert Claims.claim(root, "d", "lane/y", locks: []) == :ok

    assert File.read!(fetch_head) == "another fetch\n"
    assert git!(root, ["for-each-ref", "refs/gatehouse/fetched"]) == ""
  end
end
