defmodule LagrangeHost.InstanceAdoptionTest do
  @moduledoc "`deployment/FR-2215`: an instance converge never puts an empty database behind kept secrets."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @role Path.join(LagrangeHost.package_roles(), "databases")

  defp converge(dir, databases) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "psql"), """
    #!/bin/sh
    echo "$*" >>#{psql_log(dir)}
    case "$*" in
      *pg_database*) printf '%s\\n' #{Enum.join(["postgres" | databases], " ")} ;;
    esac
    """)

    File.chmod!(Path.join(bin, "psql"), 0o755)

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      vars_files:
        - #{@role}/defaults/main.yml
      tasks:
        - ansible.builtin.import_tasks: #{@role}/tasks/preflight.yml
        - name: The platform database
          ansible.builtin.command:
            argv: [psql, -c, "CREATE DATABASE {{ lagrange_product }}_prod"]
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    vars =
      JSON.encode!(%{
        lagrange_product: "axonnstage",
        lagrange_instance_release: "axonn",
        lagrange_host_rows: [],
        lagrange_db_instance_env: env_file(dir),
        ansible_become: false
      })

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local -e) ++
        [vars, "play.yml"],
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp env_file(dir), do: Path.join(dir, "axonnstage.env")
  defp psql_log(dir), do: Path.join(dir, "psql.log")

  defp psql_calls(dir),
    do: if(File.exists?(psql_log(dir)), do: File.read!(psql_log(dir)), else: "")

  @tag scenario: "deployment/FR-2215/S1"
  test "an adopted env file without its database stops before any database is created", %{
    tmp_dir: dir
  } do
    File.write!(env_file(dir), "SECRET_KEY_BASE=kept\n")

    {output, status} = converge(dir, ["axonn_prod", "axonn_staging"])

    refute status == 0, output
    assert output =~ "axonnstage_prod"
    assert output =~ "psql -l"
    refute psql_calls(dir) =~ "CREATE DATABASE"
    assert File.read!(env_file(dir)) == "SECRET_KEY_BASE=kept\n"
  end

  @tag scenario: "deployment/FR-2215/S2"
  test "an adopted instance whose database carries its name converges", %{tmp_dir: dir} do
    File.write!(env_file(dir), "SECRET_KEY_BASE=kept\n")

    {output, status} = converge(dir, ["axonn_prod", "axonnstage_prod"])

    assert status == 0, output
    refute psql_calls(dir) =~ "DROP"
    assert File.read!(env_file(dir)) == "SECRET_KEY_BASE=kept\n"
  end

  @tag scenario: "deployment/FR-2215/S3"
  test "a new instance with no env file and no database goes on to create it", %{tmp_dir: dir} do
    {output, status} = converge(dir, ["axonn_prod"])

    assert status == 0, output
    assert psql_calls(dir) =~ "CREATE DATABASE axonnstage_prod"
  end
end
