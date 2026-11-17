defmodule Gatehouse.HeavyToolchainTest do
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  # protects: testing/FR-1353, a heavy run is refused at enqueue on other pins than mise.toml
  # and runs under `mise exec --`, so no ticket waits its turn only to fail on the toolchain

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  describe "testing/FR-1353/S1" do
    @describetag scenario: "testing/FR-1353/S1"

    test "an enqueuer on other pins exits 75 with the fix and takes no ticket", %{tmp_dir: dir} do
      context = queue(dir)
      File.write!(Path.join(dir, "mise.toml"), "[tools]\nelixir = \"9.9.9\"\n")

      {output, status} = heavy(context, ["enqueue", "--", "/bin/bash", "-c", "true"])

      assert status == 75, output
      assert output =~ "elixir is #{System.version()}, mise.toml pins 9.9.9", output
      assert output =~ "fix: enqueue under mise exec --", output
      assert Path.wildcard(Path.join(context.queue, "*.json")) == []
    end
  end

  describe "testing/FR-1353/S2" do
    @describetag scenario: "testing/FR-1353/S2"

    test "a queued run starts under mise exec where mise is on the PATH", %{tmp_dir: dir} do
      bin = Path.join(dir, "mise-bin")
      File.mkdir_p!(bin)

      File.write!(
        Path.join(bin, "mise"),
        "#!/bin/sh\necho \"mise-stub $1 $2\"\nshift 2\nexec \"$@\"\n"
      )

      File.chmod!(Path.join(bin, "mise"), 0o755)

      context = queue(dir)

      context = %{
        context
        | env: [{"PATH", bin <> ":" <> System.get_env("PATH", "")} | context.env]
      }

      id = enqueue(context, "A", hold: false)
      assert_started("A")

      {output, status} = heavy(context, ["wait", id])
      assert status == 0, output
      assert output =~ "mise-stub exec --", output
      assert output =~ "A-out", output
    end
  end
end
