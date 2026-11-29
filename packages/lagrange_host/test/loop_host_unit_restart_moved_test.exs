# protects: a converge that moves a loop checkout's HEAD or runs its setup restarts the running unit once after a daemon-reload (deployment/FR-284/S1 to S2)
defmodule LagrangeHost.LoopHostUnitRestartMovedTest do
  use ExUnit.Case, async: true

  import LagrangeHost.UnitRestartFixture

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @unit "lagrange-loop-demo.service"
  @owner %{"name" => "dev1"}

  setup %{tmp_dir: dir} do
    seed_mirror(dir)
    unit_file(dir)
    {_, 0} = converge(dir, @owner)
    :ok
  end

  describe "deployment/FR-284/S1" do
    @describetag scenario: "deployment/FR-284/S1"

    test "a moved checkout restarts the running unit once, after a daemon-reload", %{tmp_dir: dir} do
      assert restarts(dir) == 0
      advance_mirror(dir)
      checkout = Path.join(home(dir, "dev1"), "loops/demo")

      {out, 0} = converge(dir, @owner)

      assert restarts(dir) == 1, out
      green = git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/demo.git"))
      assert git(~w(rev-parse HEAD), cd: checkout) == green
      assert {_, 1} = System.cmd("git", ~w(symbolic-ref -q HEAD), cd: checkout)

      calls = dir |> log() |> Enum.filter(&(&1 =~ ~r/daemon-reload|restart/))
      assert [reload, restart] = Enum.take(calls, -2)
      assert reload =~ "daemon-reload"
      assert restart =~ "restart #{@unit}"

      {out, 0} = converge(dir, @owner)

      assert restarts(dir) == 1, out
    end
  end

  describe "deployment/FR-284/S2" do
    @describetag scenario: "deployment/FR-284/S2"

    test "a setup that ran restarts the running unit", %{tmp_dir: dir} do
      before = setups(dir)

      {out, 0} = converge(dir, Map.put(@owner, "lanes", 5))

      assert setups(dir) == before + 1, out
      assert restarts(dir) == 1, out
    end
  end
end
