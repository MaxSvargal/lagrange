defmodule LagrangeHost.HostWithoutScriptsTest do
  @moduledoc "A product with no `ops/host` runs the framework's scripts (`deployment/FR-267/S1`)."
  # Sync: cwd -- the host tasks read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag :tmp_dir
  @moduletag scenario: "deployment/FR-267/S1"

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

  setup %{tmp_dir: root} do
    write(root, "ops/host.exs", inspect(%{release: "demo", settle: 0}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    {_, 0} = System.cmd("git", ["init", "-q"], cd: root)

    {_, 0} =
      System.cmd(
        "git",
        ~w(-c user.email=t@t -c user.name=t commit -q --allow-empty -m x),
        cd: root
      )

    refute File.exists?(Path.join(root, "ops/host"))
    :ok
  end

  test "deploy, gateway and rollback name the framework's scripts on the host", %{tmp_dir: root} do
    bin = "/opt/demo/build/deps/lagrange/packages/lagrange_host/priv/bin/"
    deploy = run(root, Mix.Tasks.Host.Deploy, ["--dry-run"])

    assert deploy =~ Path.join(LagrangeHost.priv(), "bin/deploy.sh") <> " --push max@10.0.0.1"
    assert deploy =~ "LAGRANGE_PRODUCT=demo #{bin}deploy.sh --host"
    assert run(root, Mix.Tasks.Host.Gateway, ["--dry-run"]) =~ "LAGRANGE_PRODUCT=demo #{bin}"
    assert run(root, Mix.Tasks.Host.Rollback, ["--dry-run"]) =~ "#{bin}deploy.sh --rollback"
  end

  test "graders runs the framework's graders.sh for the product", %{tmp_dir: root} do
    test = self()

    runner = fn exe, args, opts ->
      send(test, {:ran, exe, args, opts[:env]})
      {"", 0}
    end

    run(root, Mix.Tasks.Host.Graders, ["--only", "slow"], runner: runner)

    assert_received {:ran, exe, ["--push", "max@10.0.0.1", "--only", "slow"], env}
    assert exe == Path.join(LagrangeHost.priv(), "bin/graders.sh")
    assert {"LAGRANGE_PRODUCT", "demo"} in env
    assert File.regular?(exe)
  end

  defp run(root, module, argv, deps \\ []) do
    Mix.Task.reenable(Mix.Task.task_name(module))
    capture_io(fn -> File.cd!(root, fn -> module.run(argv, deps) end) end)
  end

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end
end
