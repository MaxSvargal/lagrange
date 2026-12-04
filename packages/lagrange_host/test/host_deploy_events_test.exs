defmodule LagrangeHost.HostDeployEventsTest do
  @moduledoc "`observability/FR-041`: `mix host.deploy` records its start and its end with the outcome."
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
  @quiet ~s({"_SYSTEMD_UNIT": "demo@a.service", "PRIORITY": "6", "MESSAGE": "started"}\n)

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "product")
    write(root, "ops/host.exs", inspect(%{release: "demo", settle: 0}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    write(root, "openspec/lessons.tsv", "")
    git = &System.cmd("git", &1, cd: root, stderr_to_stdout: true)
    {_, 0} = git.(["init", "-b", "main", "-q"])
    {_, 0} = git.(["add", "."])
    {_, 0} = git.(~w(-c user.email=t@t -c user.name=t commit -q -m x))
    {sha, 0} = git.(~w(rev-parse HEAD))
    %{root: root, cache: Path.join(dir, "cache"), sha: String.trim(sha)}
  end

  @tag scenario: "observability/FR-041/S2"
  test "a failed deploy records its end", ctx do
    script(ctx.root, "exit 4")

    capture_io(fn -> assert_raise Mix.Error, fn -> deploy(ctx) end end)

    sha = ctx.sha

    assert [
             %{"data" => %{"phase" => "start", "target" => "box", "sha" => ^sha}},
             %{"data" => %{"phase" => "end", "target" => "box", "outcome" => "failed"}}
           ] = deploy_runs(ctx.root)
  end

  test "a deploy that succeeds ends ok", ctx do
    script(ctx.root, "exit 0")

    capture_io(fn -> assert deploy(ctx) == :ok end)

    assert [
             %{"data" => %{"phase" => "start"}},
             %{"data" => %{"phase" => "end", "outcome" => "ok"}}
           ] =
             deploy_runs(ctx.root)
  end

  defp deploy_runs(root), do: Gatehouse.Events.read(root, with_test: true, kind: "deploy_run")

  defp script(root, body) do
    write(root, "ops/host/deploy.sh", "#!/bin/sh\n#{body}\n")
    File.chmod!(Path.join(root, "ops/host/deploy.sh"), 0o755)
  end

  defp deploy(ctx) do
    Mix.Task.reenable("host.deploy")

    runner = fn _exe, [_target, command], _opts ->
      cond do
        command =~ "journalctl" -> {@quiet, 0}
        command =~ "host-health.sh" -> {@healthy, 0}
        true -> {"ok release demo abc\n", 0}
      end
    end

    deps = [runner: runner, state: ctx.root, lessons: [dir: ctx.cache, env: %{}]]
    File.cd!(ctx.root, fn -> Mix.Tasks.Host.Deploy.run(["--allow-unmerged"], deps) end)
  end

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end
end
