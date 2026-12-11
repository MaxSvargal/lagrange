# protects: the host profile is written from the row and restored, a leftover ~/.profile.loop is noticed and untouched, an existing checkout keeps its commit and its uncommitted file, a foreign origin is kept and both URLs are named (deployment/FR-250/S2, S4), and each checkout has a server remote at its mirror (verification/FR-1158/S6)
defmodule LagrangeHost.LoopHostCheckoutsKeepTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @accounts %{"name" => "dev1", "lanes" => 3, "slots" => 4, "plan" => "max_5x"}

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
      assert terms[:slots] == 4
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
      File.write!(Path.join(clone(dir, "dev1"), "mix.lock"), "%{mine: 1}\n")
      head = git(~w(rev-parse HEAD), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) == head, out
      assert File.read!(Path.join(clone(dir, "dev1"), "mix.lock")) == "%{mine: 1}\n"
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
end
