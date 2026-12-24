defmodule Lagrange.Loop.FocusedTestsTest do
  # protects: a coder's `mix lagrange.focus` goes to the check host's files entry when the precommit route picks a
  # remote seat, and runs here when the route says local or the seat refuses or loses the run (coding-loop/FR-1660)
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.FocusedTests

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @seat %{name: "check", host: "gate@check", repo: "lagrange", remote: "server"}
  @started "lane-gate: seat 1 of lagrange runs tree abc123 in lagrange-runs.slice as lagrange-lane-gate-lagrange-1"
  @paths ["packages/a/test/a_test.exs:3", "test/b_test.exs"]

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

  # guards: deployment/FR-1623 a contract test the consumer's own mix.exs names is refused by its focused run.
  test "a file the project's test_paths hold runs in the checkout itself", %{tmp_dir: dir} do
    file = "openspec/changes/a/contract/a_test.exs:3"

    assert FocusedTests.gate(dir, [file], ["test", "openspec/changes/a/contract"]) ==
             {:ok, [file]}

    assert {:error, _} = FocusedTests.gate(dir, [file], ["test", "openspec/changes/b/contract"])
    assert FocusedTests.groups(dir, [file]) == [{".", [file], [{"MIX_ENV", "test"}]}]
  end

  # 171 of 1,349 focus calls in the week to 2026-12-19 failed on the database,
  # 51 of them "the docker daemon is not responding".
  @tag scenario: "coding-loop/FR-10458/S1"
  test "with no docker here the local run goes to lagrange-lane-run and says so", %{
    tmp_dir: dir
  } do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    args = Path.join(dir, "args")

    for {name, body} <- [
          {"docker", "exit 1"},
          {"lagrange-lane-run", ~s(echo "$PWD $*" > "#{args}"\necho "files: exit 3"\nexit 3)}
        ] do
      File.write!(Path.join(bin, name), "#!/bin/sh\n#{body}\n")
      File.chmod!(Path.join(bin, name), 0o755)
    end

    work = Path.join(dir, "lgx-1219")
    File.mkdir_p!(work)
    System.cmd("git", ["init", "-q", work])
    System.cmd("git", ["-C", work, "remote", "add", "origin", "/srv/git/lagrange.git"])
    with_env(%{"PATH" => bin <> ":" <> System.get_env("PATH", "")})

    out =
      capture_io(fn ->
        send(
          self(),
          {:status, FocusedTests.run(work, @paths, choose: fn _, _ -> {:local, nil} end)}
        )
      end)

    assert_received {:status, 3}

    assert File.read!(args) ==
             "#{work} lagrange files:packages/a/test/a_test.exs:3,test/b_test.exs --wait 1800\n"

    assert out =~ "no docker here; lagrange-lane-run lagrange files:", out
    assert out =~ "files: exit 3", out
  end
end
