# protects: a clean checkout is put on the row's branch at the mirror's with every other local branch kept, a modified one or a row branch holding a commit the mirror lacks by patch is kept and named, a check run leaves a checkout where it is, and a setup that fails is named, writes no stamp and runs again (deployment/FR-253/S1 to S4, S6 to S8)
defmodule LagrangeHost.LoopHostCheckoutsMirrorTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @accounts %{"name" => "dev1", "lanes" => 3, "slots" => 4, "plan" => "max_5x"}

  defp on(path), do: git(~w(symbolic-ref -q HEAD), cd: path)

  describe "deployment/FR-253/S1" do
    @describetag scenario: "deployment/FR-253/S1"

    test "a clean checkout behind the mirror moves onto the branch of the mirror and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      want = git(~w(rev-parse develop), cd: mirror)
      path = clone(dir, "dev1")

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert on(path) == "refs/heads/develop", out
      assert File.exists?(Path.join(path, "second.txt"))
      refute out =~ "warning:", out
      assert setups(dir) == 1

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
    end

    test "a checkout already on the branch of the mirror is left and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      path = clone(dir, "dev1")
      {_, 0} = converge(dir, @accounts)
      want = git(~w(rev-parse develop), cd: mirror)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert on(path) == "refs/heads/develop", out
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

    test "a modified tracked file keeps the checkout and is named", %{tmp_dir: dir, path: path} do
      File.write!(Path.join(path, "mix.lock"), "%{mine: 1}\n")
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == head, out
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "develop", out
      assert File.read!(Path.join(path, "mix.lock")) == "%{mine: 1}\n"

      assert out =~
               ~r/warning: dev1's checkout #{Regex.escape(path)} stays where it is;[^"]*dirty/s,
             out
    end

    test "a modified tracked file on another branch keeps the checkout and is named",
         %{tmp_dir: dir, path: path} do
      git(~w(checkout -b topic), cd: path)
      File.write!(Path.join(path, "mix.lock"), "%{mine: 1}\n")
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == head, out
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic", out
      assert File.read!(Path.join(path, "mix.lock")) == "%{mine: 1}\n"
      assert out =~ ~r/warning: dev1's checkout \S+ stays where it is;[^"]*dirty/s, out
    end

    test "a row branch ahead of the mirror keeps the checkout and is named",
         %{tmp_dir: dir, path: path} do
      git(~w(pull --ff-only), cd: path)
      git(~w(commit --allow-empty -m mine), cd: path)
      ahead = git(~w(rev-parse develop), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == ahead, out
      assert on(path) == "refs/heads/develop", out

      assert out =~
               ~r/warning: dev1's checkout \S+ stays where it is;[^"]*develop holds commits the mirror's lacks/s,
             out
    end
  end

  describe "deployment/FR-253/S6" do
    @describetag scenario: "deployment/FR-253/S6"

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      %{path: clone(dir, "dev1"), want: git(~w(rev-parse develop), cd: mirror)}
    end

    test "a clean checkout on a topic with a commit the mirror lacks moves onto the branch of the mirror and keeps the topic",
         %{tmp_dir: dir, path: path, want: want} do
      git(~w(checkout -b topic), cd: path)
      git(~w(commit --allow-empty -m mine), cd: path)
      File.write!(Path.join(path, "scratch.txt"), "mine\n")
      topic = git(~w(rev-parse topic), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert on(path) == "refs/heads/develop", out
      assert git(~w(rev-parse topic), cd: path) == topic
      assert File.read!(Path.join(path, "scratch.txt")) == "mine\n"
      refute out =~ "warning:", out

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
    end

    test "a clean checkout without a local row branch gets one tracking the mirror",
         %{tmp_dir: dir, path: path, want: want} do
      git(~w(checkout -q -b topic), cd: path)
      git(~w(branch -D develop), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert on(path) == "refs/heads/develop", out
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

    test "a diverged checkout whose commit the mirror holds by patch moves onto the branch of the mirror, one it lacks stays",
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

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert on(path) == "refs/heads/develop", out
      refute out =~ "warning:", out
      assert setups(dir) == 1

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out

      File.write!(Path.join(path, "other.txt"), "mine\n")
      git(~w(add other.txt), cd: path)
      git(~w(commit -m other), cd: path)
      local = git(~w(rev-parse develop), cd: path)
      advance_mirror(dir, mirror, "mix.lock")

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == local, out
      assert on(path) == "refs/heads/develop", out
      assert out =~ ~r/warning: dev1's checkout \S+ stays where it is;[^"]*holds commits/s, out
      assert setups(dir) == 1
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
end
