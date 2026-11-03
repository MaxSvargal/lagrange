defmodule Lagrange.ModelAccess.MediaProgramsRoleTest do
  @moduledoc "`deployment/FR-202/S2`: a guest installs no ffmpeg and runs under the owner's."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @roles Path.expand("../../../priv/ansible/roles", __DIR__)

  defp converge(root, vars) do
    File.write!(
      Path.join(root, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: vars,
          tasks: [%{"ansible.builtin.import_role" => %{"name" => "media_programs"}}]
        }
      ])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    System.cmd(
      "uvx",
      ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
        ["-c", "local", "play.yml"],
      cd: root,
      stderr_to_stdout: true,
      env: [{"ANSIBLE_NOCOLOR", "1"}, {"ANSIBLE_ROLES_PATH", @roles}]
    )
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

    @tag subject: "deployment/FR-202/S2"
    test "a guest under another ffmpeg series installs nothing, and says so", %{tmp_dir: root} do
      {out, status} = converge(root, programs(root, "7.0.2"))

      assert status == 0, out
      assert out =~ ~r/TASK \[media_programs : Install ffmpeg\] \**\nskipping:/
      assert out =~ "NOTICE: ffmpeg 7.0.2 is installed by the host owner demo"
    end

    @tag subject: "deployment/FR-202/S2"
    test "a guest on a host with no ffmpeg names the owner to converge", %{tmp_dir: root} do
      vars = Map.put(programs(root, "6.1"), "lagrange_ffmpeg", Path.join(root, "absent"))
      {out, status} = converge(root, vars)

      assert status != 0, out
      assert out =~ "register media_programs in the host owner demo"
    end
  end
end
