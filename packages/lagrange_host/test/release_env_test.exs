defmodule LagrangeHost.ReleaseEnvTest do
  @moduledoc "`deployment/FR-279`: each extension contributes its release environment lines."
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @roles LagrangeHost.package_roles()
  @packages Path.expand("../..", __DIR__)
  @stamp "/var/lib/garage/.provisioned"

  # A product's values on its host.
  @vars %{
    "lagrange_product" => "shop",
    "lagrange_release_name" => "shop",
    "lagrange_phx_host_default" => "shop.example",
    "lagrange_env_existing" => %{},
    "lagrange_env_renames" => [],
    "lagrange_secret_values" => %{"PLATFORM_DB_PASSWORD" => "pw/1"},
    "lagrange_default_slot_table" => %{
      "a" => %{"port_base" => 4000, "epmd_port" => 4370},
      "b" => %{"port_base" => 4100, "epmd_port" => 4470}
    },
    "lagrange_pgb_socket_dir" => "/run/shop-db",
    "lagrange_pgb_port" => 6432,
    "lagrange_provisioner_role" => "lagrange_provisioner",
    "lagrange_gateway_socket" => "/run/user/1001/ex-sandbox/gateway.sock",
    "lagrange_mise_data" => "/opt/shop/mise",
    "lagrange_erlang_version" => "28.1",
    "lagrange_elixir_version" => "1.19.1-otp-28",
    "lagrange_node_version" => "22.20.0",
    "lagrange_pg_version" => 16,
    "lagrange_tenant_pg_port" => 5433,
    "lagrange_images" => [
      %{"root" => "/var/lib/shop/tenants"},
      %{"root" => "/var/lib/shop/builds"},
      %{"root" => "/var/lib/shop/snapshots"}
    ],
    "lagrange_objects_stamp" => @stamp,
    "lagrange_objects_endpoint" => "http://127.0.0.1:9000",
    "lagrange_objects_bucket" => "shop",
    "lagrange_objects_region" => "garage",
    "lagrange_env_stamps" => %{"results" => [%{"item" => @stamp, "stat" => %{"exists" => true}}]},
    "lagrange_edge_roles_path" => [
      @roles,
      Path.join(@packages, "lagrange_hosting/priv/ansible/roles"),
      Path.join(@packages, "lagrange_storage/priv/ansible/roles")
    ],
    "lagrange_release_env_fragments" => [
      %{"package" => "lagrange_host", "path" => "release_env/kernel.env.j2"},
      %{"package" => "lagrange_hosting", "path" => "release_env/hosting.env.j2"},
      %{"package" => "lagrange_storage", "path" => "release_env/storage.env.j2"}
    ]
  }

  defp ansible_core do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    version
  end

  defp render(dir, vars) do
    env_file = Path.join(dir, "product.env")
    File.write!(Path.join(dir, "vars.json"), JSON.encode!(vars))

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      vars_files: [vars.json]
      vars:
        lagrange_env_current_release: #{dir}/current
      tasks:
        - ansible.builtin.include_role:
            name: platform
            tasks_from: env_release.yml
            public: true
        - ansible.builtin.template:
            src: #{@roles}/platform/templates/release.env.j2
            dest: #{env_file}
    """)

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{ansible_core()} ansible-playbook -i localhost, -c local play.yml),
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", @roles}
        ]
      )

    assert status == 0 and out =~ "failed=0", out
    env_file |> File.read!() |> String.split("\n", trim: true)
  end

  defp values(lines, name),
    do: for(line <- lines, [^name, value] <- [String.split(line, "=", parts: 2)], do: value)

  @tag scenario: "deployment/FR-279/S1"
  test "a product without its own template gets the framework's lines", %{tmp_dir: dir} do
    lines = render(dir, Map.put(@vars, "lagrange_release_env_template", ""))

    assert values(lines, "DATABASE_URL") == [
             "ecto://shop_app:pw%2F1@127.0.0.1:5432/shop_prod"
           ]

    assert values(lines, "LAGRANGE_TENANT_DB_HOST") == ["/run/shop-db"]

    assert values(lines, "LAGRANGE_SANDBOX_GATEWAY_SOCKET") == [
             "/run/user/1001/ex-sandbox/gateway.sock"
           ]

    assert values(lines, "LAGRANGE_STORAGE_ROOT") == ["/var/lib/shop/tenants"]
    assert values(lines, "LAGRANGE_OBJECTS_ENDPOINT") == ["http://127.0.0.1:9000"]
    assert values(lines, "LAGRANGE_PLATFORM_UPSTREAM") == [~s|"127.0.0.1:4000 127.0.0.1:4100"|]
    assert values(lines, "PORT") == ["4000"]
  end

  @tag scenario: "deployment/FR-279/S2"
  test "the product's line for a name wins and is written once", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "env.j2"), "POOL_SIZE=20\nPRODUCT_ONLY=1\n")
    lines = render(dir, Map.put(@vars, "lagrange_release_env_template", Path.join(dir, "env.j2")))

    assert values(lines, "POOL_SIZE") == ["20"]
    assert values(lines, "PRODUCT_ONLY") == ["1"]
    assert length(values(lines, "DATABASE_URL")) == 1
  end

  @tag scenario: "deployment/FR-2234/S2"
  test "an instance's kernel lines name its own slots' ports", %{tmp_dir: dir} do
    slots = %{"a" => %{"port_base" => 4600}, "b" => %{"port_base" => 4700}}

    lines =
      render(
        dir,
        Map.merge(@vars, %{
          "lagrange_release_env_template" => "",
          "lagrange_prewarm_dir" => "/opt/shop/prewarm",
          "lagrange_slot_table" => slots
        })
      )

    assert values(lines, "LAGRANGE_PLATFORM_UPSTREAM") == [~s|"127.0.0.1:4600 127.0.0.1:4700"|]
    assert values(lines, "PORT") == ["4600"]
    assert values(lines, "ADMIN_PORT") == ["4605"]
  end
end
