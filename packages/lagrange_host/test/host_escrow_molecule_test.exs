defmodule LagrangeHost.HostEscrowMoleculeTest do
  @moduledoc "The `escrow` scenario over a repository with no `ops/secrets`, with a throwaway age key."

  use ExUnit.Case, async: false

  @moduletag :integration_docker
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: :timer.minutes(90)

  @tag subject: "deployment/FR-148/S1"
  test "the escrow scenario captures a declared setting as ciphertext and restores it",
       %{tmp_dir: root} do
    for tool <- ~w(age-keygen sops) do
      if System.find_executable(tool) == nil, do: flunk("#{tool} is what the escrow runs on")
    end

    File.mkdir_p!(Path.join(root, "ops/ansible"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "reels"}))

    ansible = Path.join(root, "ops/ansible")

    for file <- ~w(tools.pin requirements.yml) do
      File.cp!(Path.join(LagrangeHost.priv(), "ansible/#{file}"), Path.join(ansible, file))
    end

    File.mkdir_p!(Path.join(ansible, "inventory/group_vars/all"))
    File.mkdir_p!(Path.join(ansible, "group_vars/all"))

    for file <- ~w(accounts budget product) do
      File.write!(Path.join(ansible, "inventory/group_vars/all/#{file}.yml"), "---\n")
    end

    File.write!(Path.join(ansible, "group_vars/all/extensions.yml"), "---\n")

    File.write!(
      Path.join(ansible, "inventory/group_vars/all/main.yml"),
      "lagrange_release_name: reels\nlagrange_restart_services: true\n"
    )

    config = LagrangeHost.load(root)
    age_key = {"SOPS_AGE_KEY_FILE", Path.join(root, "age.key")}

    runner = fn exe, args, opts ->
      opts = Keyword.update(opts, :env, [age_key], &[age_key | &1])
      System.cmd(System.find_executable(exe) || exe, args, opts)
    end

    result =
      Gatehouse.HeavyRun.turn("escrow scenario", fn ->
        LagrangeHost.Molecule.run(config, root, "escrow", runner: runner)
      end)

    case result do
      :ok -> :ok
      :cancelled -> flunk("not run: the push gate it runs in is already red")
      {:error, step, out} -> flunk("#{step} failed:\n#{out}")
    end
  end
end
