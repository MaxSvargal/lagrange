defmodule LagrangeHost.LoopHostToolchainTest do
  @moduledoc "The loop host's toolchain installs the phx_new archive for the loop owner (`coding-loop/FR-1508`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @roles LagrangeHost.package_roles()
  @fixtures Path.expand("fixtures", __DIR__)
  @owner "{{ [lagrange_loop_owner.name] }}"

  defp yaml!(path), do: YamlElixir.read_from_file!(Path.join(@roles, path))

  defp loop_play(root) do
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)

    LagrangeHost.load(root)
    |> LagrangeHost.Playbook.derive(root, [], [@roles])
    |> Map.fetch!("site.yml")
    |> YamlElixir.read_from_string!()
    |> hd()
  end

  @tag scenario: "coding-loop/FR-1508/S1"
  test "S1: with no phx_new accounts set, the loop owner gets the archive", %{tmp_dir: root} do
    role = yaml!("loop_host/defaults/main.yml")["lagrange_toolchain_phx_new_accounts"]
    play = loop_play(root)["vars"]["lagrange_toolchain_phx_new_accounts"]

    assert role == @owner
    assert play == @owner

    phx_new = Enum.find(yaml!("toolchain/tasks/phx_new.yml"), &is_binary(&1["loop"]))
    assert phx_new["loop"] == "{{ lagrange_toolchain_phx_new_accounts }}"
  end
end
