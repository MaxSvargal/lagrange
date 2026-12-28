# protects: the loop_host play installs the prepush helper, `lagrange-prepush` starts one transient user unit per account that fetches, checks out the sha detached, cleans, installs and proves and returns at once, and `--wait` returns the recorded code with the failing lines (deployment/FR-256/S4), every seat clone of every prepush account and the loop checkout keep their recorded passes in one shared group-writable directory per repository, under the names the store setting gives (deployment/FR-263/S1 to S3), and the prepush runs since a SINCE it is given (deployment/FR-295/S1), a run of a branch other than main proves its commit merged with the mirror's main at its start and again on its gate's refresh, ends `stale base` on a conflict, and leaves a branch on main and main itself unmerged (deployment/FR-416/S1 to S4), and a green refreshed run names and publishes its merge, leased on its commit (deployment/FR-417/S1 to S3)
defmodule LagrangeHost.LoopHostPrepushTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  import Bitwise

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostPrepushCase

  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]
  @plain [%{"name" => "demo", "branch" => "develop"}]

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_, 0} = converge(dir, @marked)
      %{}
    end)
  end

  describe "deployment/FR-1596" do
    defp user_slice(dir),
      do: Path.join(home(dir), ".config/systemd/user/user.slice.d/10-lagrange.conf")

    defp weight(body),
      do: ~r/^CPUWeight=(\d+)$/m |> Regex.run(body) |> List.last() |> String.to_integer()

    @tag scenario: "deployment/FR-1596/S1"
    test "S1 a lane-gate host weighs the container slice above heavy.slice, and settles",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      {_, 0} = converge(dir, @marked)

      body = File.read!(user_slice(dir))
      heavy = File.read!(Path.join(home(dir), ".config/systemd/user/heavy.slice"))
      assert body =~ ~r/^\[Slice\]$/m, body
      assert body =~ ~r/^CPUWeight=2000$/m, body
      assert weight(body) > weight(heavy)

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    @tag scenario: "deployment/FR-1596/S2"
    test "S2 a host without lane-gate rows, or with the key empty, gets no file",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      {_, 0} = converge(dir, @marked)
      assert File.exists?(user_slice(dir))

      {_, 0} = converge(dir, @plain)
      refute File.exists?(user_slice(dir))

      {_, 0} = converge(dir, @marked, %{"lagrange_loop_container_cpu_weight" => ""})
      refute File.exists?(user_slice(dir))
    end
  end

  describe "deployment/FR-259/S1" do
    @describetag scenario: "deployment/FR-259/S1"

    test "the converge makes one clone per seat with the server remote, and settles",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      {out, 0} = converge(dir, @marked)

      for seat <- [1, 2] do
        assert File.dir?(Path.join(clone(dir, seat), ".git")), out
        assert git(~w(remote get-url server), cd: clone(dir, seat)) == mirror, out
      end

      refute File.exists?(clone(dir, 3))

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end
  end

  describe "deployment/FR-259/S2" do
    @describetag scenario: "deployment/FR-259/S2"
    setup :ready

    test "a second run starts in the second seat while the first is active",
         %{tmp_dir: dir, mirror: mirror, sha: sha, short: short} do
      {_, 0} = helper(dir, ["develop"])
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")

      other = git(~w(commit-tree -m other develop^{tree} -p #{sha}), cd: Path.join(dir, "work"))
      git(~w(push #{mirror} #{other}:refs/heads/other), cd: Path.join(dir, "work"))
      other_short = String.slice(other, 0, 8)

      {out, 0} = helper(dir, ["other"])

      assert out =~ "unit lagrange-prepush-#{other_short}", out
      assert git(~w(rev-parse HEAD), cd: clone(dir, 2)) == other
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == sha

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~ "systemd-run unit=lagrange-prepush-#{other_short} in #{clone(dir, 2)}")
             )

      seat = Path.join(logs(dir), "prepush-#{other_short}.seat")
      assert seat |> File.read!() |> String.trim() == "2"
    end

    test "a running unit listed with its .service suffix holds the seat its file records",
         %{tmp_dir: dir, mirror: mirror, sha: sha, short: short} do
      {_, 0} = helper(dir, ["develop"])
      other = git(~w(commit-tree -m other develop^{tree} -p #{sha}), cd: Path.join(dir, "work"))
      git(~w(push #{mirror} #{other}:refs/heads/other), cd: Path.join(dir, "work"))
      other_short = String.slice(other, 0, 8)

      for {held, taken_clone} <- [{1, 2}, {2, 1}] do
        File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}.service\n")
        File.write!(Path.join(logs(dir), "prepush-#{short}.seat"), "#{held}\n")
        File.rm(Path.join(logs(dir), "prepush-#{other_short}.seat"))

        {out, 0} = helper(dir, ["other"])

        seat = Path.join(logs(dir), "prepush-#{other_short}.seat")
        assert seat |> File.read!() |> String.trim() == "#{taken_clone}", out
      end
    end

    test "a freed first seat is taken again", %{tmp_dir: dir, short: short} do
      {_, 0} = helper(dir, ["develop"])
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")
      File.write!(Path.join(dir, "active"), "")

      {_, 0} = helper(dir, ["develop"])

      refute Enum.any?(log_lines(dir), &(&1 =~ "in #{clone(dir, 2)}"))
    end
  end

  describe "deployment/FR-261/S1" do
    @describetag scenario: "deployment/FR-261/S1"
    setup :ready

    test "cancel stops the unit and records a distinct code that wait returns",
         %{tmp_dir: dir, short: short} do
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")

      {out, 0} = helper(dir, ["--cancel", short])
      assert out =~ "cancelled", out
      assert dir |> Path.join("active") |> File.read!() |> String.trim() == ""

      exit_file = Path.join(logs(dir), "prepush-#{short}.exit")
      assert exit_file |> File.read!() |> String.trim() == "130"

      {out, code} = helper(dir, ["--wait", short])
      assert code == 130, out
      assert out =~ "failed with 130", out
    end

    test "cancel of a unit that is not running is refused", %{tmp_dir: dir} do
      {out, code} = helper(dir, ["--cancel", "feedface"])

      assert code != 0
      assert out =~ "is not running", out
      refute File.exists?(Path.join(logs(dir), "prepush-feedface.exit"))
    end
  end

  describe "deployment/FR-256/S4" do
    @describetag scenario: "deployment/FR-256/S4"
    setup :ready

    test "wait returns the recorded code and the failing lines of a failed run",
         %{tmp_dir: dir, short: short} do
      File.touch!(Path.join(dir, "mix_fails"))
      {_, 0} = helper(dir, ["develop"])

      {out, code} = helper(dir, ["--wait", short])

      assert code == 1, out
      assert out =~ "gate refused: boom error", out
      refute out =~ "all fine here", out
    end

    test "wait exits 0 for a passing run", %{tmp_dir: dir, short: short} do
      {_, 0} = helper(dir, ["develop"])

      {out, 0} = helper(dir, ["--wait", short])

      assert out =~ "passed", out
    end

    test "wait does not hang when the unit ended without an exit file", %{tmp_dir: dir} do
      {out, code} = helper(dir, ["--wait", "feedface"])

      assert code != 0
      assert out =~ "ended without writing", out
    end
  end

  describe "deployment/FR-263" do
    @describetag scenario: "deployment/FR-263"
    setup :ready

    @stores ~w(passes skipped failed durations steady steps)

    # The demo clone has no `.gatehouse.exs`, so its stores take the default name `gatehouse-test-*`.
    defp shared(dir), do: Path.join(dir, "srv/git/demo.passes")
    defp shared(dir, name), do: Path.join(shared(dir), name)
    defp store(dir, seat, name), do: Path.join(clone(dir, seat), ".git/gatehouse-test-#{name}")

    # The second run is another commit: a start of a sha that is already running attaches to it (deployment/FR-393/S3).
    defp two_seats(%{tmp_dir: dir, short: short, mirror: mirror, sha: sha}) do
      {_, 0} = helper(dir, ["develop"])
      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")
      {_, 0} = helper(dir, ["second", push_commit(dir, mirror, sha, "second")])
      :ok
    end

    @tag scenario: "deployment/FR-263/S1"
    test "S1 the converge makes one group-writable setgid directory per repository",
         %{tmp_dir: dir} do
      assert File.dir?(shared(dir))
      stat = File.stat!(shared(dir))
      assert (stat.mode &&& 0o7777) == 0o2775
      assert File.read!(settings(dir)) =~ "PREPUSH_PASSES=#{shared(dir)}"

      loop_store =
        Path.join(
          LagrangeHost.LoopHostCheckoutsCase.clone(dir, "dev1"),
          ".git/gatehouse-test-passes"
        )

      assert File.read_link!(loop_store) == shared(dir, "passes")

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    @tag scenario: "deployment/FR-263/S2"
    test "S2 two seat clones keep their stores in the same directory, and a pass shows in both",
         %{tmp_dir: dir} = ctx do
      two_seats(ctx)

      for name <- @stores, seat <- [1, 2] do
        link = store(dir, seat, name)
        assert {:ok, %File.Stat{type: :symlink}} = File.lstat(link)
        assert File.read_link!(link) == shared(dir, name)
        assert File.dir?(link)
      end

      File.touch!(Path.join(store(dir, 1, "passes"), "key1"))
      assert File.regular?(Path.join(store(dir, 2, "passes"), "key1"))
      assert File.regular?(Path.join(shared(dir, "passes"), "key1"))
    end

    @tag scenario: "deployment/FR-263/S3"
    test "S3 an existing real store is merged into the shared one, then replaced by the link",
         %{tmp_dir: dir, short: short} do
      File.mkdir_p!(store(dir, 1, "passes"))
      File.write!(Path.join(store(dir, 1, "passes"), "old1"), "")
      File.mkdir_p!(shared(dir, "passes"))
      File.write!(Path.join(shared(dir, "passes"), "new1"), "")
      File.mkdir_p!(store(dir, 1, "durations"))
      File.write!(Path.join(store(dir, 1, "durations"), "d1"), "x")

      {_, 0} = helper(dir, ["develop"])

      assert {:ok, %File.Stat{type: :symlink}} = File.lstat(store(dir, 1, "passes"))
      assert File.regular?(Path.join(shared(dir, "passes"), "old1"))
      assert File.regular?(Path.join(shared(dir, "passes"), "new1"))
      assert File.read!(Path.join(shared(dir, "durations"), "d1")) == "x"

      File.write!(Path.join(dir, "active"), "lagrange-prepush-#{short}\n")
      File.write!(Path.join(dir, "active"), "")
      {_, 0} = helper(dir, ["develop"])
      assert File.regular?(Path.join(store(dir, 1, "passes"), "old1"))
    end
  end

  describe "deployment/FR-295" do
    setup :ready

    @tag scenario: "deployment/FR-295/S1"
    test "S1 a SINCE runs the prepush since it, and none runs it whole",
         %{tmp_dir: dir, sha: sha} do
      since = String.duplicate("a", 40)

      {_, 0} = helper(dir, ["develop", sha, since])
      {_, 0} = helper(dir, ["develop", sha])

      assert [with, without] = log_lines(dir) |> Enum.filter(&(&1 =~ "mix gatehouse.run prepush"))
      assert with =~ "mix gatehouse.run prepush --json --since #{since} in", with
      assert without =~ "mix gatehouse.run prepush --json in", without
    end
  end

  @verdict Path.expand("../priv/ansible/roles/loop_host/files/lagrange-verdict", __DIR__)

  # A commit on `parent` that writes `files`, pushed to `branch` of the mirror from a scratch clone.
  defp commit_on(dir, mirror, parent, branch, files) do
    scratch = Path.join(dir, "scratch-#{System.unique_integer([:positive])}")
    git(~w(clone -q #{mirror} #{scratch}))
    git(~w(checkout -q --detach #{parent}), cd: scratch)
    for {rel, body} <- files, do: File.write!(Path.join(scratch, rel), body)
    git(~w(add -A), cd: scratch)
    git(~w(commit -q -m #{branch}), cd: scratch)
    sha = git(~w(rev-parse HEAD), cd: scratch)
    git(~w(push -q #{mirror} +#{sha}:refs/heads/#{branch}), cd: scratch)
    sha
  end

  defp s8(sha), do: String.slice(sha, 0, 8)
  defp run_file(dir, sha, ext), do: Path.join(logs(dir), "prepush-#{s8(sha)}.#{ext}")
  defp run_log(dir, sha), do: dir |> run_file(sha, "log") |> File.read!()
  defp run_exit(dir, sha), do: dir |> run_file(sha, "exit") |> File.read!() |> String.trim()

  describe "deployment/FR-416" do
    setup :ready

    # The mirror's main at A, the develop commit, then moved to B; `land/x` at S, cut from A.
    defp moved(%{tmp_dir: dir, mirror: mirror, sha: a}, main_files, lane_files) do
      git(~w(update-ref refs/heads/main #{a}), cd: mirror)
      b = commit_on(dir, mirror, a, "main", main_files)
      s = commit_on(dir, mirror, a, "land/x", lane_files)
      {b, s}
    end

    @tag scenario: "deployment/FR-416/S1"
    test "S1 the train that waited behind two runs is merged with main at its start and again on its gate's refresh",
         %{tmp_dir: dir, mirror: mirror} = ctx do
      {b, s} = moved(ctx, [{"b.txt", "b\n"}], [{"s.txt", "s\n"}])

      # While the run waits for its seat main moves on to C, which tracks the file the first derive left untracked.
      c = commit_on(dir, mirror, b, "next", [{"rehearsal.txt", "tracked\n"}])
      moves = Path.join(dir, "moves.sh")
      File.write!(moves, "git --git-dir=#{mirror} update-ref refs/heads/main #{c}\n")

      {_, 0} = helper(dir, ["land/x", s], [{"STUB_REHEARSAL", "1"}, {"STUB_MAIN_MOVES", moves}])

      log = run_log(dir, s)
      assert run_exit(dir, s) == "0", log
      head = git(~w(rev-parse HEAD), cd: clone(dir))
      assert git(~w(rev-parse HEAD^1 HEAD^2), cd: clone(dir)) == "#{s}\n#{c}"
      assert log =~ ~r/refresh: #{s8(s)} \+ main #{s8(b)} = [0-9a-f]{8}\n/, log
      assert log =~ "refresh: #{s8(s)} + main #{s8(c)} = #{s8(head)}\n", log
      assert log =~ "base: main at #{c}", log
      refute log =~ "refused before its first step", log

      assert git(~w(log -1 --format=%an/%cn/%s), cd: clone(dir)) ==
               "lagrange-prepush/lagrange-prepush/Merge main #{s8(c)} into land/x at #{s8(s)} for prepush"

      assert git(~w(log -1 --format=%ct HEAD), cd: clone(dir)) ==
               git(~w(log -1 --format=%ct #{c}), cd: clone(dir))
    end

    @tag scenario: "deployment/FR-416/S2"
    test "S2 a main that conflicts ends the run before any step with a stale base row",
         %{tmp_dir: dir} = ctx do
      {b, s} = moved(ctx, [{"mix.lock", "%{b: 1}\n"}], [{"mix.lock", "%{s: 1}\n"}])
      stream = Path.join(dir, "verdicts.jsonl")

      {_, 0} =
        helper(dir, ["land/x", s], [{"PREPUSH_VERDICT", @verdict}, {"LAGRANGE_VERDICTS", stream}])

      log = run_log(dir, s)
      assert run_exit(dir, s) == "1", log
      assert log =~ "refresh: #{s8(s)} + main #{s8(b)} conflicts in mix.lock", log
      in_clone = Enum.filter(log_lines(dir), &(&1 =~ "in #{clone(dir)} at "))

      refute Enum.any?(in_clone, &(&1 =~ ~r/^mix (deps.get|prepush|gatehouse.run) /)),
             Enum.join(in_clone, "\n")

      refute File.exists?(Path.join(clone(dir), ".git/MERGE_HEAD"))
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == s

      rows =
        stream |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&Jason.decode!/1)

      assert [row] = Enum.filter(rows, &(&1["row"] == "verdict"))

      assert %{"status" => "stale base", "base" => ^b, "failed" => ["mix.lock"], "exit" => 1} =
               row
    end

    @tag scenario: "deployment/FR-416/S3"
    test "S3 a branch that contains main is proved unchanged",
         %{tmp_dir: dir, mirror: mirror, sha: a} do
      git(~w(update-ref refs/heads/main #{a}), cd: mirror)
      s = commit_on(dir, mirror, a, "land/x", [{"s.txt", "s\n"}])

      {_, 0} = helper(dir, ["land/x", s])

      log = run_log(dir, s)
      assert run_exit(dir, s) == "0", log
      refute log =~ "refresh:", log
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == s
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix gatehouse.run prepush .* at #{s} /))
      assert Enum.any?(log_lines(dir), &(&1 =~ "refresh-env LAGRANGE_PREPUSH_CONF="))
    end

    @tag scenario: "deployment/FR-416/S4"
    test "S4 a run of main is never merged and sets no refresh command",
         %{tmp_dir: dir, mirror: mirror, sha: a} do
      git(~w(update-ref refs/heads/main #{a}), cd: mirror)
      b = commit_on(dir, mirror, a, "main", [{"b.txt", "b\n"}])

      {_, 0} = helper(dir, ["main", a])

      log = run_log(dir, a)
      assert run_exit(dir, a) == "0", log
      refute log =~ "refresh:", log
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == a
      assert log =~ "base: main at #{b}", log
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix gatehouse.run prepush .* at #{a} /))
      refute Enum.any?(log_lines(dir), &(&1 =~ "refresh-env"))
    end

    @tag scenario: "deployment/FR-416/S4"
    test "a run of main whose base moved while it compiled fetches it and proves the same commit",
         %{tmp_dir: dir, mirror: mirror, sha: a} do
      git(~w(update-ref refs/heads/main #{a}), cd: mirror)
      b = commit_on(dir, mirror, a, "next", [{"b.txt", "b\n"}])
      moves = Path.join(dir, "moves.sh")

      # The first gate finds main moved and refuses as the real one does; the second starts.
      File.write!(moves, """
      [ -e #{dir}/moved ] && exit 0
      touch #{dir}/moved
      git --git-dir=#{mirror} update-ref refs/heads/main #{b}
      echo "** (Mix) prepush refused before its first step: the base is not the mirror's"
      exit 1
      """)

      {_, 0} = helper(dir, ["main", a], [{"STUB_MAIN_MOVES", moves}])

      log = run_log(dir, a)
      assert run_exit(dir, a) == "0", log
      assert log =~ "base: main at #{b}", log
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == a
      refute Enum.any?(log_lines(dir), &(&1 =~ "refresh-env"))
    end
  end

  defp verdicts(stream), do: [{"PREPUSH_VERDICT", @verdict}, {"LAGRANGE_VERDICTS", stream}]

  # The run's `started` row and its one verdict row, which name one run.
  defp rows_of(stream) do
    rows = stream |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&Jason.decode!/1)
    assert [started] = Enum.filter(rows, &(&1["row"] == "started"))
    assert [verdict] = Enum.filter(rows, &(&1["row"] == "verdict"))
    assert started["run"] == verdict["run"]
    verdict
  end

  describe "deployment/FR-417" do
    setup :ready

    @tag scenario: "deployment/FR-417/S1"
    test "S1 a green refresh names the merge it proved and publishes it to the branch",
         %{tmp_dir: dir, mirror: mirror} = ctx do
      {_b, s} = moved(ctx, [{"b.txt", "b\n"}], [{"s.txt", "s\n"}])
      stream = Path.join(dir, "verdicts.jsonl")

      {_, 0} = helper(dir, ["land/x", s], verdicts(stream))

      r = git(~w(rev-parse HEAD), cd: clone(dir))
      refute r == s
      assert run_exit(dir, s) == "0", run_log(dir, s)
      assert %{"commit" => ^r, "refreshed_from" => ^s, "status" => "green"} = rows_of(stream)
      assert git(~w(rev-parse refs/heads/land/x), cd: mirror) == r
      {out, 0} = helper(dir, ["--wait", s8(s)])
      assert out =~ "refreshed #{s8(s)} to #{s8(r)}\n", out
    end

    @tag scenario: "deployment/FR-417/S2"
    test "S2 a branch a person moved while the run ran keeps that commit, and the merge is not published",
         %{tmp_dir: dir, mirror: mirror} = ctx do
      {_b, s} = moved(ctx, [{"b.txt", "b\n"}], [{"s.txt", "s\n"}])
      t = commit_on(dir, mirror, s, "person", [{"t.txt", "t\n"}])
      moves = Path.join(dir, "moves.sh")
      File.write!(moves, "git --git-dir=#{mirror} update-ref refs/heads/land/x #{t}\n")
      stream = Path.join(dir, "verdicts.jsonl")

      {_, 0} = helper(dir, ["land/x", s], [{"STUB_MAIN_MOVES", moves} | verdicts(stream)])

      r = git(~w(rev-parse HEAD), cd: clone(dir))
      log = run_log(dir, s)
      assert run_exit(dir, s) == "0", log
      assert git(~w(rev-parse refs/heads/land/x), cd: mirror) == t
      assert %{"commit" => ^r, "refreshed_from" => ^s, "status" => "green"} = rows_of(stream)
      assert log =~ "refresh: land/x moved past #{s8(s)}, #{s8(r)} not published", log
    end

    @tag scenario: "deployment/FR-417/S3"
    test "S3 a red refresh publishes nothing and still names the merge it ran on",
         %{tmp_dir: dir, mirror: mirror} = ctx do
      {_b, s} = moved(ctx, [{"b.txt", "b\n"}], [{"s.txt", "s\n"}])
      File.write!(Path.join(dir, "mix_fails"), "")
      stream = Path.join(dir, "verdicts.jsonl")

      {_, 0} = helper(dir, ["land/x", s], verdicts(stream))

      r = git(~w(rev-parse HEAD), cd: clone(dir))
      refute r == s
      assert run_exit(dir, s) == "1", run_log(dir, s)
      assert git(~w(rev-parse refs/heads/land/x), cd: mirror) == s
      assert %{"commit" => ^r, "refreshed_from" => ^s, "status" => "red"} = rows_of(stream)
    end
  end
end
