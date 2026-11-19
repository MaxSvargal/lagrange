defmodule LagrangeHost.LoopAgentCliTest do
  @moduledoc "`deployment/FR-438`: the owner gets the agent CLI at its pin when it has none."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @defaults Path.join(LagrangeHost.package_roles(), "loop_host/defaults/main.yml")
  @account Path.join(LagrangeHost.package_roles(), "loop_host/tasks/account.yml")

  defp install_task do
    @account
    |> YamlElixir.read_from_file!()
    |> Enum.find(&(&1["name"] =~ "agent CLI"))
  end

  defp converge(dir) do
    stub = Path.join(dir, "lagrange-as")

    File.write!(stub, """
    #!/bin/sh
    echo "$*" >>#{dir}/as.calls
    mkdir -p #{dir}/home/.local/bin && touch #{dir}/home/.local/bin/claude
    """)

    File.chmod!(stub, 0o755)

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          connection: "local",
          gather_facts: false,
          vars_files: [@defaults],
          vars: %{
            "lagrange_acct" => %{"name" => "dev1"},
            "lagrange_acct_home" => Path.join(dir, "home")
          },
          tasks: [install_task()]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml -e) ++
          ["lagrange_loop_as=#{stub}"],
        cd: dir,
        stderr_to_stdout: true,
        env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
      )

    assert status == 0, out
    out
  end

  describe "deployment/FR-438/S1" do
    @describetag scenario: "deployment/FR-438/S1"

    test "an owner without the CLI gets it at the pin as itself, and a second converge installs nothing",
         %{tmp_dir: dir} do
      [_, pin] = Regex.run(~r/^lagrange_loop_agent_cli_version: "(\S+)"$/m, File.read!(@defaults))

      out = converge(dir)
      calls = File.read!(Path.join(dir, "as.calls"))

      assert calls =~
               "-n dev1 npm install -g --prefix #{dir}/home/.local @anthropic-ai/claude-code@#{pin}",
             out

      out = converge(dir)
      assert out =~ "changed=0", out
      assert File.read!(Path.join(dir, "as.calls")) == calls
    end
  end
end
