# protects: deployment/FR-1589/S1 to S3, lagrange-filler starts the first due idle job of a check host as one unit of
# lagrange-filler.slice with Nice=19, warm build before whole proof before repeat runs, and starts nothing while a unit
# runs, the CPU pressure or free memory is past its bound, or a lane-gate claim waited within the calm
defmodule LagrangeHost.LoopHostFillerTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @filler Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-filler")

  # `systemd-run` records its arguments and marks its unit active until `systemctl --user stop`; `systemctl` answers
  # `is-active` from those marks and `show -p FreezerState` from STUB/freezer.
  @bins %{
    "systemd-run" => ~S"""
    #!/bin/sh
    echo "systemd-run $*" >> "$STUB/log"
    for a in "$@"; do
      case "$a" in --unit=*) touch "$STUB/units/${a#--unit=}" ;; esac
    done
    exit 0
    """,
    "systemctl" => ~S"""
    #!/bin/sh
    echo "systemctl $*" >> "$STUB/log"
    [ "$1" = --user ] && shift
    case "$1" in
      is-active) [ "$2" = --quiet ] && shift; [ -e "$STUB/units/$2" ] ;;
      stop) rm -f "$STUB/units/$2" ;;
      show) cat "$STUB/freezer" 2>/dev/null || echo running ;;
      thaw) echo running > "$STUB/freezer" ;;
      freeze) echo frozen > "$STUB/freezer" ;;
    esac
    """
  }

  @calm_pressure "some avg10=2.10 avg60=3.00 avg300=2.50 total=1000\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=0\n"
  @busy_pressure "some avg10=26.00 avg60=25.00 avg300=20.00 total=1000\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=0\n"

  defp meminfo(gb), do: "MemTotal:       67108864 kB\nMemAvailable:   #{gb * 1024 * 1024} kB\n"

  defp git(args, opts \\ []) do
    {out, 0} =
      System.cmd("git", args,
        stderr_to_stdout: true,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ],
        cd: opts[:cd] || "."
      )

    String.trim(out)
  end

  # A mirror whose main holds an older commit, the warm fill's, and a tip that changed two test files.
  defp seed(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.dirname(mirror))
    git(~w(init --bare --initial-branch=main #{mirror}))
    git(~w(init --initial-branch=main #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add mix.lock), cd: work)
    git(~w(commit -q -m first), cd: work)
    old = git(~w(rev-parse HEAD), cd: work)
    File.mkdir_p!(Path.join(work, "test"))
    File.write!(Path.join(work, "test/a_test.exs"), "a\n")
    File.write!(Path.join(work, "test/b_test.exs"), "b\n")
    git(~w(add test), cd: work)
    git(~w(commit -q -m tests), cd: work)
    git(~w(push -q #{mirror} main), cd: work)
    %{old: old, tip: git(~w(rev-parse HEAD), cd: work), mirror: mirror}
  end

  defp warm(dir, sha) do
    File.mkdir_p!(Path.join(dir, "lane-gate/demo.warm"))
    File.write!(Path.join(dir, "lane-gate/demo.warm/COMPLETE"), "#{sha} lockhash\n")
  end

  defp whole(mirror, sha),
    do: File.write!(Path.join(mirror, "lagrange-green-full"), "#{sha}\tpassed\n")

  defp logs(dir), do: Path.join(dir, "logs")

  defp filler(dir) do
    System.cmd(@filler, [],
      stderr_to_stdout: true,
      env: [
        {"HOME", Path.join(dir, "home")},
        {"STUB", dir},
        {"XDG_RUNTIME_DIR", dir},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"LAGRANGE_FILLER_CONF", Path.join(dir, "filler.env")},
        {"LAGRANGE_FILLER_PRESSURE", Path.join(dir, "pressure")},
        {"LAGRANGE_FILLER_MEMINFO", Path.join(dir, "meminfo")},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp started(dir) do
    dir
    |> Path.join("log")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.filter(&String.starts_with?(&1, "systemd-run "))
  end

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "units"))
    File.mkdir_p!(Path.join(dir, "home"))
    File.mkdir_p!(logs(dir))
    File.write!(Path.join(dir, "log"), "")
    File.write!(Path.join(dir, "pressure"), @calm_pressure)
    File.write!(Path.join(dir, "meminfo"), meminfo(40))

    File.write!(Path.join(dir, "filler.env"), """
    FILLER_LOGS=#{logs(dir)}
    FILLER_CALM_S=300
    FILLER_REPEAT=5
    FILLER_MIRROR_ROOT=#{Path.join(dir, "srv/git")}
    FILLER_LANE_GATE=lagrange-lane-gate
    FILLER_GREEN=lagrange-green
    FILLER_PREPUSH=lagrange-prepush
    FILLER_AS=lagrange-as
    FILLER_WARM=demo:main:#{Path.join(dir, "lane-gate/demo")}
    FILLER_PROVE=demo
    """)

    Map.put(seed(dir), :tmp_dir, dir)
  end

  describe "deployment/FR-1589/S1" do
    @describetag scenario: "deployment/FR-1589/S1"

    test "a moved main gets its warm build first, and a run while that unit lives starts nothing",
         %{
           tmp_dir: dir,
           old: old,
           tip: tip
         } do
      warm(dir, old)

      {out, 0} = filler(dir)
      assert out =~ "lagrange-filler: started lagrange-filler-warm-demo-", out
      assert out =~ ": warm demo #{tip}", out

      assert [run] = started(dir)
      assert run =~ "--slice=lagrange-filler.slice", run
      assert run =~ "--property=Nice=19", run
      assert run =~ ~r/ lagrange-lane-gate demo warm$/, run

      {again, 0} = filler(dir)

      assert again =~
               ~r/lagrange-filler: lagrange-filler-warm-demo-\d+ runs warm demo #{tip}; nothing started/,
             again

      assert length(started(dir)) == 1
    end
  end

  describe "deployment/FR-1589/S2" do
    @describetag scenario: "deployment/FR-1589/S2"

    test "high pressure, short memory or a claim that waited within the calm start nothing and name the bound",
         %{
           tmp_dir: dir,
           old: old
         } do
      warm(dir, old)

      File.write!(Path.join(dir, "pressure"), @busy_pressure)
      {out, 0} = filler(dir)

      assert out =~
               "lagrange-filler: cpu pressure 25.00 at or over the bound 20 (some avg60); nothing started",
             out

      File.write!(Path.join(dir, "pressure"), @calm_pressure)
      File.write!(Path.join(dir, "meminfo"), meminfo(6))
      {out, 0} = filler(dir)

      assert out =~
               "lagrange-filler: MemAvailable 6144 MB under the peak 8192 MB plus the reserve 4096 MB; nothing started",
             out

      File.write!(Path.join(dir, "meminfo"), meminfo(40))
      File.write!(Path.join(logs(dir), "filler.waited"), "#{System.os_time(:second) - 100}\n")
      {out, 0} = filler(dir)

      assert out =~
               ~r/lagrange-filler: a lane-gate claim waited 10\d s ago, within the calm of 300 s; nothing started/,
             out

      assert started(dir) == []
    end
  end

  describe "deployment/FR-1589/S3" do
    @describetag scenario: "deployment/FR-1589/S3"

    test "with the warm build and the whole verdict current, a changed test file not yet repeated gets its repeat run",
         %{tmp_dir: dir, tip: tip, mirror: mirror} do
      warm(dir, tip)
      whole(mirror, tip)
      File.write!(Path.join(logs(dir), "filler.done"), "flake demo #{tip} test/a_test.exs\n")

      {out, 0} = filler(dir)
      assert out =~ "lagrange-filler: started lagrange-filler-flake-demo-", out
      assert out =~ ": flake demo #{tip} test/b_test.exs", out

      assert [run] = started(dir)
      assert run =~ "--working-directory=#{Path.join(dir, "lane-gate/demo.warm")}", run
      assert run =~ ~r/ lagrange-as -e -s mix gatehouse\.flake test\/b_test\.exs --repeat 5$/, run
      refute run =~ "a_test.exs", run
    end
  end
end
