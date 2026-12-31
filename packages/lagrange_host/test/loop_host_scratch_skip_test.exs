# protects: deployment/FR-583 the daily scratch sweep runs gc only in a checkout that holds a mix.exs, names each checkout it skipped, exits 0 for what gc keeps and parks, and still exits 1 for a gc that fails in a Mix project; deployment/FR-12313 a gc that found no seat and no build is a notice until it was missed for over a day
defmodule LagrangeHost.LoopHostScratchSkipTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join([
            LagrangeHost.package_roles(),
            "loop_host/files/lagrange-scratch"
          ])

  # `mix` logs where it ran, prints the parked lines of a gc that keeps runs, and fails where the marker file
  # `mix-fails` stands; `docker` is a stub so that no test touches an engine of the machine it runs on.
  @bins %{
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd)" >> "$STUB_LOG"
[ -e "$(pwd)/mix-parked" ] && echo "parked: run 58bdefeb of loop 524cfbe1 waits on: blocked: task 2.1 (kept)"
[ -e "$(pwd)/mix-fails" ] && exit 1
[ -e "$(pwd)/mix-busy" ] && { echo "waits ${LAGRANGE_MIX_MAX_WAIT_S:-unbounded}" >> "$STUB_LOG"; exit 75; }
[ -e "$(pwd)/mix-no-seats" ] && {
  echo "lagrange-lane-gate: no /etc/lane-gate-x.env; x has no lane-gate seats on this host, converge the loop host" >&2
  exit 2
}
exit 0
|,
    "docker" => ~S|#!/bin/sh
echo "docker $*" >> "$STUB_LOG"
|
  }

  defp checkout(dir, name, files) do
    path = Path.join([dir, "home/loops", name])
    File.mkdir_p!(Path.join(path, ".git"))
    for f <- files, do: File.write!(Path.join(path, f), "")
    path
  end

  defp sweep(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "tmp"))
    File.touch!(Path.join(dir, "log"))

    System.cmd(@script, [],
      stderr_to_stdout: true,
      env: [
        {"HOME", Path.join(dir, "home")},
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"XDG_STATE_HOME", Path.join(dir, "state")},
        {"LAGRANGE_MIX_MAX_WAIT_S", nil},
        {"LAGRANGE_SCRATCH_TMP", Path.join(dir, "tmp")}
      ]
    )
  end

  defp log(dir), do: File.read!(Path.join(dir, "log"))

  describe "deployment/FR-583/S1" do
    @tag scenario: "deployment/FR-583/S1"
    test "a checkout without a Mix project is skipped, named, and does not fail the sweep", %{
      tmp_dir: dir
    } do
      demo = checkout(dir, "demo", ["mix.lock"])
      lagrange = checkout(dir, "lagrange", ["mix.exs"])

      {out, status} = sweep(dir)

      assert status == 0, out
      refute log(dir) =~ "in #{demo}"
      assert log(dir) =~ "mix lagrange.loop gc in #{lagrange}"
      assert out =~ ~r/<5>lagrange-scratch: skipped #{Regex.escape(demo)} \(no mix.exs\)/
    end
  end

  test "a checkout whose repository has no lane-gate seats is skipped, named, and does not fail the sweep",
       %{tmp_dir: dir} do
    seatless = checkout(dir, "ash_sdui", ["mix.exs", "mix-no-seats"])
    lagrange = checkout(dir, "lagrange", ["mix.exs"])

    {out, status} = sweep(dir)

    assert status == 0, out
    assert out =~ "<5>lagrange-scratch: skipped #{seatless} (no lane-gate seats)"
    refute out =~ "gc failed"
    assert log(dir) =~ "mix lagrange.loop gc in #{lagrange}"
  end

  @tag scenario: ["deployment/FR-12313/S1", "deployment/FR-12313/S2"]
  test "a gc that found no seat and no build is a notice, and fails the sweep once it is missed for over a day",
       %{tmp_dir: dir} do
    busy = checkout(dir, "demo", ["mix.exs", "mix-busy"])
    lagrange = checkout(dir, "lagrange", ["mix.exs"])
    stamp = Path.join(dir, "state/lagrange/scratch-missed/demo")
    age = fn hours -> File.touch!(stamp, System.os_time(:second) - hours * 3600) end

    {out, status} = sweep(dir)
    assert status == 0, out
    assert out =~ "<5>lagrange-scratch: skipped #{busy} (no seat and no build for its gc)"
    refute out =~ "gc failed"
    assert log(dir) =~ "waits 0\n"
    assert log(dir) =~ "mix lagrange.loop gc in #{lagrange}"

    age.(23)
    assert {_, 0} = sweep(dir)

    age.(25)
    {out, status} = sweep(dir)
    assert status == 1, out
    assert out =~ "<4>lagrange-scratch: no gc ran in #{busy} for over 24 h (no seat and no build)"

    File.rm!(Path.join(busy, "mix-busy"))
    assert {_, 0} = sweep(dir)
    File.write!(Path.join(busy, "mix-busy"), "")
    assert {_, 0} = sweep(dir)
  end

  describe "deployment/FR-583/S2" do
    @tag scenario: "deployment/FR-583/S2"
    test "the parked runs gc lists are reported and the sweep succeeds", %{tmp_dir: dir} do
      path = checkout(dir, "lagrange", ["mix.exs", "mix-parked"])

      {out, status} = sweep(dir)

      assert status == 0, out
      assert out =~ "parked: run 58bdefeb"
      assert log(dir) =~ "mix lagrange.loop gc in #{path}"
    end
  end

  describe "deployment/FR-583/S3" do
    @tag scenario: "deployment/FR-583/S3"
    test "a gc that fails in a Mix project still fails the sweep and names the checkout", %{
      tmp_dir: dir
    } do
      path = checkout(dir, "lagrange", ["mix.exs", "mix-fails"])
      checkout(dir, "demo", ["mix.lock"])
      later = checkout(dir, "zeta", ["mix.exs"])

      {out, status} = sweep(dir)

      assert status == 1, out
      assert out =~ "<4>lagrange-scratch: gc failed in #{path}"
      refute out =~ "gc failed in #{later}"
      assert log(dir) =~ "mix lagrange.loop gc in #{later}"
    end
  end
end
