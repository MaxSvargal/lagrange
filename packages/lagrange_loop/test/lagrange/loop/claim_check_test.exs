defmodule Lagrange.Loop.ClaimCheckTest do
  @moduledoc """
  `coding-loop/FR-403`: the claim command, the watch and the lane start
  command ask one claim check, which refuses a change whose claim overlaps
  a live one and names the lock, the holder, its host and its change; a
  lapsed claim refuses nothing.
  """
  # protects: coding-loop/FR-403
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Claims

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

  defp host, do: System.cmd("hostname", []) |> elem(0) |> String.trim()

  defp mix_loop(dir, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(dir, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  @tag scenario: "coding-loop/FR-403/S1"
  @tag subject: "coding-loop/FR-403/S1/claim-command-refuses-an-overlap"
  test "the claim command refuses an overlapping change and leaves no ref", %{dir: dir} do
    root = modifying!(dir)
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "a", "lane/a", "laptop", "/elsewhere", 2, [@lock])

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["claim", "b"]) end

    assert error.message =~ @lock
    assert error.message =~ "lane/a on laptop"
    assert error.message =~ "change a"
    assert claim_ref(remote, "b") == ""
  end

  @tag scenario: "coding-loop/FR-403/S2"
  @tag subject: "coding-loop/FR-403/S2/the-watch-waits"
  test "the watch does not start an overlapping change and names the holder", %{dir: dir} do
    root = modifying!(dir)
    {remote, _lane} = shared!(dir, root)
    plant!(dir, remote, "a", "lane/a", "laptop", "/elsewhere", 2, [@lock])

    decision = tick(root)

    assert decision.start == []
    refute_received {:started, _, _, _}
    assert {"b", reason} = List.keyfind(decision.waiting, "b", 0)

    assert reason =~
             "the requirement lock of fixture-verification/FR-005 held by lane/a on laptop"

    assert claim_ref(remote, "b") == ""
    assert Enum.any?(Lagrange.Loop.Inbox.items(root), &(&1.change == "b" and &1.reason == reason))
  end

  @tag subject: "coding-loop/FR-403/S2/two-overlapping-changes-in-one-tick"
  test "the watch starts one of two overlapping changes in a tick", %{dir: dir} do
    spec = planned("status: approved\n", %{spec: @modifies})
    root = repo!(dir, %{"a" => spec, "b" => spec})
    {remote, _lane} = shared!(dir, root)

    assert tick(root).start == [["a"]]
    assert claim_ref(remote, "a") != ""
    assert claim_ref(remote, "b") == ""
  end

  @tag scenario: "coding-loop/FR-403/S3"
  @tag subject: "coding-loop/FR-403/S3/a-lapsed-claim-refuses-nothing"
  test "a lapsed claim refuses no overlapping change", %{dir: dir} do
    root = modifying!(dir)
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "a", "lane/gone", host(), lane, 2, [@lock])

    mix_loop(lane, ["claim", "b"])

    assert claim_ref(remote, "b") != ""
  end

  @tag subject: "coding-loop/FR-403/S1/lane-start-command"
  test "the loop's section refuses the lane start command's claim", %{dir: dir} do
    root = modifying!(dir)
    {remote, lane} = shared!(dir, root)
    plant!(dir, remote, "a", "lane/a", "laptop", "/elsewhere", 2, [@lock])

    assert {:error, text} = Lagrange.Loop.Config.lane_claim(lane, "b", "lane/b")
    assert text =~ @lock and text =~ "lane/a on laptop"
    assert claim_ref(remote, "b") == ""

    git!(dir, ["--git-dir", remote, "update-ref", "-d", "refs/claims/a"])
    assert :ok = Lagrange.Loop.Config.lane_claim(lane, "b", "lane/b")
    assert [%{change: "b", locks: [@lock]}] = Claims.live(root)
  end
end
