defmodule LagrangeHost.HostDeployStepsTest do
  @moduledoc "The deploy steps the roles manifests declare, in playbook order (`deployment/FR-273`)."
  # Sync: cwd -- the host tasks read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-273/S1"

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

  @build "/opt/demo/build/"

  setup %{tmp_dir: root} do
    write(root, "ops/host.exs", inspect(%{release: "demo", settle: 0}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    write(root, "ops/ansible/roles/roles.exs", ~s|%{deploy: [before_cutover: ["ops/own.sh"]]}|)

    extension =
      package(root, "lagrange_widget", """
      %{extension: "Widget.Extension", deploy: [before_cutover: ["priv/bin/up.sh"]]}
      """)

    library = package(root, "lagrange_tool", ~s|%{deploy: [before_cutover: ["priv/bin/t.sh"]]}|)
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)

    {_, 0} =
      System.cmd("git", ~w(-c user.email=t@t -c user.name=t commit -q --allow-empty -m x),
        cd: root
      )

    {:ok, dirs: [LagrangeHost.package_roles(), extension, library]}
  end

  test "a registered extension's step comes after the kernel's, then libraries', then the product's",
       %{tmp_dir: root, dirs: dirs} do
    generate(root, dirs, [Widget.Extension])

    assert LagrangeHost.Playbook.steps(LagrangeHost.load(root), root) == [
             "before_cutover #{@build}deps/lagrange/packages/lagrange_widget/priv/bin/up.sh",
             "before_cutover #{@build}deps/lagrange/packages/lagrange_tool/priv/bin/t.sh",
             "before_cutover #{@build}ops/own.sh"
           ]
  end

  test "an extension the product does not register declares no step", %{tmp_dir: root, dirs: dirs} do
    generate(root, dirs, [])
    steps = LagrangeHost.Playbook.steps(LagrangeHost.load(root), root)
    refute Enum.any?(steps, &(&1 =~ "lagrange_widget"))
    assert "before_cutover #{@build}ops/own.sh" in steps
  end

  test "host.deploy and host.rollback pass the steps to the host", %{tmp_dir: root, dirs: dirs} do
    generate(root, dirs, [Widget.Extension])
    up = "before_cutover #{@build}deps/lagrange/packages/lagrange_widget/priv/bin/up.sh"

    for task <- [Mix.Tasks.Host.Deploy, Mix.Tasks.Host.Rollback] do
      out = run(root, task, ["--dry-run", "--json"])
      lines = out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      commands = for %{"item" => "command", "detail" => detail} <- lines, do: detail
      assert Enum.any?(commands, &(&1 =~ "LAGRANGE_DEPLOY_STEPS=" and &1 =~ up)), out
    end
  end

  test "a playbook generated before any step passes none", %{tmp_dir: root} do
    refute run(root, Mix.Tasks.Host.Rollback, ["--dry-run"]) =~ "LAGRANGE_DEPLOY_STEPS"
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
