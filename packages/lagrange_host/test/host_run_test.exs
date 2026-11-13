defmodule LagrangeHost.HostRunTest do
  @moduledoc "Host commands and log units the roles manifests declare (`deployment/FR-275`, `FR-276/S1`)."
  # Sync: cwd -- the host tasks read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @inventory """
  all:
    hosts:
      box:
        ansible_host: 10.0.0.1
        ansible_user: max
    children:
      platform:
        hosts:
          box:
  """

  @switch "/opt/demo/build/deps/lagrange/packages/lagrange_widget/priv/bin/switch.sh"

  setup %{tmp_dir: root} do
    write(root, "ops/host.exs", inspect(%{release: "demo", settle: 0}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)

    extension =
      package(root, "lagrange_widget", """
      %{
        extension: "Widget.Extension",
        deploy: [commands: %{"gateway" => "priv/bin/switch.sh"}],
        vars: %{"lagrange_descriptor_units" => ["widget.service"]}
      }
      """)

    {:ok, dirs: [LagrangeHost.package_roles(), extension]}
  end

  describe "deployment/FR-275" do
    @tag scenario: "deployment/FR-275/S1"
    test "a declared command runs on the host as root with the product named",
         %{tmp_dir: root, dirs: dirs} do
      generate(root, dirs, [Widget.Extension])
      line = "sudo -n env LAGRANGE_PRODUCT=demo #{@switch}"

      assert run(root, Mix.Tasks.Host.Run, ["gateway", "--dry-run"]) =~ line
      assert run(root, Mix.Tasks.Host.Gateway, ["--dry-run"]) =~ line
    end

    @tag scenario: "deployment/FR-275/S2"
    test "an unknown command names the declared ones and connects nowhere",
         %{tmp_dir: root, dirs: dirs} do
      generate(root, dirs, [Widget.Extension])

      assert_raise Mix.Error, ~r/no roles manifest declares nope; declared: gateway/, fn ->
        run(root, Mix.Tasks.Host.Run, ["nope"])
      end
    end

    @tag scenario: "deployment/FR-275/S2"
    test "a command two manifests declare is refused", %{tmp_dir: root, dirs: dirs} do
      other =
        package(root, "lagrange_tool", ~s|%{deploy: [commands: %{"gateway" => "x.sh"}]}|)

      assert_raise ArgumentError, ~r/two roles manifests declare the host command gateway/, fn ->
        generate(root, dirs ++ [other], [Widget.Extension])
      end
    end
  end

  @tag scenario: "deployment/FR-276/S1"
  test "the log window reads the units the registered manifests declare",
       %{tmp_dir: root, dirs: dirs} do
    config = LagrangeHost.load(root)

    generate(root, dirs, [Widget.Extension])
    assert LagrangeHost.Logs.units(config, root) == ["demo*", "widget.service"]

    generate(root, dirs, [])
    assert LagrangeHost.Logs.units(config, root) == ["demo*"]
  end

  defp generate(root, dirs, registered) do
    config = LagrangeHost.load(root)

    LagrangeHost.Playbook.write(
      LagrangeHost.Playbook.dir(config, root),
      LagrangeHost.Playbook.derive(config, root, registered, dirs)
    )
  end

  defp package(root, name, manifest) do
    dir = Path.join([root, "packages", name, "priv/ansible/roles"])
    write(dir, "roles.exs", manifest)
    dir
  end

  defp run(root, module, argv) do
    Mix.Task.reenable(Mix.Task.task_name(module))
    capture_io(fn -> File.cd!(root, fn -> module.run(argv, []) end) end)
  end

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end
end
