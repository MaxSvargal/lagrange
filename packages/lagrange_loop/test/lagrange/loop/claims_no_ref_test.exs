defmodule Lagrange.Loop.ClaimsNoRefTest do
  # protects: coding-loop/FR-939 reading a claim leaves no local ref on its
  # blob, which every later gc of the clone would fail to parse.
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.IdClaims
  alias Lagrange.Loop.Claims

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    remote
  end

  defp plant!(dir, remote, change, branch) do
    time = DateTime.utc_now() |> DateTime.to_iso8601()
    file = Path.join(dir, "blob-#{change}")

    File.write!(
      file,
      Enum.join([branch, "laptop", "/elsewhere/lane", time, "n#{change}"], "\n") <> "\n"
    )

    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
    sha
  end

  defp refs(root), do: git!(root, ["for-each-ref", "--format=%(objecttype) %(refname)"])

  defp local?(root, sha), do: match?({:ok, _}, git(root, ["cat-file", "-e", sha]))

  @tag scenario: "coding-loop/FR-939/S2"
  test "read/1 and info/4 return the holder and store no ref", %{dir: dir} do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    remote = shared!(dir, root)
    c = plant!(dir, remote, "c", "lane/c")
    d = plant!(dir, remote, "d", "lane/d")
    refute local?(root, c)
    refute local?(root, d)
    before = refs(root)

    assert %{branch: "lane/c", host: "laptop"} =
             IdClaims.info(root, "server", "c", "refs/claims/")

    assert refs(root) == before

    assert Claims.read(root)["d"] == "lane/d on laptop"
    assert refs(root) == before
    refute before =~ "claims"
    refute before =~ ~r/^(blob|tree) /m
  end
end
