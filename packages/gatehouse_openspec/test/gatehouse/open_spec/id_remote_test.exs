defmodule Gatehouse.OpenSpec.IdRemoteTest do
  # protects: id_next claims each id on the shared remote with an atomic ref create, so two clones never print one id, and an unreachable remote degrades to the local file (verification/FR-1158)
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{IdClaims, IdNext}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A bare remote named `server` and two clones of it, on branches `a` and
  # `b`; the remote is a directory in tmp and nothing else.
  defp fixture!(root) do
    seed = Path.join(root, "seed")
    config(seed, [])

    put(
      seed,
      "openspec/specs/verification/spec.md",
      Enum.map_join(1..10, "\n", fn n ->
        "### Requirement: `verification/FR-#{String.pad_leading("#{n}", 3, "0")}` Thing #{n}\n"
      end)
    )

    put(seed, "openspec/changes/README.md", "changes\n")
    git_init(seed)
    commit(seed, "fixture")

    remote = Path.join(root, "remote.git")
    git(root, ["init", "-b", "main", "-q", "--bare", remote])
    git(seed, ["push", "-q", remote, "main"])

    for name <- ~w(a b) do
      clone = Path.join(root, name)
      git(root, ["clone", "-q", "-o", "server", remote, clone])
      git(clone, ~w(config user.email t@example.com))
      git(clone, ~w(config user.name t))
      git(clone, ["checkout", "-q", "-b", name])
    end

    {Path.join(root, "a"), Path.join(root, "b"), remote}
  end

  defp reserve!(repo, count \\ 1) do
    {:ok, ids} = IdNext.reserve("verification", count, repo)
    ids
  end

  defp claimed(remote) do
    {out, 0} = System.cmd("git", ["ls-remote", remote, "refs/ids/*"])
    for line <- String.split(out, "\n", trim: true), do: line |> String.split("\t") |> List.last()
  end

  @tag scenario: "verification/FR-1158/S1"
  test "two clones in turn get distinct ids and the remote holds both", %{tmp_dir: root} do
    {a, b, remote} = fixture!(root)

    assert reserve!(a) == ["verification/FR-011"]
    assert reserve!(b) == ["verification/FR-012"]

    assert claimed(remote) == ["refs/ids/verification/FR-011", "refs/ids/verification/FR-012"]
  end

  @tag scenario: "verification/FR-1158/S2"
  test "a claim made after the listing is rejected and the caller takes the next number",
       %{tmp_dir: root} do
    {a, b, remote} = fixture!(root)

    assert IdClaims.claim(b, "server", "verification/FR-011", "b") == :ok
    assert IdClaims.claim(a, "server", "verification/FR-011", "a") == :taken
    assert claimed(remote) == ["refs/ids/verification/FR-011"]

    assert reserve!(a) == ["verification/FR-012"]
  end

  @tag scenario: "verification/FR-1158/S3"
  test "an unreachable remote does not block and the local file lists the id",
       %{tmp_dir: root} do
    {a, _b, remote} = fixture!(root)
    File.rm_rf!(remote)

    stderr = capture_io(:stderr, fn -> send(self(), {:ids, reserve!(a)}) end)

    assert_received {:ids, ["verification/FR-011"]}
    assert stderr =~ "claims not shared"
    assert File.read!(Path.join(a, ".git/gatehouse/ids.tsv")) =~ "verification/FR-011\ta\t"
  end

  @tag scenario: "verification/FR-1158/S4"
  test "an id the base declares frees its ref", %{tmp_dir: root} do
    {a, b, remote} = fixture!(root)

    assert reserve!(a) == ["verification/FR-011"]
    assert claimed(remote) == ["refs/ids/verification/FR-011"]

    git(a, ["checkout", "-q", "main"])

    put(
      a,
      "openspec/specs/verification/spec.md",
      File.read!(Path.join(a, "openspec/specs/verification/spec.md")) <>
        "### Requirement: `verification/FR-011` Thing 11\n"
    )

    commit(a, "declare 11")
    git(a, ["push", "-q", "server", "main"])
    git(b, ["fetch", "-q", "server", "main:main"])

    assert reserve!(b) == ["verification/FR-012"]
    assert claimed(remote) == ["refs/ids/verification/FR-012"]
  end

  @tag scenario: "verification/FR-1158/S5"
  test "a hand-picked id is claimed, and a taken one names its holder", %{tmp_dir: root} do
    {a, b, remote} = fixture!(root)

    assert IdNext.claim(["verification/FR-011"], b) == {:ok, ["verification/FR-011"]}

    assert {:error, message} = IdNext.claim(["verification/FR-011"], a)
    assert message =~ "held by b on"
    assert message =~ "verification/FR-012"

    assert IdNext.claim(["verification/FR-020"], a) == {:ok, ["verification/FR-020"]}
    assert "refs/ids/verification/FR-020" in claimed(remote)
    assert claimed(remote) |> length() == 2
  end

  @tag scenario: "verification/FR-1158/S7"
  test "a peek skips remote claims and records nothing", %{tmp_dir: root} do
    {a, b, remote} = fixture!(root)

    assert IdNext.claim(["verification/FR-011"], b) == {:ok, ["verification/FR-011"]}

    assert IdNext.next("verification", 1, a) == {:ok, ["verification/FR-012"]}
    assert claimed(remote) == ["refs/ids/verification/FR-011"]
    assert IdNext.next("verification", 1, a) == {:ok, ["verification/FR-012"]}
  end
end
