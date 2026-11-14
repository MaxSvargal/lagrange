defmodule Lagrange.Hosting.GatewayAccountDefaultTest do
  @moduledoc "`deployment/FR-278`: the gateway account is named from the product unless the inventory names it."
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @defaults Path.expand("../../../priv/ansible/roles/gateway/defaults/main.yml", __DIR__)
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp account(dir, vars) do
    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars_files: [@defaults],
          vars: Map.merge(%{"lagrange_product" => "shop"}, vars),
          tasks: [
            %{
              "ansible.builtin.debug" => %{
                "msg" => "GW {{ lagrange_gateway_account }} {{ lagrange_gateway_home }}"
              }
            }
          ]
        }
      ])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
          ["-c", "local", "play.yml"],
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"LAGRANGE_PRODUCT", nil}
        ]
      )

    assert status == 0, out
    out
  end

  @tag scenario: "deployment/FR-278/S1"
  test "accounts without a gateway entry name it after the product", %{tmp_dir: dir} do
    out = account(dir, %{"lagrange_accounts" => %{"serve" => %{"name" => "shop"}}})
    assert out =~ "GW shop-gw /var/lib/shop-gw"
  end

  @tag scenario: "deployment/FR-278/S2"
  test "a gateway entry in the accounts wins", %{tmp_dir: dir} do
    gateway = %{"name" => "edge", "home" => "/srv/edge"}
    out = account(dir, %{"lagrange_accounts" => %{"gateway" => gateway}})
    assert out =~ "GW edge /srv/edge"
  end
end
