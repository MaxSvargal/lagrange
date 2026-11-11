# protects: a loop account's clone is made from the mirror and reset only when every local commit is upstream by patch, a clean one behind the mirror fast-forwards and any other is kept and named, a foreign origin is kept and named, the host profile is written from the row and restored, a leftover ~/.profile.loop is noticed and untouched, and the setup runs once per lock file or profile and again after a failed one without failing the converge (deployment/FR-250/S2, S4, deployment/FR-253/S1 to S4, S8, deployment/FR-247/S1 idempotence, and each checkout has a server remote at its mirror, verification/FR-1158/S6)
defmodule LagrangeHost.LoopHostCheckoutsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag :tmp_dir

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @accounts %{"name" => "dev1", "lanes" => 3, "plan" => "max_5x"}

  describe "deployment/FR-250/S4" do
    @describetag scenario: "deployment/FR-250/S4"

    test "the profile is written from the row, a hand edit is restored, and the old file is only noticed",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      File.mkdir_p!(home(dir, "dev1"))
      old = Path.join(home(dir, "dev1"), ".profile.loop")
      File.write!(old, "export LAGRANGE_LOOP_DATABASE_URL=x\n")

      {out, 0} = converge(dir, @accounts)

      assert {terms, _} = Code.eval_file(profile(dir, "dev1"))

      assert terms[:database] ==
               "ecto://dev1@localhost/lagrange_loop_dev1?socket_dir=/var/run/postgresql"

      assert terms[:lanes] == 3
      assert terms[:service] == :systemd
      assert terms[:plan] == :max_5x
      {uid, 0} = System.cmd("id", ["-u"])
      assert terms[:docker_host] == "unix:///run/user/#{String.trim(uid)}/docker.sock"
      assert out =~ "superseded", out
      assert File.read!(old) == "export LAGRANGE_LOOP_DATABASE_URL=x\n"
      assert setups(dir) == 1

      File.write!(profile(dir, "dev1"), "[database: \"ecto://x@localhost/other\"]\n")
      {out, 0} = converge(dir, @accounts)

      assert {terms, _} = Code.eval_file(profile(dir, "dev1"))
      assert terms[:database] =~ "lagrange_loop_dev1", out
      assert setups(dir) == 2, out
    end
  end

  describe "deployment/FR-250/S2" do
    @describetag scenario: "deployment/FR-250/S2"

    test "an existing checkout keeps its commit and its uncommitted file", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      File.mkdir_p!(Path.dirname(clone(dir, "dev1")))
      git(~w(clone --branch develop #{mirror} #{clone(dir, "dev1")}))
      git(~w(commit --allow-empty -m mine), cd: clone(dir, "dev1"))
      File.write!(Path.join(clone(dir, "dev1"), "scratch.txt"), "mine\n")
      head = git(~w(rev-parse HEAD), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) == head, out
      assert File.read!(Path.join(clone(dir, "dev1"), "scratch.txt")) == "mine\n"
    end

    test "a foreign origin is kept and both URLs are named", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      File.mkdir_p!(Path.dirname(clone(dir, "dev1")))
      git(~w(clone --branch develop #{mirror} #{clone(dir, "dev1")}))
      git(~w(remote set-url origin https://example.invalid/demo.git), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts)

      assert git(~w(remote get-url origin), cd: clone(dir, "dev1")) ==
               "https://example.invalid/demo.git"

      assert out =~ "https://example.invalid/demo.git", out
      assert out =~ mirror, out
    end
  end

  describe "verification/FR-1158/S6" do
    @describetag scenario: "verification/FR-1158/S6"

    test "a checkout gets a server remote at its mirror, a wrong one is re-pointed, and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)

      {out, 0} = converge(dir, @accounts)
      assert git(~w(remote get-url server), cd: clone(dir, "dev1")) == mirror, out

      git(~w(remote set-url server /elsewhere.git), cd: clone(dir, "dev1"))
      {out, 0} = converge(dir, @accounts)
      assert git(~w(remote get-url server), cd: clone(dir, "dev1")) == mirror, out

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
      assert git(~w(remote get-url origin), cd: clone(dir, "dev1")) == mirror
    end
  end

  describe "deployment/FR-253/S1" do
    @describetag scenario: "deployment/FR-253/S1"

    test "a clean checkout behind the mirror fast-forwards and its setup runs again",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      want = git(~w(rev-parse develop), cd: mirror)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) == want, out
      assert File.exists?(Path.join(clone(dir, "dev1"), "second.txt"))
      refute out =~ "warning:", out
      assert setups(dir) == 1
    end

    test "a checkout already at the mirror is left and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)

      {_, 0} = converge(dir, @accounts)
      {out, 0} = converge(dir, @accounts)

      assert out =~ "changed=0", out
      refute out =~ "warning:", out
    end
  end

  describe "deployment/FR-253/S2" do
    @describetag scenario: "deployment/FR-253/S2"

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      %{mirror: mirror, path: clone(dir, "dev1")}
    end

    defp assert_kept(dir, path, head, reason) do
      {out, 0} = converge(dir, @accounts)
      assert git(~w(rev-parse HEAD), cd: path) == head, out
      assert out =~ ~r/warning: dev1's checkout \S+ stays where it is;[^"]*#{reason}/s, out
      out
    end

    test "a dirty worktree is kept and named", %{tmp_dir: dir, path: path} do
      File.write!(Path.join(path, "scratch.txt"), "mine\n")
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "dirty")
      assert File.read!(Path.join(path, "scratch.txt")) == "mine\n"
    end

    test "another branch with a local commit is kept and named", %{tmp_dir: dir, path: path} do
      git(~w(checkout -b topic), cd: path)
      git(~w(commit --allow-empty -m mine), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "branch topic")
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic"
    end

    test "another branch with a modified tracked file is kept and named",
         %{tmp_dir: dir, path: path} do
      git(~w(checkout -b topic), cd: path)
      File.write!(Path.join(path, "mix.lock"), "%{mine: 1}\n")
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "branch topic")
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic"
      assert File.read!(Path.join(path, "mix.lock")) == "%{mine: 1}\n"
    end

    test "another branch beside a local row branch the mirror does not contain is kept and named",
         %{tmp_dir: dir, path: path} do
      git(~w(commit --allow-empty -m mine), cd: path)
      git(~w(checkout -b topic develop~1), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "branch topic")
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic"
    end

    test "a detached HEAD is kept and named", %{tmp_dir: dir, path: path} do
      git(~w(checkout --detach), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "detached")
    end

    test "a diverged branch is kept and named", %{tmp_dir: dir, path: path} do
      git(~w(commit --allow-empty -m mine), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)
      assert_kept(dir, path, head, "diverged")
    end

    test "a branch ahead of the mirror is kept and named", %{
      tmp_dir: dir,
      mirror: mirror,
      path: path
    } do
      git(~w(pull --ff-only), cd: path)
      git(~w(commit --allow-empty -m mine), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)
      assert git(~w(rev-parse develop), cd: mirror) != head
      assert_kept(dir, path, head, "ahead")
    end
  end

  describe "deployment/FR-253/S6" do
    @describetag scenario: "deployment/FR-253/S6"

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      git(~w(checkout -b topic), cd: clone(dir, "dev1"))
      %{path: clone(dir, "dev1"), want: git(~w(rev-parse develop), cd: mirror)}
    end

    test "a clean checkout on another branch switches to the branch of its row and fast-forwards",
         %{tmp_dir: dir, path: path, want: want} do
      File.write!(Path.join(path, "scratch.txt"), "mine\n")

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "develop", out
      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert File.read!(Path.join(path, "scratch.txt")) == "mine\n"
      refute out =~ "warning:", out

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
    end

    test "a missing local branch is created tracking the mirror",
         %{tmp_dir: dir, path: path, want: want} do
      git(~w(branch -D develop), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "develop", out
      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert git(~w(rev-parse --abbrev-ref develop@{upstream}), cd: path) == "origin/develop"
      refute out =~ "warning:", out
    end
  end

  describe "deployment/FR-253/S7" do
    @describetag scenario: "deployment/FR-253/S7"

    test "a check run leaves a clean checkout on another branch where it is", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      path = clone(dir, "dev1")
      git(~w(checkout -b topic), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts, check: true)

      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic", out
      assert git(~w(rev-parse HEAD), cd: path) == head, out
    end
  end

  describe "deployment/FR-253/S8" do
    @describetag scenario: "deployment/FR-253/S8"

    test "a diverged checkout whose every local commit the mirror holds by patch moves onto the branch of the mirror",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      path = clone(dir, "dev1")
      File.write!(Path.join(path, "local.txt"), "new\n")
      git(~w(add local.txt), cd: path)
      git(~w(commit -m priority), cd: path)
      advance_mirror(dir, mirror, "local.txt")
      advance_mirror(dir, mirror, "second.txt")
      want = git(~w(rev-parse develop), cd: mirror)
      assert git(~w(rev-parse HEAD), cd: path) != git(~w(rev-parse develop~1), cd: mirror)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "develop", out
      assert File.exists?(Path.join(path, "second.txt"))
      refute out =~ "warning:", out
      assert setups(dir) == 1

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
    end

    test "a diverged checkout with one local commit the mirror lacks is kept and named",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      path = clone(dir, "dev1")
      File.write!(Path.join(path, "local.txt"), "new\n")
      git(~w(add local.txt), cd: path)
      git(~w(commit -m priority), cd: path)
      File.write!(Path.join(path, "other.txt"), "mine\n")
      git(~w(add other.txt), cd: path)
      git(~w(commit -m other), cd: path)
      advance_mirror(dir, mirror, "local.txt")
      advance_mirror(dir, mirror, "second.txt")
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == head, out
      assert out =~ ~r/warning: dev1's checkout \S+ stays where it is;[^"]*diverged/s, out
    end
  end

  describe "deployment/FR-253/S3" do
    @describetag scenario: "deployment/FR-253/S3"

    test "a check run leaves a checkout behind the mirror where it is", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      head = git(~w(rev-parse HEAD), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts, check: true)

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) == head, out
      assert git(~w(rev-parse refs/remotes/origin/develop), cd: clone(dir, "dev1")) == head
    end
  end

  describe "deployment/FR-253/S4" do
    @describetag scenario: "deployment/FR-253/S4"

    test "a setup that fails is named, writes no stamp and is run again by the next converge",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      stamp = Path.join(home(dir, "dev1"), ".local/state/lagrange/loop_setup.demo")

      {out, 0} = converge(dir, @accounts, mix_fails: true)

      assert out =~ ~r/warning: the setup of dev1's demo failed[^"]*setup refused: boom/s, out
      assert setups(dir) == 1
      refute File.exists?(stamp)

      {out, 0} = converge(dir, @accounts)
      assert setups(dir) == 2, out
      assert File.exists?(stamp)
      refute out =~ "warning:", out
    end
  end

  describe "deployment/FR-247/S1" do
    @describetag scenario: "deployment/FR-247/S1"

    test "a missing checkout is cloned, set up once, and a second converge changes nothing",
         %{tmp_dir: dir} do
      seed_mirror(dir)

      {out, 0} = converge(dir, @accounts)
      assert File.exists?(Path.join(clone(dir, "dev1"), "mix.lock")), out
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: clone(dir, "dev1")) == "develop"
      assert setups(dir) == 1

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
      assert setups(dir) == 1
    end
  end
end
