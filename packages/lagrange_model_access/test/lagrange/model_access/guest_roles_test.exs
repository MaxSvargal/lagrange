defmodule Lagrange.ModelAccess.GuestRolesTest do
  @moduledoc "`deployment/FR-202/S2`: a guest leaves ffmpeg and the agent CLI's link to the host owner."
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @roles Path.expand("../../../priv/ansible/roles", __DIR__)

  defp converge(root, vars, role \\ "media_programs", args \\ []) do
    File.write!(
      Path.join(root, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: vars,
          tasks: [%{"ansible.builtin.import_role" => %{"name" => role}}]
        }
      ])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
        ["-c", "local", "play.yml"] ++ args,
      cd: root,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"ANSIBLE_ROLES_PATH", Enum.join([@roles, LagrangeHost.package_roles()], ":")}
      ]
    )
  end

  @link "A stable path to the CLI for an operator at a prompt"

  defp agent_cli(root) do
    prefix = Path.join(root, "agent-cli")
    File.mkdir_p!(Path.join(prefix, "bin"))
    claude = Path.join(prefix, "bin/claude")
    File.write!(claude, "#!/bin/sh\necho '2.1.280 (Claude Code)'\n")
    File.chmod!(claude, 0o755)

    %{
      "lagrange_host_owner" => "demo",
      "lagrange_product" => "shop",
      "lagrange_agent_cli_prefix" => prefix
    }
  end

  defp programs(root, series) do
    for {name, body} <- [ffmpeg: "echo 'ffmpeg version #{series} Copyright'", ffprobe: "true"] do
      path = Path.join(root, "#{name}")
      File.write!(path, "#!/bin/sh\n#{body}\n")
      File.chmod!(path, 0o755)
    end

    %{
      "lagrange_host_owner" => "demo",
      "lagrange_ffmpeg" => Path.join(root, "ffmpeg"),
      "lagrange_ffprobe" => Path.join(root, "ffprobe")
    }
  end

  describe "deployment/FR-202/S2" do
    @describetag scenario: "deployment/FR-202/S2"

    @tag subject: "deployment/FR-202/S2/installs-nothing-under-another-series"
    test "a guest under another ffmpeg series installs nothing, and says so", %{tmp_dir: root} do
      {out, status} = converge(root, programs(root, "7.0.2"))

      assert status == 0, out
      assert out =~ ~r/TASK \[media_programs : Install ffmpeg\] \**\nskipping:/
      assert out =~ "NOTICE: ffmpeg 7.0.2 is installed by the host owner demo"
    end

    @tag subject: "deployment/FR-202/S2/no-ffmpeg-names-the-owner"
    test "a guest on a host with no ffmpeg names the owner to converge", %{tmp_dir: root} do
      vars = Map.put(programs(root, "6.1"), "lagrange_ffmpeg", Path.join(root, "absent"))
      {out, status} = converge(root, vars)

      assert status != 0, out
      assert out =~ "register media_programs in the host owner demo"
    end

    @tag subject: "deployment/FR-202/S2/links-no-claude"
    test "a guest links no claude into /usr/local/bin", %{tmp_dir: root} do
      link = ~r/#{@link}\] \**\n(?:.*\n)*?(changed|ok|skipping|fatal): \[localhost\]/

      {out, status} =
        converge(root, agent_cli(root), "agent_cli", ["--check", "--start-at-task", @link])

      assert status == 0, out
      assert [_, "skipping"] = Regex.run(link, out)

      {out, status} =
        converge(root, Map.delete(agent_cli(root), "lagrange_host_owner"), "agent_cli", [
          "--check",
          "--start-at-task",
          @link
        ])

      assert status == 0, out
      assert [_, "changed"] = Regex.run(link, out)
    end
  end
end
