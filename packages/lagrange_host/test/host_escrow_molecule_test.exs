defmodule LagrangeHost.HostEscrowMoleculeTest do
  @moduledoc "The `escrow` scenario over a repository with no `ops/secrets`, with a throwaway age key."

  use ExUnit.Case, async: false

  @moduletag :integration_docker
  @moduletag :tmp_dir
  @moduletag timeout: :timer.minutes(30)

  @tag subject: "deployment/FR-148/S1"
  test "the escrow scenario captures a declared setting as ciphertext and restores it",
       %{tmp_dir: root} do
    for tool <- ~w(age-keygen sops) do
      if System.find_executable(tool) == nil, do: flunk("#{tool} is what the escrow runs on")
    end

    File.mkdir_p!(Path.join(root, "ops/ansible"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "reels"}))

    File.cp!(
      Path.join(LagrangeHost.priv(), "ansible/tools.pin"),
      Path.join(root, "ops/ansible/tools.pin")
    )

    System.put_env("SOPS_AGE_KEY_FILE", Path.join(root, "age.key"))
    on_exit(fn -> System.delete_env("SOPS_AGE_KEY_FILE") end)

    config = LagrangeHost.load(root)

    result =
      LagrangeHost.DockerDisk.one_at_a_time(fn ->
        LagrangeHost.Molecule.run(config, root, "escrow")
      end)

    with {:error, step, out} <- result, do: flunk("#{step} failed:\n#{out}")
  end
end
