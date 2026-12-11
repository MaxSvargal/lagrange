# protects: the role writes a forward target's file and admits push options on its mirrors, removes the file and its armed guard off a target, and a fleet forward reaches a guarded target that refuses a client's push (deployment/FR-2043/S3, S4); a fleet forward reaches a target that advertises no push options (deployment/FR-2047/S2); off the primary the train's units are removed (deployment/FR-2045/S2)
defmodule LagrangeHost.LoopHostForwardTargetPlayTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase

  @primary "dev1@10.0.0.1:/srv/git/lagrange.git"

  defp converge(dir, root, rows, extra \\ %{}) do
    vars =
      Map.merge(
        %{
          "lagrange_loop_group" => group(),
          "lagrange_loop_mirror_root" => root,
          "lagrange_loop_mirror_owner" => user(),
          "lagrange_loop_key_owner" => user(),
          "lagrange_loop_mirror_root_group" => group(),
          "lagrange_loop_repos" => rows,
          "lagrange_loop_check_hosts" => []
        },
        extra
      )

    assert {out, 0} = play(dir, vars, ~w(mirrors.yml), [])
    out
  end

  defp target_fleet(from),
    do: %{
      "lagrange_fleet" => %{
        "name" => "check",
        "primary" => false,
        "targets" => %{"lagrange" => %{"primary" => @primary, "from" => from}}
      }
    }

  @tag scenario: "deployment/FR-2043/S3"
  test "a target's mirror names its primary and forwarders, and loses the file off a target",
       %{tmp_dir: dir} do
    root = Path.join(dir, "srv/git")
    rows = [%{"name" => "lagrange", "branch" => "main"}, %{"name" => "shop", "branch" => "main"}]

    converge(dir, root, rows, target_fleet(["dev", "loop2"]))

    assert File.read!(Path.join(root, "lagrange.git/lagrange-forward-target")) ==
             "primary=#{@primary}\nfrom=dev\nfrom=loop2\n"

    refute File.exists?(Path.join(root, "shop.git/lagrange-forward-target"))

    for name <- ~w(lagrange shop),
        do:
          assert(
            git(~w(config --get receive.advertisePushOptions), cd: Path.join(root, "#{name}.git")) ==
              "true"
          )

    File.write!(Path.join(root, "lagrange.git/lagrange-forward-armed"), "dev\n")
    out = converge(dir, root, rows)
    refute File.exists?(Path.join(root, "lagrange.git/lagrange-forward-target")), out
    refute File.exists?(Path.join(root, "lagrange.git/lagrange-forward-armed")), out
  end

  @tag scenario: "deployment/FR-2047/S2"
  test "a fleet forward lands on a target that advertises no push options", %{tmp_dir: dir} do
    target = Path.join(dir, "old/lagrange.git")
    git(~w(init -q --bare --initial-branch=main #{target}))

    key = Path.join(dir, "keys/fleet.key")
    File.mkdir_p!(Path.dirname(key))
    File.write!(key, "not a key\n")

    source_root = Path.join(dir, "source/srv/git")

    converge(dir, source_root, [
      %{
        "name" => "lagrange",
        "branch" => "main",
        "forward" => target,
        "forward_key" => key,
        "forward_hold" => false,
        "forward_from" => "dev"
      }
    ])

    work = Path.join(dir, "work")
    git(~w(init -q --initial-branch=main #{work}))
    File.write!(Path.join(work, "a"), "a\n")
    git(~w(add a), cd: work)
    git(~w(commit -q -m a), cd: work)
    git(~w(branch lane), cd: work)

    assert {_, 0} =
             System.cmd(
               "git",
               ["push", "-q", Path.join(source_root, "lagrange.git"), "main", "lane"],
               cd: work,
               stderr_to_stdout: true,
               env: [{"LAGRANGE_FORWARD_WAIT", "1"}, {"GIT_CONFIG_GLOBAL", "/dev/null"}]
             )

    sha = git(~w(rev-parse HEAD), cd: work)
    log = File.read!(Path.join(source_root, "lagrange.git/forward.log"))
    assert git(~w(rev-parse main), cd: target) == sha, log
    assert git(~w(rev-parse lane), cd: target) == sha, log
  end

  @tag scenario: "deployment/FR-2043/S4"
  test "a fleet forward lands on a guarded target, a client's push there is refused",
       %{tmp_dir: dir} do
    target_root = Path.join(dir, "target/srv/git")

    converge(
      dir,
      target_root,
      [%{"name" => "lagrange", "branch" => "main"}],
      target_fleet(["dev"])
    )

    target = Path.join(target_root, "lagrange.git")

    key = Path.join(dir, "keys/fleet.key")
    File.mkdir_p!(Path.dirname(key))
    File.write!(key, "not a key\n")

    source_root = Path.join(dir, "source/srv/git")

    converge(dir, source_root, [
      %{
        "name" => "lagrange",
        "branch" => "main",
        "forward" => target,
        "forward_key" => key,
        "forward_hold" => false,
        "forward_from" => "dev"
      }
    ])

    work = Path.join(dir, "work")
    git(~w(init -q --initial-branch=main #{work}))
    File.write!(Path.join(work, "a"), "a\n")
    git(~w(add a), cd: work)
    git(~w(commit -q -m a), cd: work)
    sha = git(~w(rev-parse HEAD), cd: work)

    env = [{"LAGRANGE_FORWARD_WAIT", "1"}, {"GIT_CONFIG_GLOBAL", "/dev/null"}]

    assert {_, 0} =
             System.cmd("git", ["push", "-q", Path.join(source_root, "lagrange.git"), "main"],
               cd: work,
               stderr_to_stdout: true,
               env: env
             )

    assert git(~w(rev-parse main), cd: target) == sha

    File.write!(Path.join(work, "b"), "b\n")
    git(~w(add b), cd: work)
    git(~w(commit -q -m b), cd: work)

    assert {out, status} =
             System.cmd("git", ["push", target, "main"],
               cd: work,
               stderr_to_stdout: true,
               env: env
             )

    assert status != 0 and out =~ @primary, out
    assert git(~w(rev-parse main), cd: target) == sha
  end

  @tag scenario: "deployment/FR-2045/S2"
  test "off the primary the train's units are removed and its state kept", %{tmp_dir: dir} do
    units = Path.join(dir, "units")
    state = Path.join(dir, "home/dev2/orch/trainq/queue")
    File.mkdir_p!(units)
    File.mkdir_p!(Path.dirname(state))
    File.write!(state, "entry\n")

    for unit <- ~w(lagrange-trainq.service lagrange-trainq.timer),
        do: File.write!(Path.join(units, unit), "")

    assert {out, 0} =
             play(
               dir,
               %{
                 "lagrange_steward_create_account" => false,
                 "lagrange_steward_unit_dir" => units,
                 "lagrange_trainq_account" => "dev2"
               },
               ["trainq_off.yml"],
               []
             )

    assert File.ls!(units) == [], out
    assert File.read!(state) == "entry\n"
  end
end
