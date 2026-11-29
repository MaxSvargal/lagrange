# protects: a converge leaves a stopped unit to the enable step and a quiet converge alone, and names a failed restart without failing (deployment/FR-284/S3 to S4)
defmodule LagrangeHost.LoopHostUnitRestartQuietTest do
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

  describe "deployment/FR-284/S3" do
    @describetag scenario: "deployment/FR-284/S3"

    test "a stopped unit is enabled and never restarted", %{tmp_dir: dir} do
      File.rm!(Path.join(dir, "homes/on.dev1.#{@unit}"))
      advance_mirror(dir)
      starts = count(dir, ~r/^systemctl --user enable --now/)

      {out, 0} = converge(dir, @owner)

      assert count(dir, ~r/^systemctl --user enable --now/) == starts + 1, out
      assert restarts(dir) == 0, out
    end

    test "a quiet converge touches nothing", %{tmp_dir: dir} do
      reloads = count(dir, ~r/daemon-reload/)

      {out, 0} = converge(dir, @owner)

      assert restarts(dir) == 0, out
      assert count(dir, ~r/daemon-reload/) == reloads, out
    end

    test "a check run restarts nothing", %{tmp_dir: dir} do
      advance_mirror(dir)

      {out, 0} = converge(dir, @owner, check: true)

      assert restarts(dir) == 0, out
    end
  end

  describe "deployment/FR-284/S4" do
    @describetag scenario: "deployment/FR-284/S4"

    test "a failed restart is named and does not fail the converge", %{tmp_dir: dir} do
      advance_mirror(dir)

      {out, 0} = converge(dir, @owner, restart_fails: true)

      assert out =~ ~r/warning: the loop unit #{@unit} of dev1[^"]*Job for #{@unit} failed/s, out
    end
  end
end
