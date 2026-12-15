# protects: deployment/FR-9344 every pool user lingers and gets a rootless engine of its own, so a turn as that user finds its docker socket and its test database
defmodule LagrangeHost.LoopHostPoolEnginesTest do
  @moduledoc """
  On 178 on 2026-12-15 the pool users dev1bel, dev2bel and dev3bel had no
  lingering, no subordinate ids and no engine: a turn as one of them set
  `DOCKER_HOST=unix:///run/user/UID/docker.sock`, found no socket, and 51 coder
  turns of 2026-12-13 to 15 ended with no edit because the test database
  could not start.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @roles Path.join(LagrangeHost.priv(), "ansible/roles")
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp yaml!(path), do: YamlElixir.read_from_file!(Path.join(@roles, path))

  describe "deployment/FR-9344/S2" do
    @describetag scenario: "deployment/FR-9344/S2"

    @tag :local_play
    test "the loop owner and each pool user linger", %{tmp_dir: dir} do
      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)
      log = Path.join(dir, "loginctl.log")
      File.write!(Path.join(bin, "loginctl"), "#!/bin/sh\necho \"$@\" >> #{log}\n")
      File.chmod!(Path.join(bin, "loginctl"), 0o755)

      File.write!(
        Path.join(dir, "play.yml"),
        JSON.encode!([
          %{
            hosts: "localhost",
            gather_facts: false,
            vars: %{
              "lagrange_loop_owner" => %{"name" => "gate-#{System.unique_integer([:positive])}"},
              "lagrange_loop_pool_users" => ["dev1x", "dev2x"]
            },
            tasks: [
              %{
                "ansible.builtin.include_role" => %{
                  "name" => "loop_host",
                  "tasks_from" => "linger.yml"
                }
              }
            ]
          }
        ])
      )

      [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

      {out, 0} =
        LagrangeHost.LocalPlay.cmd(
          ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
          cd: dir,
          stderr_to_stdout: true,
          env: [
            {"ANSIBLE_NOCOLOR", "1"},
            {"PYTHONDONTWRITEBYTECODE", "1"},
            {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
            {"PATH", bin <> ":" <> System.get_env("PATH")}
          ]
        )

      calls = log |> File.read!() |> String.split("\n", trim: true)

      assert ["enable-linger gate-" <> _, "enable-linger dev1x", "enable-linger dev2x"] = calls,
             out
    end

    test "group.yml lingers through linger.yml" do
      assert Enum.any?(
               yaml!("loop_host/tasks/group.yml"),
               &(&1["ansible.builtin.import_tasks"] == "linger.yml")
             )
    end
  end

  describe "deployment/FR-9344/S3" do
    @describetag scenario: "deployment/FR-9344/S3"

    # Plain ExUnit: the engine's setup needs root and systemd, so the play's shape is read.
    test "each pool user gets the engine setup, before the loop owner's" do
      includes =
        for task <- yaml!("loop_host/tasks/docker.yml"),
            get_in(task, ["ansible.builtin.include_tasks", "file"]) == "docker_account.yml",
            do: task["loop"]

      assert includes == [
               "{{ lagrange_loop_pool_users | default([]) }}",
               "{{ [lagrange_loop_owner] }}"
             ]

      [name | _] = yaml!("loop_host/tasks/docker_account.yml")
      assert name["ansible.builtin.set_fact"]["lagrange_acct_name"] =~ "is mapping"
    end
  end
end
