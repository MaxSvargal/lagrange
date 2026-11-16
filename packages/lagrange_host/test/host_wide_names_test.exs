defmodule LagrangeHost.HostWideNamesTest do
  @moduledoc "`deployment/FR-093/S3`, `deployment/FR-202/S15`: the host-wide names stay the owner's beside a guest's own, twice."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag timeout: :timer.minutes(90)

  describe "deployment/FR-093/S3" do
    @describetag scenario: "deployment/FR-093/S3"

    @tag subject: ["deployment/FR-093/S3", "deployment/FR-202/S15"]
    test "the owner keeps the host-wide names, the guest gets its own, and a second converge changes nothing" do
      # The package's demo product root (`deployment/FR-226`).
      root = LagrangeHost.demo_root()
      config = LagrangeHost.load(root)

      with {:error, step, out} <- LagrangeHost.Molecule.run(config, root, "names"),
           do: flunk("#{step} failed:\n#{out}")
    end
  end
end
