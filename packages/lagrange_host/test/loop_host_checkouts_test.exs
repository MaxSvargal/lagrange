# protects: a commit only a detached HEAD holds is kept under refs/kept/ and named, a detached checkout is put on its row branch at the mirror's by the step's script, on any host (deployment/FR-253/S9), a missing checkout is cloned, set up once and a second converge changes nothing (deployment/FR-523/S1 to S3, deployment/FR-247/S1), and a checkout runs the hooks gatehouse ships while a repository keeps its own (testing/FR-1190/S3)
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
      assert git(~w(symbolic-ref HEAD), cd: path) == "refs/heads/develop", out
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

defmodule LagrangeHost.LoopHostCheckoutsStepTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @repo_yml Path.join(LagrangeHost.package_roles(), "loop_host/tasks/repo.yml")

  defp git(args, dir) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  # The step's own script, run as this test's user on a scratch clone of a scratch mirror.
  defp step(path, branch) do
    task =
      @repo_yml
      |> YamlElixir.read_from_file!()
      |> Enum.find(&(&1["name"] =~ "put on the row's branch at the mirror's"))

    [script, "sh" | _] =
      task["ansible.builtin.command"]["argv"] |> Enum.drop_while(&(&1 != "-c")) |> tl()

    System.cmd("sh", ["-c", script, "sh", path, branch], stderr_to_stdout: true)
  end

  defp commit(dir, file) do
    File.write!(Path.join(dir, file), file)
    git(["add", file], dir)
    git(~w(-c user.name=t -c user.email=t@t commit -q -m) ++ [file], dir)
  end

  @tag scenario: "deployment/FR-253/S9"
  test "a clean checkout detached at an old commit while its row branch moved is put on the row branch at the mirror's",
       %{tmp_dir: dir} do
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)
    git(~w(init -q -b develop), seed)
    commit(seed, "one.txt")
    mirror = Path.join(dir, "mirror.git")
    {_, 0} = System.cmd("git", ["clone", "-q", "--bare", seed, mirror])
    path = Path.join(dir, "loops/demo")
    {_, 0} = System.cmd("git", ["clone", "-q", mirror, path])
    git(~w(checkout -q --detach), path)

    commit(seed, "second.txt")
    git(["push", "-q", mirror, "develop"], seed)
    want = git(~w(rev-parse develop), mirror)
    git(~w(fetch -q origin), path)
    git(["update-ref", "refs/heads/develop", want], path)

    assert {"moved\n", 0} = step(path, "develop")

    assert git(~w(symbolic-ref HEAD), path) == "refs/heads/develop"
    assert git(~w(rev-parse HEAD), path) == want
    assert File.exists?(Path.join(path, "second.txt"))
    assert git(~w(status --porcelain --untracked-files=no), path) == ""
    assert git(~w(rev-parse --abbrev-ref develop@{upstream}), path) == "origin/develop"

    assert {"", 0} = step(path, "develop")
  end
end
