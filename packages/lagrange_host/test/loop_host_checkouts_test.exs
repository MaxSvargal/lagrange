# protects: a commit only a detached HEAD holds is kept under refs/kept/ and named, a missing checkout is cloned, set up once and a second converge changes nothing (deployment/FR-523/S1 to S3, deployment/FR-247/S1), and a checkout runs the hooks gatehouse ships while a repository keeps its own (testing/FR-1190/S3)
defmodule LagrangeHost.LoopHostCheckoutsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @accounts %{"name" => "dev1", "lanes" => 3, "slots" => 4, "plan" => "max_5x"}

  describe "deployment/FR-523" do
    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      path = clone(dir, "dev1")
      git(~w(checkout -q --detach), cd: path)
      git(["commit", "--allow-empty", "-q", "-m", "approve c1"], cd: path)
      %{path: path, want: git(~w(rev-parse develop), cd: mirror)}
    end

    defp kept(path), do: git(["for-each-ref", "--format=%(refname)", "refs/kept"], cd: path)

    @tag scenario: "deployment/FR-523/S1"
    test "a detached-only commit is kept and named", %{tmp_dir: dir, path: path, want: want} do
      commit = git(~w(rev-parse HEAD), cd: path)
      sha12 = String.slice(commit, 0, 12)

      {out, 0} = converge(dir, @accounts)

      assert git(["rev-parse", "refs/kept/" <> sha12], cd: path) == commit, out
      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert detached?(path), out
      refute git(["for-each-ref", "--format=%(refname)", "refs/heads"], cd: path) =~ "kept"

      assert out =~
               ~r/warning: dev1's checkout #{Regex.escape(path)} held commit #{sha12} \(approve c1\) on a detached HEAD only;\s+kept as refs\/kept\/#{sha12}/s,
             out

      {out, 0} = converge(dir, @accounts)
      refute out =~ "warning:", out
      assert kept(path) == "refs/kept/" <> sha12
    end

    @tag scenario: "deployment/FR-523/S2"
    test "a commit a ref holds writes nothing", %{tmp_dir: dir, path: path} do
      commit = git(~w(rev-parse HEAD), cd: path)
      git(["branch", "approve/1a2b3c4d", commit], cd: path)

      {out, 0} = converge(dir, @accounts)

      assert kept(path) == "", out
      assert git(~w(rev-parse approve/1a2b3c4d), cd: path) == commit
      refute out =~ "warning:", out
    end

    @tag scenario: "deployment/FR-523/S3"
    test "check mode keeps nothing", %{tmp_dir: dir, path: path} do
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts, check: true)

      assert kept(path) == "", out
      assert git(~w(rev-parse HEAD), cd: path) == head, out
    end
  end

  describe "deployment/FR-247/S1" do
    @describetag scenario: "deployment/FR-247/S1"

    test "a missing checkout is cloned, set up once, and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)

      {out, 0} = converge(dir, @accounts)
      assert File.exists?(Path.join(clone(dir, "dev1"), "mix.lock")), out

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) ==
               git(~w(rev-parse develop), cd: mirror)

      assert setups(dir) == 1

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
      assert setups(dir) == 1
    end
  end

  describe "testing/FR-1190/S3" do
    @describetag scenario: "testing/FR-1190/S3"

    test "a checkout runs the hooks gatehouse ships, and a repository keeps its own",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      work = Path.join(dir, "work")
      hook = Path.join(work, "packages/gatehouse/priv/githooks/pre-push")
      File.mkdir_p!(Path.dirname(hook))
      File.write!(hook, "#!/bin/sh\n")
      git(~w(add packages), cd: work)
      git(~w(commit -m hooks), cd: work)
      git(~w(push #{mirror} develop), cd: work)
      seed_clone(dir, mirror)
      git(~w(config core.hooksPath .githooks), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts)

      assert git(~w(config core.hooksPath), cd: clone(dir, "dev1")) ==
               "packages/gatehouse/priv/githooks",
             out

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out

      File.mkdir_p!(Path.join(clone(dir, "dev1"), "own"))
      git(~w(config core.hooksPath own), cd: clone(dir, "dev1"))
      {out, 0} = converge(dir, @accounts)
      assert git(~w(config core.hooksPath), cd: clone(dir, "dev1")) == "own", out
    end
  end
end
