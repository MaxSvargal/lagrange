# protects: the converge weighs the prepush proof slice evenly with app.slice, turns busy-wait off, caps the memory of both and starts the prepush unit in the proof slice, an account of a repository not marked prepush still gets the ceiling of app.slice (deployment/FR-294/S1 to S3), and a start while every seat is busy is refused, naming the units (deployment/FR-256/S3)
defmodule LagrangeHost.LoopHostPrepushMarkedTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostPrepushCase

  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]
  @plain [%{"name" => "demo", "branch" => "develop"}]

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_, 0} = converge(dir, @marked)
      %{}
    end)
  end

  describe "deployment/FR-294" do
    setup :ready

    defp proof_slice(dir), do: Path.join(home(dir), ".config/systemd/user/prepush.slice")

    defp work_slice(dir),
      do: Path.join(home(dir), ".config/systemd/user/app.slice.d/10-lagrange.conf")

    @tag scenario: "deployment/FR-294/S1"
    test "S1 the converge weighs the proof slice evenly with app.slice, and settles",
         %{tmp_dir: dir} do
      proof = File.read!(proof_slice(dir))
      work = File.read!(work_slice(dir))

      for body <- [proof, work], do: assert(body =~ ~r/^\[Slice\]$/m, body)
      assert proof =~ ~r/^CPUWeight=100$/m, proof
      assert proof =~ ~r/^IOWeight=100$/m, proof
      assert work =~ ~r/^CPUWeight=100$/m, work
      assert work =~ ~r/^IOWeight=100$/m, work
      refute Path.basename(proof_slice(dir), ".slice") =~ "-"

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    @tag scenario: "deployment/FR-2306/S1"
    test "S1 the converge turns busy-wait off for the user manager's units, and settles",
         %{tmp_dir: dir} do
      env = File.read!(Path.join(home(dir), ".config/environment.d/62-lagrange-busy-wait.conf"))
      assert env =~ ~r/^ERL_AFLAGS=\+sbwt none \+sbwtdcpu none \+sbwtdio none$/m, env

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    @tag scenario: "deployment/FR-294/S3"
    test "S3 the converge caps the memory of the proof slice and of app.slice",
         %{tmp_dir: dir} do
      proof = File.read!(proof_slice(dir))
      work = File.read!(work_slice(dir))

      assert proof =~ ~r/^MemoryHigh=14G$/m, proof
      assert proof =~ ~r/^MemoryMax=18G$/m, proof
      assert work =~ ~r/^MemoryHigh=50%$/m, work
      assert work =~ ~r/^MemoryMax=60%$/m, work
    end

    @tag scenario: "deployment/FR-294/S2"
    test "S2 the prepush unit starts in the proof slice", %{tmp_dir: dir, short: short} do
      {_, 0} = helper(dir, ["develop"])

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~ ~r/^systemd-run unit=lagrange-prepush-#{short} in .* slice=prepush\.slice$/)
             ),
             Enum.join(log_lines(dir), "\n")
    end
  end

  describe "deployment/FR-294 without a repository marked prepush" do
    @tag scenario: "deployment/FR-294/S3"
    test "S3 the account still gets the ceiling of app.slice", %{tmp_dir: dir} do
      seed_mirror(dir)
      {out, 0} = converge(dir, @plain)

      body = File.read!(Path.join(home(dir), ".config/systemd/user/app.slice.d/10-lagrange.conf"))
      assert body =~ ~r/^MemoryMax=60%$/m, out
    end
  end

  describe "deployment/FR-256/S3" do
    @describetag scenario: "deployment/FR-256/S3"
    setup :ready

    test "a start while every seat is busy is refused, naming the units, and starts nothing",
         %{tmp_dir: dir} do
      File.write!(
        Path.join(dir, "active"),
        "lagrange-prepush-deadbeef\nlagrange-prepush-feedface\n"
      )

      File.write!(Path.join(logs(dir), "prepush-deadbeef.seat"), "1\n")
      File.write!(Path.join(logs(dir), "prepush-feedface.seat"), "2\n")

      {out, code} = helper(dir, ["develop"])

      assert code != 0, out
      assert out =~ "all 2 seats", out
      assert out =~ "lagrange-prepush-deadbeef", out
      assert out =~ "lagrange-prepush-feedface", out
      refute Enum.any?(log_lines(dir), &(&1 =~ "systemd-run"))
    end
  end
end
