defmodule LagrangeHost.MoleculeAnsibleSettingsTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "ops/ansible/molecule/mine"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))

    File.write!(
      Path.join(root, "ops/ansible/tools.pin"),
      "ANSIBLE_CORE=2.18.6\nMOLECULE=25.6.0\n"
    )

    state = Path.join(root, "state")
    File.mkdir_p!(state)
    File.write!(Path.join(state, "rehearse_ed25519"), "key\n")
    File.write!(Path.join(state, "rehearse_ed25519.pub"), "ssh-ed25519 AAAA test\n")

    bin = Path.join(root, "bin")
    File.mkdir_p!(bin)

    stub = fn name, body ->
      File.write!(Path.join(bin, name), "#!/bin/sh\n" <> body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    stub.("molecule", ~s|env > "$STUB_DIR/outer.env"\nsh -c 'ansible-playbook step.yml'\n|)

    stub.(
      "ansible-playbook",
      ~s|env > "$STUB_DIR/nested.env"\n|
    )

    {:ok, state: state, bin: bin}
  end

  defp runner(root, bin) do
    fn
      "uvx", args, opts ->
        if "molecule" in args do
          env = [{"STUB_DIR", root}, {"PATH", bin <> ":" <> System.get_env("PATH")}]

          System.cmd(
            Path.join(bin, "molecule"),
            [],
            Keyword.update(opts, :env, env, &(&1 ++ env))
          )
        else
          {"", 0}
        end

      _exe, _args, _opts ->
        {"", 0}
    end
  end

  defp env_of(root, file) do
    root
    |> Path.join(file)
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Map.new(&List.to_tuple(String.split(&1, "=", parts: 2)))
  end

  @tag subject: "testing/FR-1129/S1"
  test "testing/FR-1129/S1 a nested run sees pipelining and one persistent connection",
       %{tmp_dir: root, state: state, bin: bin} do
    config = LagrangeHost.load(root)

    assert :ok =
             LagrangeHost.Molecule.run(config, root, "mine",
               runner: runner(root, bin),
               state: state,
               port: 2222
             )

    nested = env_of(root, "nested.env")
    assert nested["ANSIBLE_PIPELINING"] == "True"
    assert nested["ANSIBLE_SSH_ARGS"] =~ "ControlMaster=auto"
    assert nested["ANSIBLE_SSH_ARGS"] =~ ~r/ControlPersist=\d+m/
    assert nested["ANSIBLE_SSH_ARGS"] =~ ~r{ControlPath=/tmp/\S*%C}
  end
end
