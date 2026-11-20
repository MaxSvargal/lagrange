defmodule LagrangeHost.HostDeployHealthTest do
  @moduledoc """
  `deployment/FR-223`: a deploy reads the serving release's sandbox counts and firing
  alerts at the end of its window, against a stub of the release's answer.
  """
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
  @clean_journal ~s({"_SYSTEMD_UNIT": "demo@a.service", "PRIORITY": "6", "MESSAGE": "started"}\n)

  defp product(root) do
    write(root, "ops/host.exs", inspect(%{release: "demo", settle: 0}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    write(root, "ops/host/deploy.sh", "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(root, "ops/host/deploy.sh"), 0o755)
    git = &System.cmd("git", &1, cd: root, stderr_to_stdout: true)
    {_, 0} = git.(["init", "-b", "main", "-q"])
    {_, 0} = git.(~w(-c user.email=t@t -c user.name=t commit -q --allow-empty -m x))
    :ok
  end

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp host(answer) do
    fn _exe, [_target, command], _opts ->
      cond do
        command =~ "journalctl" -> {@clean_journal, 0}
        command =~ "host-health.sh" -> {answer, 0}
        true -> {"ok release demo abc\n", 0}
      end
    end
  end

  defp deploy(root, answer) do
    Mix.Task.reenable("host.deploy")
    deps = [runner: host(answer), state: root]
    File.cd!(root, fn -> Mix.Tasks.Host.Deploy.run([], deps) end)
  end

  defp refused(root, answer) do
    with_io(fn -> assert_raise Mix.Error, fn -> deploy(root, answer) end end)
  end

  defp answer(failed, starting, alerts) do
    sandboxes = if failed, do: %{failed: failed, stuck: starting}
    JSON.encode!(%{sandboxes: sandboxes, alerts: alerts}) <> "\n"
  end

  @tag scenario: "deployment/FR-223/S1"
  test "a record failed by the host exits 3, naming it and the command that lists it",
       %{tmp_dir: root} do
    product(root)

    {error, out} = refused(root, "Running rpc\n" <> answer(1, 0, []))

    assert error.mix == 3
    assert out =~ "fail sandboxes:failed 1 sandbox record failed by a host cause"
    assert out =~ ~r/next: ssh max@10\.0\.0\.1 .*host-health\.sh failed/
    assert out =~ "warn redeploy deploy at most once more before mix host.rollback"
  end

  @tag scenario: "deployment/FR-223/S2"
  test "a record starting past its hold exits 3, naming it", %{tmp_dir: root} do
    product(root)

    {error, out} = refused(root, answer(0, 1, []))

    assert error.mix == 3
    assert out =~ "fail sandboxes:starting 1 sandbox record starting past the start's hold"
    assert out =~ ~r/next: ssh max@10\.0\.0\.1 .*host-health\.sh starting/
  end

  @tag scenario: "deployment/FR-223/S3"
  test "a firing alert exits 3, naming the alert", %{tmp_dir: root} do
    product(root)

    {error, out} = refused(root, answer(0, 0, ["site.down: demo.example"]))

    assert error.mix == 3
    assert out =~ "fail alerts 1 firing: site.down: demo.example"
    assert out =~ ~r/next: ssh max@10\.0\.0\.1 .*host-health\.sh alerts/
  end

  @tag scenario: "deployment/FR-223/S4"
  test "no host-cause failure and no alert exits 0", %{tmp_dir: root} do
    product(root)

    out = capture_io(fn -> assert :ok = deploy(root, answer(0, 0, [])) end)

    assert out =~ "ok sandboxes no record failed by a host cause or starting past the hold"
    assert out =~ "ok alerts none firing"
  end

  @tag subject: "LagrangeHost.Health.items/2"
  test "a release without the hosting extension reports the sandbox counts as not read",
       %{tmp_dir: root} do
    product(root)

    out = capture_io(fn -> assert :ok = deploy(root, answer(nil, nil, [])) end)

    assert out =~ "warn sandboxes not read: the serving release runs no hosting extension"
    assert out =~ "ok alerts none firing"
  end

  @tag subject: "LagrangeHost.Health.items/2"
  test "a release that gives no answer fails the deploy after its cutover", %{tmp_dir: root} do
    product(root)

    {error, out} = refused(root, "nodedown\n")

    assert error.mix == 3
    assert out =~ "fail health the serving release gave no answer: nodedown"
  end
end
