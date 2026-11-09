defmodule Lagrange.Platform.ReleaseSetupTest do
  @moduledoc "`Lagrange.Platform.Release.setup_steps/2`: the kernel's steps, then each registered extension's (`platform/FR-224`)."
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Release

  defmodule Caps do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def setup_steps, do: [{"seed_plan_caps", fn -> {:ok, "created: (none)"} end}]
  end

  defmodule Plans do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def setup_steps,
      do: [
        {"seed_billing_plans", fn -> {:ok, "seeded: (none)"} end},
        {"seed_credit_packs", fn -> {:ok, "seeded: (none)"} end}
      ]
  end

  defmodule SeedsOne do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def setup_steps, do: [{"seed", fn -> {:ok, send(self(), {:ran, "one"})} end}]
  end

  defmodule SeedsTwo do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def setup_steps, do: [{"seed", fn -> {:ok, send(self(), {:ran, "two"})} end}]
  end

  defmodule Seeded do
    use Lagrange.Product

    identity do
      name("Seeded")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Platform.ReleaseSetupTest.Caps)
      extension(Lagrange.Platform.ReleaseSetupTest.Plans)
    end
  end

  defmodule Twice do
    use Lagrange.Product

    identity do
      name("Twice")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Platform.ReleaseSetupTest.SeedsOne)
      extension(Lagrange.Platform.ReleaseSetupTest.SeedsTwo)
    end
  end

  defp kernel, do: [{"roles", fn -> {:ok, "kept"} end}, {"migrate", fn -> {:ok, "0 applied"} end}]

  @tag scenario: "platform/FR-224/S1"
  @tag subject: "platform/FR-224/S1/framework-seeds-run-without-a-product"
  test "the kernel's steps run, then the registered extensions' seeds in order" do
    with_config(:lagrange_kernel, product: Seeded)

    assert {:ok, steps} = Release.setup_steps(Seeded, kernel())

    out = capture_io(fn -> Release.run_steps(steps) end)

    assert out
           |> String.split("\n", trim: true)
           |> Enum.map(&(&1 |> String.split(" --") |> hd())) == [
             "setup: roles ok",
             "setup: migrate ok",
             "setup: seed_plan_caps ok",
             "setup: seed_billing_plans ok",
             "setup: seed_credit_packs ok"
           ]
  end

  @tag scenario: "platform/FR-224/S1"
  @tag subject: "platform/FR-224/S1/harden-runs-before-verify"
  test "the kernel's own chain keeps harden between own and verify" do
    assert {:ok, steps} = Release.setup_steps(nil)

    assert Enum.map(steps, &elem(&1, 0)) ==
             ["roles", "migrate", "own", "harden", "verify", "rename_workers"]
  end

  @tag scenario: "platform/FR-224/S2"
  @tag subject: "platform/FR-224/S2/a-duplicate-step-name"
  test "a step two extensions declare names both and runs nothing" do
    with_config(:lagrange_kernel, product: Twice)

    assert {:error, message} = Release.setup_steps(Twice, kernel())
    assert message =~ inspect(SeedsOne)
    assert message =~ inspect(SeedsTwo)
    assert message =~ ~s("seed")
    refute_received {:ran, _}
  end
end
