# protects: deployment/FR-2206 the host inventory's egress proxy reaches every command run under the
# pinned toolchain, the loop's agent turns included, through the one mise config, and a host
# without it gets no proxy line
# guards: toolchain templates/mise.toml.j2 defaults/main.yml
defmodule LagrangeHost.ToolchainEgressProxyTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @toolchain Path.join(LagrangeHost.package_roles(), "toolchain")

  defp render(dir, vars) do
    dest = Path.join(dir, "mise-#{System.unique_integer([:positive])}.toml")

    {out, status} =
      System.cmd(
        Path.join(LagrangeHost.priv(), "bin/render.sh"),
        [
          Path.join(@toolchain, "templates/mise.toml.j2"),
          dest,
          "@" <> Path.join(@toolchain, "defaults/main.yml"),
          JSON.encode!(
            Map.merge(
              %{
                "lagrange_toolchain_tools" => ["erlang"],
                "lagrange_toolchain_pins" => %{"erlang" => "27.3"}
              },
              vars
            )
          )
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  # The `[env]` table's keys and values, as mise reads them.
  defp env(toml) do
    toml
    |> String.split("[env]", parts: 2)
    |> List.last()
    |> String.split("\n")
    |> Enum.flat_map(fn line ->
      case Regex.run(~r/^([A-Z_]+) = "(.*)"$/, line) do
        [_, key, value] -> [{key, value}]
        nil -> []
      end
    end)
    |> Map.new()
  end

  @tag scenario: "deployment/FR-2206/S1"
  test "the inventory's proxy is the turn environment's, with the local no-proxy list", %{
    tmp_dir: dir
  } do
    env = env(render(dir, %{"lagrange_loop_egress_proxy" => "http://127.0.0.1:7897"}))

    assert env["HTTPS_PROXY"] == "http://127.0.0.1:7897"
    assert env["HTTP_PROXY"] == "http://127.0.0.1:7897"
    assert env["NO_PROXY"] == "localhost,127.0.0.1,::1"

    named =
      env(
        render(dir, %{
          "lagrange_loop_egress_proxy" => "http://proxy.internal:3128",
          "lagrange_loop_no_proxy" => "localhost,10.0.0.0/8"
        })
      )

    assert named["NO_PROXY"] == "localhost,10.0.0.0/8"
  end

  @tag scenario: "deployment/FR-2206/S2"
  test "a host without the variable gets no proxy line", %{tmp_dir: dir} do
    toml = render(dir, %{})

    refute toml =~ ~r/PROXY/i
    assert env(toml)["KERL_BUILD_DOCS"] == "no"
  end
end
