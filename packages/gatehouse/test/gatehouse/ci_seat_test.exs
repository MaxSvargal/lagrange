defmodule Gatehouse.CiSeatTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1650 and testing/FR-1651, a gate run asks no ci seat it cannot reach; testing/FR-2075, the ci seats are the fleet's check hosts and a seat that cannot fetch deps is unfit

  import ExUnit.CaptureIO

  alias Gatehouse.HeavyRun.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup do
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_LOCAL_ONLY" => nil})
    :ok
  end

  defp root(dir, host) do
    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      inspect(ci: [seats: [check: [host: host, repo: "lagrange"]]])
    )

    dir
  end

  @tag scenario: "testing/FR-1650/S1"
  test "a ci seat on this machine is the local seat", %{tmp_dir: dir} do
    assert Remote.ci_seats(root(dir, "loop@127.0.0.1")) == []
  end

  @tag scenario: "testing/FR-1651/S1"
  test "an alias that resolves nowhere is dropped with one line", %{tmp_dir: dir} do
    root = root(dir, "check.invalid")
    out = capture_io(fn -> assert Remote.ci_seats(root) == [] end)

    assert out =~ "ci seat check: host check.invalid does not resolve", out
  end

  test "a seat that resolves stays", %{tmp_dir: dir} do
    assert [%{name: "check", host: "loop@192.0.2.10"}] =
             Remote.ci_seats(root(dir, "loop@192.0.2.10"))
  end

  # The fleet's seats file (`mix host.fleet seats`) lists the check hosts per repository.
  defp fleet!(dir, seats) do
    file = Path.join(dir, "fleet-seats.exs")
    File.write!(file, inspect([{Path.basename(dir), seats}], limit: :infinity))

    Gatehouse.Config.put_scoped(:env, %{
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_HEAVY_SEATS" => file
    })
  end

  @tag scenario: "testing/FR-2075/S1"
  test "the fleet's check host is a seat and a hand-listed host outside it is refused", %{
    tmp_dir: dir
  } do
    fleet!(dir, ci: [host: "gate@192.0.2.10", remote: "gate@192.0.2.10:/srv/git/x.git"])

    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      inspect(ci: [seats: [dev1: [host: "dev1@192.0.2.99", repo: "x"]]])
    )

    out =
      capture_io(fn ->
        assert [%{name: "ci", host: "gate@192.0.2.10"}] = Remote.ci_seats(dir)
      end)

    assert out =~ "ci seat dev1: host 192.0.2.99 is not a check host of the fleet", out
  end

  @tag scenario: "testing/FR-2075/S1"
  test "the fleet's order holds and an entry of a fleet seat's name only overrides its options",
       %{
         tmp_dir: dir
       } do
    fleet!(dir, b: [host: "gate@192.0.2.11"], a: [host: "gate@192.0.2.10"])

    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      inspect(ci: [seats: [a: [host: "evil@192.0.2.99", repo: "other"]]])
    )

    assert [%{name: "b"}, %{name: "a", host: "gate@192.0.2.10", repo: "other"}] =
             Remote.ci_seats(dir)
  end
end

defmodule Gatehouse.CiSeatUnfitTest do
  # protects: testing/FR-2075/S2, a seat whose dependency fetch fails is reported unfit with the
  # fetch error, asked once, and the run goes to the next seat
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Config
  alias Gatehouse.HeavyRun.Remote

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A seat's `ssh`: logs its host per call, then prints and exits as the files `HOST` and `HOST.exit` say.
  @ssh ~S"""
  #!/bin/sh
  host=
  prev=
  for a in "$@"; do
    [ "$a" = lagrange-lane-gate ] && host=$prev
    prev=$a
  done
  cat > /dev/null
  printf '%s\n' "$host" >> "$STUB_DIR/calls"
  cat "$STUB_DIR/$host" 2>/dev/null
  exit "$(cat "$STUB_DIR/$host.exit" 2>/dev/null || echo 0)"
  """

  defp git(args, cd) do
    {out, 0} =
      System.cmd("git", args,
        cd: cd,
        stderr_to_stdout: true,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ]
      )

    String.trim(out)
  end

  setup %{tmp_dir: dir} do
    mirror = Path.join(dir, "mirror.git")
    lane = Path.join(dir, "lane")
    stub = Path.join(dir, "stub")
    bin = Path.join(dir, "bin")
    git(~w(init -q --bare --initial-branch=main #{mirror}), dir)
    git(~w(init -q --initial-branch=main #{lane}), dir)

    File.write!(
      Path.join(lane, ".gatehouse.exs"),
      "[handback: [host: \"loop@host\", path: \"/h/demo\", remote: \"server\"]]\n"
    )

    File.write!(Path.join(lane, ".gitignore"), "_build/\n")
    git(~w(add .gatehouse.exs .gitignore), lane)
    git(~w(commit -q -m base), lane)
    git(["remote", "add", "server", mirror], lane)
    git(~w(push -q server main), lane)
    File.write!(Path.join(lane, "edit.txt"), "the lane edit\n")
    git(~w(add edit.txt), lane)
    git(~w(commit -q -m edit), lane)
    File.mkdir_p!(stub)
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "ssh"), @ssh)
    File.chmod!(Path.join(bin, "ssh"), 0o755)
    Config.put_scoped(:root, lane)

    Config.put_scoped(:env, %{
      "PATH" => bin <> ":" <> System.get_env("PATH"),
      "GATEHOUSE_LOCAL_ONLY" => nil,
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "no-seats.exs"),
      "STUB_DIR" => stub
    })

    %{lane: lane, stub: stub, tree: git(~w(rev-parse HEAD^{tree}), lane)}
  end

  defp seat(host), do: %{name: host, host: host, repo: "demo", remote: "server"}

  defp answer(stub, host, text, status) do
    File.write!(Path.join(stub, host), text)
    File.write!(Path.join(stub, host <> ".exit"), "#{status}\n")
  end

  @tag scenario: "testing/FR-2075/S2"
  test "a seat that cannot fetch deps is unfit with the fetch error and the run goes on", %{
    lane: lane,
    stub: stub,
    tree: tree
  } do
    answer(
      stub,
      "a@h",
      "lane-gate: seat 1 of demo runs tree T in lagrange-runs.slice as u\nlane-gate: seat 1 of demo is not ready: Failed to fetch ash: econnrefused\n",
      75
    )

    answer(
      stub,
      "b@h",
      "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as u\nlane-gate: run R1 of demo, gate precommit, tree #{tree}, exit 0\n",
      0
    )

    me = self()

    out =
      capture_io(fn ->
        send(
          me,
          {:result,
           Remote.submit([seat("a@h"), seat("b@h")], lane, "precommit", retry_s: 0, busy_s: 60)}
        )
      end)

    assert_received {:result, {:ran, _status, %{name: "b@h"}}}
    assert out =~ "ci: a@h is unfit (", out
    assert out =~ "Failed to fetch ash: econnrefused", out

    assert File.read!(Path.join(stub, "calls")) |> String.split("\n", trim: true) == [
             "a@h",
             "b@h"
           ]
  end

  @tag scenario: "testing/FR-2075/S2"
  test "when no seat starts the run an unfit seat's reason stays named", %{lane: lane, stub: stub} do
    answer(
      stub,
      "a@h",
      "lane-gate: seat 1 of demo runs tree T in lagrange-runs.slice as u\nlane-gate: seat 1 of demo is not ready: no hex\n",
      75
    )

    me = self()

    capture_io(fn ->
      send(me, {:result, Remote.submit([seat("a@h")], lane, "precommit", retry_s: 0, busy_s: 60)})
    end)

    assert_received {:result, {:unavailable, [reason]}}
    assert reason =~ "a@h: unfit, " and reason =~ "no hex"
  end

  @tag scenario: "gates/FR-077/S2"
  test "another run's exit 0 line is neither a pass nor an overflow refusal", %{
    lane: lane,
    stub: stub,
    tree: tree
  } do
    answer(stub, "a@h", "heavy run 170b: exit 0\n", 0)

    answer(
      stub,
      "b@h",
      "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as u\nlane-gate: run R1 of demo, gate precommit, tree #{tree}, exit 0\n",
      0
    )

    me = self()

    out =
      capture_io(fn ->
        send(
          me,
          {:result,
           Remote.submit([seat("a@h"), seat("b@h")], lane, "precommit", retry_s: 0, busy_s: 60)}
        )
      end)

    assert_received {:result, {:ran, 1, %{name: "a@h"}}}
    assert out =~ "answered exit 0 without a run of its own", out
    assert out =~ "heavy run 170b: exit 0", out

    assert File.read!(Path.join(stub, "calls")) |> String.split("\n", trim: true) == ["a@h"]
  end

  @tag scenario: "gates/FR-077/S2"
  test "an attached run that ends with another run's exit line and no step table is red", %{
    lane: lane,
    stub: stub,
    tree: tree
  } do
    answer(
      stub,
      "a@h",
      "lane-gate: seat 1 of demo runs tree #{tree} in lagrange-runs.slice as u, attached\nheavy run 170b: exit 0\n",
      0
    )

    me = self()

    out =
      capture_io(fn ->
        send(me, {:result, Remote.submit([seat("a@h")], lane, "prepush", retry_s: 0, busy_s: 60)})
      end)

    assert_received {:result, {:ran, 1, %{name: "a@h"}}}
    assert out =~ "stopped before the gate's step table", out
  end
end
