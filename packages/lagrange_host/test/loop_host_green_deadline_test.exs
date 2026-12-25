# protects: a whole proof that ends with 124 is no verdict: lagrange-green writes no red marker and no lagrange-green-full, exits 75, and the next run proves the tip again (deployment/FR-2217/S1)
defmodule LagrangeHost.LoopHostGreenDeadlineTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @green Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-green")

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

  defp seed_mirror(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.dirname(mirror))
    git(~w(init --bare --initial-branch=main #{mirror}))
    git(~w(init --initial-branch=main #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add mix.lock), cd: work)
    git(~w(commit -m first), cd: work)
    git(~w(push #{mirror} main), cd: work)
    {mirror, git(~w(rev-parse main), cd: work)}
  end

  defp helper(dir) do
    path = Path.join(dir, "bin/lagrange-prepush")
    File.mkdir_p!(Path.dirname(path))

    File.write!(path, """
    #!/bin/sh
    echo "prepush $*" >> "#{dir}/calls"
    [ "$1" = --wait ] || exit 0
    code="$(head -n 1 "#{dir}/code")"
    [ "$(wc -l < "#{dir}/code")" -lt 2 ] || sed -i 1d "#{dir}/code"
    if [ "$code" -eq 0 ]; then echo "prepush $2 passed; log #{dir}/run.log"; else echo "prepush $2 failed with $code; log #{dir}/run.log"; fi
    exit "$code"
    """)

    File.chmod!(path, 0o755)
    path
  end

  defp green(dir, mirror, code) do
    File.write!(Path.join(dir, "code"), "#{code}\n")

    System.cmd(@green, ["--all-tiers", mirror, helper(dir), "demo"],
      stderr_to_stdout: true,
      env: [
        {"XDG_STATE_HOME", Path.join(dir, "state")},
        {"LAGRANGE_VERDICT", "/bin/true"},
        {"LAGRANGE_STABLE_TAG", "/bin/true"}
      ]
    )
  end

  defp starts(dir, tip) do
    dir
    |> Path.join("calls")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.count(&(&1 == "prepush demo main #{tip} --nightly"))
  end

  @tag scenario: "testing/FR-1217/S4"
  test "a cancelled or killed run leaves the same tip eligible for proof", %{tmp_dir: dir} do
    {mirror, tip} = seed_mirror(dir)

    for exit <- [75, 130, 137, 143] do
      {out, code} = green(dir, mirror, exit)
      assert code == 75, out
      assert out =~ "ended with #{exit}"
      refute File.exists?(Path.join(mirror, "lagrange-green-full"))
      refute File.exists?(Path.join(mirror, "lagrange-green-failed")), out
    end

    {_, 1} = green(dir, mirror, 1)
    assert File.read!(Path.join(mirror, "lagrange-green-full")) =~ "#{tip}\tfailed"
  end

  @tag scenario: "deployment/FR-12244/S1"
  test "a proof the host stopped is made again at once, three times at most", %{tmp_dir: dir} do
    {mirror, tip} = seed_mirror(dir)

    {out, 0} = green(dir, mirror, "137\n75\n0")
    assert File.read!(Path.join(mirror, "lagrange-green-full")) == "#{tip}\tpassed\n", out
    assert starts(dir, tip) == 3

    File.rm!(Path.join(mirror, "lagrange-green-full"))
    File.rm!(Path.join(dir, "calls"))
    {out, 75} = green(dir, mirror, 137)
    assert starts(dir, tip) == 3, out
    refute File.exists?(Path.join(mirror, "lagrange-green-failed")), out
  end

  describe "deployment/FR-2217/S1" do
    @describetag scenario: "deployment/FR-2217/S1"

    test "a proof that ends with 124 marks nothing red and the next run proves the tip again",
         %{tmp_dir: dir} do
      {mirror, tip} = seed_mirror(dir)

      {out, code} = green(dir, mirror, 124)

      assert code == 75, out

      assert out =~ "deadline, not a verdict: prepush #{String.slice(tip, 0, 8)} ended with 124",
             out

      refute File.exists?(Path.join(mirror, "lagrange-green-failed")), out
      refute File.exists?(Path.join(mirror, "lagrange-green-full")), out
      refute File.exists?(Path.join(dir, "state/lagrange-green/demo/lagrange-green-failed")), out
      refute File.exists?(Path.join(mirror, "lagrange-green.lock.d")), out

      {out, 0} = green(dir, mirror, 0)

      assert File.read!(Path.join(mirror, "lagrange-green-full")) == "#{tip}\tpassed\n", out
      assert git(~w(--git-dir=#{mirror} rev-parse green)) == tip

      assert starts(dir, tip) == 2
    end

    test "a proof that fails with another exit still marks main red", %{tmp_dir: dir} do
      {mirror, tip} = seed_mirror(dir)

      {out, 1} = green(dir, mirror, 1)

      assert File.read!(Path.join(mirror, "lagrange-green-failed")) ==
               "#{tip}\t#{dir}/run.log\n",
             out

      assert File.read!(Path.join(mirror, "lagrange-green-full")) ==
               "#{tip}\tfailed #{dir}/run.log\n"
    end
  end
end
