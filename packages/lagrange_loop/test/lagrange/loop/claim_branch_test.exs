defmodule Lagrange.Loop.ClaimBranchTest do
  # protects: an orchestrator keeps the server loop off a change a lane works
  # on with one command from any checkout, the loop's detached clone
  # included, and the lane drops that claim from its own host; status and
  # inbox show who holds what before anyone starts.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  alias Lagrange.Loop.Claims

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    host = Path.join(dir, "loophost")
    git!(dir, ["clone", "-q", "-o", "server", remote, host])
    git!(host, ["checkout", "-q", "--detach"])
    {remote, host}
  end

  defp claim_ref(remote, change),
    do: git!(Path.dirname(remote), ["--git-dir", remote, "for-each-ref", "refs/claims/#{change}"])

  defp claim_text(remote, change),
    do:
      git!(Path.dirname(remote), ["--git-dir", remote, "cat-file", "-p", "refs/claims/#{change}"])

  defp plant!(dir, remote, change, branch, host, root, hours_ago, minutes_ago \\ 0) do
    time =
      DateTime.utc_now()
      |> DateTime.add(-(hours_ago * 3600 + minutes_ago * 60), :second)
      |> DateTime.to_iso8601()

    file = Path.join(dir, "blob-#{change}")
    File.write!(file, Enum.join([branch, host, root, time, "n#{change}"], "\n") <> "\n")
    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
  end

  defp host, do: System.cmd("hostname", []) |> elem(0) |> String.trim()

  defp mix_loop(dir, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(dir, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  @tag subject: "coding-loop/FR-403/claim-takes-the-queued-changes"
  test "claim --branch takes the changes the lane queue names for the lane", %{dir: dir} do
    root = repo!(dir, %{"263-speed" => planned(), "255-gates" => planned(), "26-a" => planned()})
    {remote, host} = shared!(dir, root)
    queue = Path.join(dir, "queue.txt")
    File.write!(LagrangeTestKit.Env.get("LAGRANGE_LOOP_HOST"), inspect(lane_queue: queue))

    File.write!(queue, "rsold dev model\nrsspeed dev model resher changes=263,255-gates\n")
    mix_loop(host, ["claim", "--branch", "lane/rsspeed"])
    assert claim_text(remote, "263-speed") =~ "lane/rsspeed"
    assert claim_text(remote, "255-gates") =~ "lane/rsspeed"
    assert claim_ref(remote, "26-a") == ""
    assert Lagrange.Loop.Config.lane_changes(host, "rsold") == {:ok, []}

    error = assert_raise Mix.Error, fn -> mix_loop(host, ["claim", "--branch", "lane/rsold"]) end
    assert error.message =~ "names no change for lane/rsold"

    File.write!(queue, "rsspeed changes=999\n")

    error =
      assert_raise Mix.Error, fn -> mix_loop(host, ["claim", "--branch", "lane/rsspeed"]) end

    assert error.message =~ "names 999, no one change here"
  end

  @tag scenario: "coding-loop/FR-391/S1"
  test "the loop clone claims for a lane and the watch starts nothing for it", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, host} = shared!(dir, root)

    mix_loop(host, ["claim", "--branch", "lane/x", "c"])

    assert_received {:mix_shell, :info, [said]}
    assert said =~ "lane/x"
    assert [branch, _host, checkout | _] = String.split(claim_text(remote, "c"), "\n")
    assert branch == "lane/x"
    assert checkout == ""

    decision = tick(root)
    assert decision.start == []
    assert decision.plan == []
    refute_received {:started, _, _, _}
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ "claim held by lane/x on "
  end

  @tag scenario: "coding-loop/FR-391/S2"
  test "the lane releases from another host; another branch is refused", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, host} = shared!(dir, root)
    plant!(dir, remote, "c", "lane/x", "loophost", "", 0)

    error =
      assert_raise Mix.Error, fn -> mix_loop(host, ["release", "--branch", "lane/y", "c"]) end

    assert error.message =~ "lane/x on loophost"
    assert claim_ref(remote, "c") != ""

    mix_loop(host, ["release", "--branch", "lane/x", "c"])
    assert claim_ref(remote, "c") == ""
  end

  @tag scenario: "coding-loop/FR-391/S3"
  test "a taken change is refused with its holder", %{dir: dir} do
    root = repo!(dir, %{"c" => planned(), "d" => planned()})
    {remote, host} = shared!(dir, root)
    plant!(dir, remote, "d", "lane/y", "elsewhere-host", "", 0)
    assert tick(root).start == [["c"]]

    error = assert_raise Mix.Error, fn -> mix_loop(host, ["claim", "--branch", "lane/x", "c"]) end
    assert error.message =~ "claimed by #{Claims.loop(root)} on "

    error = assert_raise Mix.Error, fn -> mix_loop(host, ["claim", "--branch", "lane/x", "d"]) end
    assert error.message =~ "lane/y on elsewhere-host"
    assert claim_text(remote, "d") =~ "lane/y\n"

    mix_loop(host, ["claim", "--branch", "lane/y", "d"])
    assert claim_text(remote, "d") =~ "lane/y\n"
  end

  @tag scenario: "coding-loop/FR-391/S4"
  test "a name that is not a branch is refused before the remote is read", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, host} = shared!(dir, root)
    git!(host, ["remote", "set-url", "server", Path.join(dir, "gone.git")])

    for name <- ["loop:/x", "a b"] do
      error = assert_raise Mix.Error, fn -> mix_loop(host, ["claim", "--branch", name, "c"]) end
      assert error.message =~ "is not a branch name"
      refute error.message =~ "remote did not answer"
    end

    assert claim_ref(remote, "c") == ""
  end

  @tag scenario: "coding-loop/FR-391/S5"
  test "the plain claim from a detached HEAD is refused as before", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, host} = shared!(dir, root)

    error = assert_raise Mix.Error, fn -> mix_loop(host, ["claim", "c"]) end

    assert error.message ==
             "detached HEAD names no branch to claim for; check out a branch first"

    assert claim_ref(remote, "c") == ""
  end

  @tag scenario: "coding-loop/FR-391/S6"
  test "a named claim is not dropped as a gone checkout", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, host} = shared!(dir, root)
    plant!(dir, remote, "c", "lane/x", host(), "", 2)
    lane = Path.join(dir, "lane")
    git!(dir, ["clone", "-q", "-o", "server", remote, lane])
    git!(lane, ["checkout", "-q", "-b", "lane/z"])

    error = assert_raise Mix.Error, fn -> mix_loop(lane, ["claim", "c"]) end
    assert error.message =~ "lane/x on #{host()}"
    assert claim_text(remote, "c") =~ "lane/x\n"
    assert Claims.read(host)["c"] == "lane/x on #{host()}"
  end

  defp said do
    receive do
      {:mix_shell, :info, [line]} -> [line | said()]
    after
      0 -> []
    end
  end

  defp lane_and_loop_claims!(dir) do
    root =
      repo!(dir, %{"c" => planned(), "d" => planned()},
        config: "[on_wait: \"cat >> #{dir}/on_wait.log\"]"
      )

    {remote, _host} = shared!(dir, root)
    plant!(dir, remote, "c", "lane/x", "laptop", "", 0, 10)
    assert tick(root).start == [["d"]]
    root
  end

  @tag scenario: "coding-loop/FR-392/S1"
  test "status lists each claim with its branch, host and age", %{dir: dir} do
    root = lane_and_loop_claims!(dir)

    report = Lagrange.Loop.Status.report(root)
    assert report =~ ~r/^  c: claimed by lane\/x on laptop, (9|10|11)m old$/m
    assert report =~ ~r/^  d: claimed by #{Regex.escape(Claims.loop(root))} on /m

    claims = Lagrange.Loop.Status.json(root, Lagrange.Loop.HostProfile.load!(root))["claims"]
    assert [lane, loop] = claims
    assert %{"change" => "c", "branch" => "lane/x", "host" => "laptop"} = lane
    assert lane["age_minutes"] in 9..11
    assert %{"change" => "d", "host" => _} = loop
    assert loop["branch"] == Claims.loop(root)
  end

  @tag scenario: "coding-loop/FR-392/S2"
  test "inbox shows a lane's claim, not the loop's, and runs no on_wait", %{dir: dir} do
    root = lane_and_loop_claims!(dir)

    mix_loop(root, ["inbox"])

    rows = Enum.filter(said(), &String.contains?(&1, "\tnone\tclaim\t"))
    assert Enum.all?(rows, &String.starts_with?(&1, "lane/x\t"))
    assert [row] = rows
    assert row =~ "\tc\t"
    assert row =~ "lane/x on laptop"
    assert row =~ "mix lagrange.loop release --branch lane/x c"
    refute File.exists?(Path.join(dir, "on_wait.log"))
  end

  @tag scenario: "coding-loop/FR-392/S3"
  test "no claim, a lapsed claim and a silent remote list no claim", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {remote, _host} = shared!(dir, root)

    plain = fn ->
      assert Lagrange.Loop.Status.report(root) =~ "Claims: none"

      assert Lagrange.Loop.Status.json(root, Lagrange.Loop.HostProfile.load!(root))["claims"] ==
               []

      mix_loop(root, ["inbox"])
      lines = said()
      assert "nothing waits on a decision" in lines
      refute Enum.any?(lines, &String.contains?(&1, "\tclaim\t"))
    end

    plain.()
    plant!(dir, remote, "c", "lane/old", "laptop", "", 7)
    plain.()
    git!(root, ["remote", "set-url", "server", Path.join(dir, "gone.git")])
    plain.()
  end

  @tag scenario: "coding-loop/FR-391/S7"
  test "a silent remote takes and drops nothing", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    {_remote, host} = shared!(dir, root)
    git!(host, ["remote", "set-url", "server", Path.join(dir, "gone.git")])

    error = assert_raise Mix.Error, fn -> mix_loop(host, ["claim", "--branch", "lane/x", "c"]) end
    assert error.message =~ "no claim taken: remote did not answer"

    error =
      assert_raise Mix.Error, fn -> mix_loop(host, ["release", "--branch", "lane/x", "c"]) end

    assert error.message =~ "no claim dropped: remote did not answer"
  end
end
