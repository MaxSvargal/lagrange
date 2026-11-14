defmodule Lagrange.Hosting.TenantConnectionBudgetTest do
  @moduledoc "`deployment/FR-271`: the tenant connection budget covers the sandbox ceiling."
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @roles Path.expand("../../../priv/ansible/roles", __DIR__)
  @role Path.join(@roles, "sandbox_databases")
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  @budget %{
    "lagrange_tenant_pool_port" => 5433,
    "lagrange_pgb_max_db_connections" => 90,
    "lagrange_tenant_max_connections" => 180,
    "lagrange_tenant_reserved_connections" => 10,
    "lagrange_sandbox_ceiling" => 64
  }

  defp preflight(dir, vars) do
    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: Map.merge(%{"lagrange_product" => "shop"}, vars),
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "sandbox_databases",
                "tasks_from" => "preflight"
              }
            }
          ]
        }
      ])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
        ["-c", "local", "--check", "play.yml"],
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", Enum.join([@roles, LagrangeHost.package_roles()], ":")},
        {"LAGRANGE_PRODUCT", nil}
      ]
    )
  end

  @tag scenario: "deployment/FR-271/S1"
  test "a pool the sandbox ceiling can overrun stops the converge, naming what fits",
       %{tmp_dir: dir} do
    {out, status} = preflight(dir, Map.put(@budget, "lagrange_pgb_sandbox_pool_size", 5))

    assert status != 0, out

    assert out =~
             "64 sandboxes x pool_size 5 + 10 reserved exceeds the tenants cluster's " <>
               "max_connections 180; the largest pool_size that fits is 2"
  end

  @tag scenario: "deployment/FR-271/S2"
  test "the default pool fits the budget", %{tmp_dir: dir} do
    {out, status} = preflight(dir, @budget)
    assert status == 0, out
  end

  @tag scenario: "deployment/FR-271/S2"
  test "each sandbox database gets the pool the budget counts", %{tmp_dir: dir} do
    dest = Path.join(dir, "pgbouncer.ini")

    vars =
      Map.merge(@budget, %{
        "lagrange_product" => "shop",
        "lagrange_wireguard_enabled" => false,
        "lagrange_pgb_max_client_conn" => 1000,
        "lagrange_pgb_default_pool_size" => 20
      })

    {out, 0} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [
          Path.join(@role, "templates/pgbouncer.ini.j2"),
          dest,
          "@" <> Path.join(@role, "defaults/main.yml"),
          JSON.encode!(vars)
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert File.read!(dest) =~ "* = host=127.0.0.1 port=5433 pool_size=2\n", out
  end
end
