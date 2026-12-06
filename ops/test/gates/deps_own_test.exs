defmodule Ops.Gates.DepsOwnTest do
  @moduledoc "Precommit refuses a checkout whose `deps` is not its own or not its lock's (`testing/FR-1024`)."
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Result}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp precommit(root) do
    test = self()

    steps =
      for step <- Ops.Gates.list(:precommit) do
        run =
          if step.name == "deps_own",
            do: fn _argv -> Gatehouse.DepsOwn.main(root) end,
            else: fn _argv -> ran(test, step.name) end

        %{step | run: run, inputs: nil, slot: nil}
      end

    results = Gates.run(steps)
    {Enum.find(results, &(&1.step.name == "deps_own")), results}
  end

  defp ran(test, name) do
    send(test, {:ran, name})
    :ok
  end

  defp lock(root, version) do
    File.mkdir_p!(root)

    File.write!(Path.join(root, "mix.lock"), """
    %{
      "ecto": {:hex, :ecto, "#{version}", "abc", [:mix], [], "hexpm", "def"},
    }
    """)
  end

  defp hex(root, name, version) do
    dir = Path.join([root, "deps", name])
    File.mkdir_p!(dir)

    File.write!(
      Path.join(dir, "hex_metadata.config"),
      ~s({<<"name">>,<<"#{name}">>}.\n{<<"version">>,<<"#{version}">>}.\n)
    )
  end

  @tag subject: "testing/FR-1024/S1"
  test "a deps linked to another checkout's fails naming the target and the worktree command, before any other step",
       %{tmp_dir: tmp} do
    other = Path.join(tmp, "main")
    root = Path.join(tmp, "wt")
    hex(other, "ecto", "3.14.3")
    lock(root, "3.14.3")
    File.ln_s!(Path.join(other, "deps"), Path.join(root, "deps"))

    assert [_] = Gatehouse.DepsOwn.findings(root, shadow: true)

    {deps_own, results} = precommit(root)

    assert %Result{status: :failed, message: message} = deps_own
    assert message =~ Path.join(other, "deps")
    assert message =~ "mix gatehouse.worktree add"
    refute_received {:ran, _}
    assert Enum.all?(results -- [deps_own], &(&1.status != :ok))
  end

  @tag subject: "testing/FR-1024/S2"
  test "ecto at another version than the lock's fails naming ecto, both versions and mix deps.get",
       %{tmp_dir: root} do
    lock(root, "3.14.3")
    hex(root, "ecto", "3.13.0")

    assert [finding] = Gatehouse.DepsOwn.findings(root)
    assert finding =~ "ecto" and finding =~ "3.13.0" and finding =~ "3.14.3"
    assert finding =~ "mix deps.get"

    {deps_own, _results} = precommit(root)
    assert %Result{status: :failed} = deps_own
    refute_received {:ran, _}
  end

  test "a checkout's own deps at its lock's versions passes", %{tmp_dir: root} do
    lock(root, "3.14.3")
    hex(root, "ecto", "3.14.3")

    assert Gatehouse.DepsOwn.findings(root) == []
  end

  defp git!(dir, args) do
    {_, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t"] ++ args,
        cd: dir,
        stderr_to_stdout: true
      )
  end

  defp worktree_pair(tmp) do
    main = Path.join(tmp, "main")
    wt = Path.join(tmp, "wt")
    File.mkdir_p!(main)
    git!(main, ["init", "-q", "-b", "main"])
    File.write!(Path.join(main, "f"), "x")
    git!(main, ["add", "-A"])
    git!(main, ["commit", "-q", "-m", "base"])
    git!(main, ["worktree", "add", "-q", "--detach", wt])
    File.mkdir_p!(Path.join(main, "deps"))
    {main, wt}
  end

  @tag subject: "testing/FR-1024/S1"
  test "a shadow whose deps links to a sibling worktree's cloned deps passes", %{tmp_dir: tmp} do
    {main, wt} = worktree_pair(tmp)
    lock(wt, "3.14.3")
    hex(wt, "ecto", "3.14.3")
    shadow = Path.join(tmp, "shadow")
    git!(main, ["worktree", "add", "-q", "--detach", shadow])
    lock(shadow, "3.14.3")
    File.ln_s!(Path.join(wt, "deps"), Path.join(shadow, "deps"))

    assert Gatehouse.DepsOwn.findings(shadow, shadow: true) == []
  end

  @tag subject: "testing/FR-1024/S1"
  test "a shadow whose deps links to a cloned deps at another version fails", %{tmp_dir: tmp} do
    {main, wt} = worktree_pair(tmp)
    lock(wt, "3.14.3")
    hex(wt, "ecto", "3.13.0")
    shadow = Path.join(tmp, "shadow")
    git!(main, ["worktree", "add", "-q", "--detach", shadow])
    lock(shadow, "3.14.3")
    File.ln_s!(Path.join(wt, "deps"), Path.join(shadow, "deps"))

    assert [finding] = Gatehouse.DepsOwn.findings(shadow, shadow: true)
    assert finding =~ "ecto" and finding =~ "mix deps.get"
  end

  @tag subject: "testing/FR-1024/S1"
  test "a shadow whose deps links outside the repository's worktrees fails", %{tmp_dir: tmp} do
    {main, _wt} = worktree_pair(tmp)
    foreign = Path.join(tmp, "foreign")
    hex(foreign, "ecto", "3.14.3")
    shadow = Path.join(tmp, "shadow")
    git!(main, ["worktree", "add", "-q", "--detach", shadow])
    lock(shadow, "3.14.3")
    File.ln_s!(Path.join(foreign, "deps"), Path.join(shadow, "deps"))

    assert [finding] = Gatehouse.DepsOwn.findings(shadow, shadow: true)
    assert finding =~ "link to"
  end

  @tag subject: "testing/FR-1024/S1"
  test "a shadow whose deps links to a worktree deps that is itself a link fails", %{tmp_dir: tmp} do
    {main, wt} = worktree_pair(tmp)
    foreign = Path.join(tmp, "foreign")
    hex(foreign, "ecto", "3.14.3")
    File.ln_s!(Path.join(foreign, "deps"), Path.join(wt, "deps"))
    shadow = Path.join(tmp, "shadow")
    git!(main, ["worktree", "add", "-q", "--detach", shadow])
    lock(shadow, "3.14.3")
    File.ln_s!(Path.join(wt, "deps"), Path.join(shadow, "deps"))

    assert [_] = Gatehouse.DepsOwn.findings(shadow, shadow: true)
  end
end
