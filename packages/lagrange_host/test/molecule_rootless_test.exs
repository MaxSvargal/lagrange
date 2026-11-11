defmodule LagrangeHost.MoleculeRootlessTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @rootless ~s(["name=seccomp,profile=builtin","name=rootless","name=cgroupns"]\n)
  @rootful ~s(["name=seccomp,profile=builtin","name=cgroupns"]\n)

  defp molecule_env(root, security_options) do
    File.mkdir_p!(Path.join(root, "ops/ansible/molecule/mine"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))

    File.write!(
      Path.join(root, "ops/ansible/tools.pin"),
      "ANSIBLE_CORE=2.18.6\nMOLECULE=25.6.0\n"
    )

    state = Path.join(root, "state")
    File.mkdir_p!(state)
    File.write!(Path.join(state, "rehearse_ed25519"), "k")
    File.write!(Path.join(state, "rehearse_ed25519.pub"), "k")
    test = self()

    runner = fn
      "docker", ["info" | _], _ ->
        {security_options, 0}

      "docker", ["port" | _], _ ->
        {"127.0.0.1:49200\n", 0}

      "uvx", args, opts ->
        if "molecule" in args, do: send(test, {:env, opts[:env]})
        {"", 0}

      _, _, _ ->
        {"", 0}
    end

    assert :ok =
             LagrangeHost.Molecule.run(LagrangeHost.load(root), root, "mine",
               runner: runner,
               state: state
             )

    assert_received {:env, env}
    Map.new(env)
  end

  test "a rootless engine's run skips the rootless sandbox proof", %{tmp_dir: root} do
    assert %{"ANSIBLE_SKIP_TAGS" => "rootless_sandbox"} = molecule_env(root, @rootless)
  end

  test "a rootful engine's run keeps it", %{tmp_dir: root} do
    refute Map.has_key?(molecule_env(root, @rootful), "ANSIBLE_SKIP_TAGS")
  end
end
