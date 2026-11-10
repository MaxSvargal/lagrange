defmodule LagrangeHost.ReleaseEnvTaskTest do
  @moduledoc "A failed write of the release environment reports why, in a dry run too, without a secret."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tasks Path.expand("../priv/ansible/roles/platform/tasks/release_env.yml", __DIR__)
  @defaults Path.expand("../priv/ansible/roles/platform/defaults/main.yml", __DIR__)
  @host_context Path.expand("../priv/ansible/roles/host_context/defaults/main.yml", __DIR__)
  @pins Path.expand("../priv/ansible/tools.pin", __DIR__)

  test "the censored write is rescued under the play's check-mode ignore_errors", %{tmp_dir: _} do
    tasks = YamlElixir.read_from_file!(@tasks)

    assert %{"block" => [changes, _names, write], "rescue" => [render, conflict, why]} =
             Enum.find(tasks, &is_list(&1["block"]))

    assert template?(write)

    for censored <- [changes, write] do
      assert censored["no_log"] == true
      assert censored["ignore_errors"] == false
    end

    valueless = render["vars"]["lagrange_env_valueless"]
    assert render["ansible.builtin.assert"]["that"] =~ "template_vars=lagrange_env_valueless"

    for {name, value} <- valueless do
      assert name in ~w(lagrange_secret_values lagrange_env_existing)
      assert value =~ "dict(#{name} | zip_longest([], fillvalue=''))"
    end

    assert conflict["ignore_errors"] == false
    assert conflict["when"] =~ "RenameConflict"
    refute why["no_log"]
    assert why["ansible.builtin.fail"]["msg"] =~ "regex_search('^[A-Za-z]+(?=: )')"
  end

  defp template?(task), do: Map.has_key?(task, "ansible.builtin.template")

  describe "deployment/FR-206/S7" do
    @describetag scenario: "deployment/FR-206/S7"

    defp stub(root, name, body) do
      path = Path.join([root, "bin", name])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "#!/bin/sh\n" <> body)
      File.chmod!(path, 0o755)
    end

    defp listener(root, port, address, pid) do
      File.write!(
        Path.join(root, "ss-#{port}"),
        ~s(LISTEN 0 4096 #{address}:#{port} 0.0.0.0:* users:(("epmd",pid=#{pid},fd=3\)\)\n)
      )
    end

    defp converge(root, port) do
      stub(root, "ss", ~s(cat "#{root}/ss-${2##*:}" 2>/dev/null\n))

      stub(root, "kill", """
      echo "$*" >> #{root}/kills
      printf 'LISTEN 0 4096 127.0.0.1:4371 0.0.0.0:*\\n' > #{root}/ss-4371
      """)

      tasks =
        @tasks
        |> YamlElixir.read_from_file!()
        |> Enum.filter(&(to_string(&1["name"]) =~ ~r/epmd/))

      File.write!(
        Path.join(root, "play.yml"),
        JSON.encode!([
          %{
            hosts: "localhost",
            gather_facts: false,
            vars_files: [@host_context, @defaults],
            vars: %{
              "lagrange_release_name" => "shop",
              "lagrange_product_item" => %{"name" => "shop", "epmd_port" => port}
            },
            tasks: tasks
          }
        ])
      )

      [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

      LagrangeHost.LocalPlay.cmd(
        ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
          ["-c", "local", "play.yml"],
        cd: root,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"LAGRANGE_PRODUCT", nil},
          {"PATH", Path.join(root, "bin") <> ":" <> System.get_env("PATH")}
        ]
      )
    end

    @tag subject: "deployment/FR-206/S7"
    test "only the wide epmd of this product is killed", %{tmp_dir: root} do
      listener(root, 4369, "0.0.0.0", 111)
      listener(root, 4371, "0.0.0.0", 222)

      {out, status} = converge(root, 4371)

      assert status == 0, out
      assert File.read!(Path.join(root, "kills")) == "222\n"
    end

    @tag subject: "deployment/FR-206/S7"
    test "an epmd on loopback is left alone", %{tmp_dir: root} do
      listener(root, 4371, "127.0.0.1", 222)

      {out, status} = converge(root, 4371)

      assert status == 0, out
      refute File.exists?(Path.join(root, "kills"))
    end
  end
end
