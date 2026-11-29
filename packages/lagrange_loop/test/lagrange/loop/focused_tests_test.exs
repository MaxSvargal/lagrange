defmodule Lagrange.Loop.FocusedTestsTest do
  # protects: a coder's `mix lagrange.focus` goes to the check host's files entry when the precommit route picks a
  # remote seat, and runs here when the route says local or the seat refuses or loses the run (coding-loop/FR-1660)
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.FocusedTests

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @seat %{name: "check", host: "gate@check", repo: "lagrange", remote: "server"}
  @started "lane-gate: seat 1 of lagrange runs tree abc123 in lagrange-runs.slice as lagrange-lane-gate-lagrange-1"
  @paths ["packages/a/test/a_test.exs:3", "test/b_test.exs"]

  setup do
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_CHECKS" => "anywhere"})
    :ok
  end

  defp run(dir, opts) do
    parent = self()

    opts =
      Keyword.put_new(opts, :local, fn dir, groups ->
        send(parent, {:local, dir, groups})
        0
      end)

    out = capture_io(fn -> send(parent, {:status, FocusedTests.run(dir, @paths, opts)}) end)
    assert_received {:status, status}
    {out, status}
  end

  defp remote(line \\ "route mix precommit: local 300 s, check 120 s -> check"),
    do: fn _dir, "mix precommit" -> {{:remote, @seat}, line} end

  @tag scenario: "coding-loop/FR-1660/S1"
  test "a remote route sends the files gate to the seat and ends with its status", %{tmp_dir: dir} do
    parent = self()

    send_fun = fn seat, ^dir, gate ->
      send(parent, {:sent, seat, gate})
      {@started <> "\n  1) test a (A)\nfiles: 1 tests, 1 failures in 1 directories, exit 2", 2}
    end

    {out, status} = run(dir, choose: remote(), send: send_fun)

    assert status == 2
    assert_received {:sent, @seat, "files:packages/a/test/a_test.exs:3,test/b_test.exs"}
    refute_received {:local, _, _}
    assert out =~ "route mix precommit: local 300 s, check 120 s -> check\n", out
    assert out =~ "files: 1 tests, 1 failures in 1 directories, exit 2", out
  end

  @tag scenario: "coding-loop/FR-1660/S2"
  test "a local route, no seat or a route that raises runs here", %{tmp_dir: dir} do
    never = fn _seat, _dir, _gate -> flunk("no seat is called") end

    for {choose, line} <- [
          {fn _dir, _kind -> {:local, "route mix precommit: local 60 s, check 90 s -> local"} end,
           "route mix precommit: local 60 s, check 90 s -> local"},
          {fn _dir, _kind -> {:local, nil} end, nil},
          {fn _dir, _kind -> raise "no report" end, "route mix precommit: no report -> local"}
        ] do
      {out, 0} = run(dir, choose: choose, send: never)

      assert_received {:local, ^dir,
                       [{"packages/a", ["test/a_test.exs:3"], _}, {".", ["test/b_test.exs"], _}]}

      if line, do: assert(out == line <> "\n"), else: assert(out == "")
    end
  end

  @tag scenario: "coding-loop/FR-1660/S3"
  test "a seat that refuses, cannot be sent to or loses the run leaves it to run here", %{
    tmp_dir: dir
  } do
    for {reply, said} <- [
          {{"lagrange-lane-gate: 3 idle cores of 64, below the floor of 4 (load 61); the host is busy\n",
            75},
           "route: check refused the run (exit 75: lagrange-lane-gate: 3 idle cores of 64, below the floor of 4 (load 61); the host is busy); running here"},
          {{:error, "is not asked: the bundle failed (no space)"},
           "route: check is not asked: the bundle failed (no space); running here"},
          {{@started <> "\nConnection to check closed.", 255},
           "route: check lost the connection after the run started (exit 255); running here"}
        ] do
      {out, status} =
        run(dir,
          choose: remote(),
          send: fn _seat, _dir, _gate -> reply end,
          local: fn _dir, _groups -> 3 end
        )

      assert status == 3
      assert out =~ said <> "\n", out
    end
  end

  @tag scenario: "coding-loop/FR-1660/S4"
  test "a local run is one mix test per directory, with the checkout's deps where it has none", %{
    tmp_dir: dir
  } do
    File.mkdir_p!(Path.join(dir, "deps"))
    File.mkdir_p!(Path.join(dir, "packages/own/deps"))

    assert FocusedTests.groups(dir, [
             "packages/a/test/x/a_test.exs",
             "test/b_test.exs:7",
             "packages/own/test/c_test.exs",
             "packages/a/test/d_test.exs"
           ]) == [
             {"packages/a", ["test/x/a_test.exs", "test/d_test.exs"],
              [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(dir, "deps")}]},
             {".", ["test/b_test.exs:7"], [{"MIX_ENV", "test"}]},
             {"packages/own", ["test/c_test.exs"], [{"MIX_ENV", "test"}]}
           ]
  end

  @tag scenario: "coding-loop/FR-1660/S5"
  test "a path the entry would refuse ends with 2 before any route", %{tmp_dir: dir} do
    never = fn _dir, _kind -> flunk("no route is asked") end

    for {paths, said} <- [
          {[], "name at least one test file"},
          {["lib/a.ex"], "lib/a.ex is not a test file (*_test.exs)"},
          {["src/a_test.exs"], "src/a_test.exs is not under a test/ directory"},
          {["../x/test/a_test.exs"], "is not a test file path inside the checkout"},
          {["test/a_test.exs:x"], "is not a test file path inside the checkout"},
          {["test/*_test.exs"], "is not a test file path inside the checkout"}
        ] do
      err =
        capture_io(:stderr, fn ->
          assert FocusedTests.run(dir, paths, choose: never) == 2
        end)

      assert err =~ said, err
      assert err =~ "usage: mix lagrange.focus PATH[:LINE]", err
    end

    assert FocusedTests.gate(dir, [Path.join(dir, "test/a_test.exs:4")]) ==
             {:ok, ["test/a_test.exs:4"]}
  end

  @no_wait [sleep: &__MODULE__.no_sleep/1, every_ms: 1000, bound_ms: 600_000]

  def no_sleep(_ms), do: :ok

  defp answers(replies) do
    left = :counters.new(1, [])

    fn _seat, _dir, _gate ->
      :counters.add(left, 1, 1)
      Enum.at(replies, :counters.get(left, 1) - 1)
    end
  end

  @tag scenario: "coding-loop/FR-1891/S2"
  test "on an agents-only host a refusing seat is waited on and nothing runs here", %{
    tmp_dir: dir
  } do
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_CHECKS" => "gate_host"})
    busy = {"lagrange-lane-gate: 3 idle cores of 64, below the floor of 4 (load 61)\n", 75}
    green = {@started <> "\nfiles: 2 tests, 0 failures in 2 directories, exit 0", 0}

    {out, status} =
      run(dir,
        choose: remote(),
        send: answers([busy, busy, green]),
        local: fn _dir, _groups -> flunk("nothing runs here") end,
        seat_wait: @no_wait
      )

    assert status == 0
    assert out =~ "below the floor of 4 (load 61)); checks: :gate_host, asking again", out
    refute out =~ "running here"
  end

  @tag scenario: "coding-loop/FR-1891/S3"
  test "on an agents-only host a lost seat fails loud after two retries", %{tmp_dir: dir} do
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_CHECKS" => "gate_host"})
    lost = {@started <> "\nConnection to check closed.", 255}

    {out, status} =
      run(dir,
        choose: remote(),
        send: answers([lost, lost, lost]),
        local: fn _dir, _groups -> flunk("nothing runs here") end,
        seat_wait: @no_wait
      )

    assert status == 75
    assert out =~ "retry 2 of 2", out
    refute out =~ "running here"
  end
end
