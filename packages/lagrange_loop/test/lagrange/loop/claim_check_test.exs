defmodule Lagrange.Loop.ClaimCheckTest do
  @moduledoc """
  `coding-loop/FR-403`: a claim is an ownership record; the claim command,
  the watch and the lane start command take a change whose work overlaps a
  live claim on another change, and overlapping work merges at the landing.
  """
  # protects: coding-loop/FR-403
  use Lagrange.Loop.Case, async: false

  @modifies """
  ## MODIFIED Requirements

  ### Requirement: `fixture-verification/FR-005` - a requirement

  Text SHALL hold.
  """

  @lock "req:fixture-verification/FR-005"

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    lane = Path.join(dir, "lane")
    git!(dir, ["clone", "-q", "-o", "server", remote, lane])
    git!(lane, ["checkout", "-q", "-b", "lane/b"])
    {remote, lane}
  end

  defp modifying!(dir),
    do: repo!(dir, %{"b" => planned("status: approved\n", %{spec: @modifies})})

  defp plant!(dir, remote, change, claimant, host, root, hours_ago, locks) do
    time = DateTime.utc_now() |> DateTime.add(-hours_ago * 3600, :second) |> DateTime.to_iso8601()
    file = Path.join(dir, "blob-#{change}")
    lines = [claimant, host, root, time, "n#{change}", "1"] ++ locks
    File.write!(file, Enum.join(lines, "\n") <> "\n")
    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
  end

  defp claim_ref(remote, change),
    do: git!(Path.dirname(remote), ["--git-dir", remote, "for-each-ref", "refs/claims/#{change}"])

  defp mix_loop(dir, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(dir, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  @tag scenario: "coding-loop/FR-403/S1"
  test "the claim command and the lane start command take a change another claim overlaps",
       %{dir: dir} do
    root = modifying!(dir)
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "a", "lane/a", "laptop", "/elsewhere", 2, [@lock])

    assert :ok = Lagrange.Loop.Config.lane_claim(lane, "b", "lane/b")
    assert claim_ref(remote, "b") != ""

    git!(dir, ["--git-dir", remote, "update-ref", "-d", "refs/claims/b"])
    mix_loop(lane, ["claim", "b"])
    assert claim_ref(remote, "b") != ""
  end

  @tag scenario: "coding-loop/FR-403/S2"
  test "the watch starts both of two overlapping changes in one tick", %{dir: dir} do
    spec = planned("status: approved\n", %{spec: @modifies})
    root = repo!(dir, %{"a" => spec, "b" => spec})
    {remote, _lane} = shared!(dir, root)
    plant!(dir, remote, "c", "lane/c", "laptop", "/elsewhere", 2, [@lock])

    assert tick(root).start == [["a"], ["b"]]
    assert claim_ref(remote, "a") != ""
    assert claim_ref(remote, "b") != ""
  end

  @tag scenario: "coding-loop/FR-403/S3"
  test "a lapsed claim on another change refuses nothing", %{dir: dir} do
    root = modifying!(dir)
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "a", "lane/a", "laptop", "/elsewhere", 1000, [@lock])

    mix_loop(lane, ["claim", "b"])
    assert claim_ref(remote, "b") != ""
  end
end
