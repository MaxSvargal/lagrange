# protects: the loop_host Molecule scenario pins node, because its agent CLI task runs npm as the owner and the scenario's host holds no npm otherwise; the site_cohost drift assertion prints its findings as JSON text, not as a list the assert module refuses
defmodule LagrangeHost.LoopHostScenarioToolchainTest do
  use ExUnit.Case, async: true

  @molecule Path.join(LagrangeHost.priv(), "ansible/molecule")
  @site_verify Path.expand("fixtures/site_cohost/molecule/site_cohost/verify.yml", __DIR__)

  test "the loop_host scenario pins node next to uv" do
    {:ok, vars} = YamlElixir.read_from_file(Path.join(@molecule, "loop_host/loop.yml"))
    assert %{"uv" => _, "node" => node} = vars["lagrange_toolchain_pins"]
    assert node =~ ~r/^\d+\.\d+\.\d+$/
  end

  test "the agent CLI task of the loop_host role runs npm, which the pinned node supplies" do
    tasks = File.read!(Path.join(LagrangeHost.package_roles(), "loop_host/tasks/account.yml"))
    assert tasks =~ ~r/- npm\n\s+- install/
  end

  test "the loop_host prepare leaves the names the pinned node installs to the toolchain role" do
    {:ok, [play]} = YamlElixir.read_from_file(Path.join(@molecule, "loop_host/prepare.yml"))

    placed =
      for task <- play["tasks"],
          {_module, %{"dest" => dest}} <- task,
          Path.dirname(dest) == "/usr/local/bin",
          Path.basename(dest) in ~w(node npm npx corepack),
          do: dest

    assert placed == []
  end

  test "the site_cohost drift assertion renders its findings as text" do
    verify = File.read!(@site_verify)
    assert verify =~ ~s(fail_msg: "{{ lagrange_verify_drift.findings | to_json }}")
  end
end
