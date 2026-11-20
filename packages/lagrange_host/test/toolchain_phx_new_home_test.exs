# protects: deployment/FR-470/S1, the toolchain converge installs phx_new into the pinned Elixir's MIX_HOME, which a
# run under the toolchain reads, once
defmodule LagrangeHost.ToolchainPhxNewHomeTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-470/S1"

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @main Path.join(LagrangeHost.package_roles(), "toolchain/tasks/main.yml")

  @as ~S"""
  #!/bin/sh
  account=$1; shift
  export HOME="$STUB_HOMES/$account" MIX_HOME="$STUB_ELIXIR/.mix" PATH="$STUB_BIN:$PATH"
  exec "$@"
  """

  @mix ~S"""
  #!/bin/sh
  echo "mix $*" >> "$STUB_LOG"
  [ "$1 $2 $3" = "archive.install hex phx_new" ] && mkdir -p "${MIX_HOME:-$HOME/.mix}/archives/phx_new-1.8.1"
  exit 0
  """

  defp converge(dir) do
    tasks =
      for %{"name" => "The phx_new archive in the pinned Elixir's MIX_HOME" <> _} = task <-
            YamlElixir.read_all_from_file!(@main) |> List.flatten(),
          do: task

    File.write!(Path.join(dir, "tasks.json"), JSON.encode!(tasks))

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_toolchain_as: #{JSON.encode!(Path.join(dir, "bin/lagrange-as"))}
        lagrange_toolchain_owner: mise
        lagrange_toolchain_root: #{JSON.encode!(dir)}
        lagrange_toolchain_tools: [erlang, elixir]
        lagrange_toolchain_home: {elixir: #{JSON.encode!(Path.join(dir, "elixir"))}}
        lagrange_toolchain_phx_new_accounts: [dev1]
      tasks:
        - ansible.builtin.import_tasks: tasks.json
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"STUB_BIN", Path.join(dir, "bin")},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_ELIXIR", Path.join(dir, "elixir")},
        {"STUB_LOG", Path.join(dir, "log")}
      ]
    )
  end

  defp changed(out) do
    [_, n] = Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)/, out)
    String.to_integer(n)
  end

  test "a fresh toolchain gets phx_new in its MIX_HOME, and a second converge installs nothing",
       %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.mkdir_p!(Path.join(dir, "homes/dev1"))
    File.mkdir_p!(Path.join(dir, "elixir/.mix/archives/hex-2.2.1"))

    for {name, body} <- [{"lagrange-as", @as}, {"mix", @mix}] do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    assert {out, 0} = converge(dir)
    assert changed(out) == 1, out
    assert File.dir?(Path.join(dir, "elixir/.mix/archives/phx_new-1.8.1")), out
    refute File.exists?(Path.join(dir, "homes/dev1/.mix"))

    assert {again, 0} = converge(dir)
    assert changed(again) == 0, again
    assert File.read!(Path.join(dir, "log")) |> String.split("\n", trim: true) |> length() == 1
  end
end
