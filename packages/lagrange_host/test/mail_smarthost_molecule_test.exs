defmodule LagrangeHost.MailSmarthostMoleculeTest do
  @moduledoc "`deployment/FR-368`: the `mail` role logging in to a smarthost."

  use ExUnit.Case, async: true

  @moduletag :integration_docker
  @moduletag timeout: :timer.minutes(90)

  @tag scenario: ["deployment/FR-368/S1", "deployment/FR-368/S2"]
  test "mail leaves through the smarthost with the login, and a login with no password stops the converge" do
    root = LagrangeHost.demo_root()
    config = LagrangeHost.load(root)

    case LagrangeHost.Molecule.run(config, root, "mail_smarthost", []) do
      :ok -> :ok
      {:error, step, out} -> flunk("#{step} failed:\n#{out}")
    end
  end
end
