defmodule LagrangeHost.HostDeployLessonsTest do
  @moduledoc "`verification/FR-1014`: a deploy's outcome reaches the lessons journal."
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
  @healthy JSON.encode!(%{sandboxes: %{failed: 0, stuck: 0}, alerts: []}) <> "\n"

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "product")
    write(root, "ops/host.exs", inspect(%{release: "demo", settle: 0}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    write(root, "ops/host/deploy.sh", "#!/bin/sh\nexit 0\n")
    write(root, "openspec/lessons.tsv", "")
    File.chmod!(Path.join(root, "ops/host/deploy.sh"), 0o755)
    git = &System.cmd("git", &1, cd: root, stderr_to_stdout: true)
    {_, 0} = git.(["init", "-b", "main", "-q"])
    {_, 0} = git.(["add", "."])
    {_, 0} = git.(~w(-c user.email=t@t -c user.name=t commit -q -m x))
    cache = Path.join(dir, "cache")
    %{root: root, cache: cache, journal: Gatehouse.Lessons.journal(root, dir: cache)}
  end

  @tag subject: "verification/FR-1014/S1"
  test "a degraded deploy appends one host row naming degraded", ctx do
    line = ~s({"_SYSTEMD_UNIT": "demo@a.service", "PRIORITY": "3", "MESSAGE": "boom"}\n)

    {error, _out} =
      with_io(fn -> assert_raise Mix.Error, fn -> deploy(ctx, line) end end)

    assert error.mix == 3

    assert [%{source: "host", signature: "deploy: degraded demo@a.service", status: "open"}] =
             Gatehouse.Lessons.read(ctx.journal)

    assert File.read!(Gatehouse.Lessons.ledger(ctx.root)) == ""
  end

  @tag subject: "verification/FR-1014/S2"
  test "a good deploy appends nothing", ctx do
    line = ~s({"_SYSTEMD_UNIT": "demo@a.service", "PRIORITY": "6", "MESSAGE": "started"}\n)

    capture_io(fn -> assert deploy(ctx, line) == :ok end)

    refute File.exists?(ctx.journal)
  end

  defp deploy(ctx, journal) do
    Mix.Task.reenable("host.deploy")

    runner = fn _exe, [_target, command], _opts ->
      cond do
        command =~ "journalctl" -> {journal, 0}
        command =~ "host-health.sh" -> {@healthy, 0}
        true -> {"ok release demo abc\n", 0}
      end
    end

    deps = [runner: runner, state: ctx.root, lessons: [dir: ctx.cache, env: %{}]]
    File.cd!(ctx.root, fn -> Mix.Tasks.Host.Deploy.run([], deps) end)
  end

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end
end
