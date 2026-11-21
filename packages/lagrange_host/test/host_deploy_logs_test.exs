defmodule LagrangeHost.HostDeployLogsTest do
  @moduledoc "`deployment/FR-221`: a deploy reads the host's journal before it reports success."
  # Sync: cwd -- the host tasks read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures/journal", __DIR__)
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

  defp product(root) do
    write(root, "ops/host.exs", inspect(%{release: "demo", settle: 0}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    write(root, "ops/host/deploy.sh", "#!/bin/sh\ntouch \"$(dirname \"$0\")/deployed\"\n")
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

  defp host(journal) do
    fn _exe, [_target, command], _opts ->
      cond do
        command =~ "journalctl" -> {File.read!(Path.join(@fixtures, journal)), 0}
        command =~ "host-health.sh" -> {~s({"sandboxes":{"failed":0,"stuck":0},"alerts":[]}\n), 0}
        true -> {"ok release demo abc\n", 0}
      end
    end
  end

  defp deploy(root, journal) do
    Mix.Task.reenable("host.deploy")
    deps = [runner: host(journal), state: root]
    File.cd!(root, fn -> Mix.Tasks.Host.Deploy.run([], deps) end)
  end

  @tag scenario: "deployment/FR-221/S1"
  test "a warning after the cutover exits 3, naming the line and its unit", %{tmp_dir: root} do
    product(root)

    {error, out} =
      with_io(fn -> assert_raise Mix.Error, fn -> deploy(root, "locale_warning.jsonl") end end)

    assert error.mix == 3

    assert out =~
             "fail log demo-sandbox-launch.service: warning: the VM is running with native name encoding of latin1"

    assert out =~ "warn redeploy deploy at most once more before mix host.rollback"
  end

  @tag scenario: "deployment/FR-221/S2"
  test "a clean window exits 0 and prints its start and end", %{tmp_dir: root} do
    product(root)

    out = capture_io(fn -> assert :ok = deploy(root, "clean.jsonl") end)

    assert out =~
             ~r/ok logs no warning or error from \d{4}-\d\d-\d\d \S+ UTC to \d{4}-\d\d-\d\d \S+ UTC, 0 accepted/
  end

  @tag scenario: "deployment/FR-221/S3"
  test "an accepted warning exits 0 and is counted", %{tmp_dir: root} do
    product(root)

    write(root, "ops/host_accepted_logs.tsv", """
    unit\tpattern\treason
    demo-sandbox-launch*\tnative name encoding of latin1\tthe launcher's locale is fixed under change locale-c-utf8
    """)

    out = capture_io(fn -> assert :ok = deploy(root, "locale_warning.jsonl") end)

    assert out =~ "1 accepted"
  end

  @tag scenario: "deployment/FR-221/S4"
  test "an accepted row with no reason refuses the deploy before the push", %{tmp_dir: root} do
    product(root)
    write(root, "ops/host_accepted_logs.tsv", "unit\tpattern\treason\ndemo*\tlatin1\t\n")

    error = assert_raise Mix.Error, fn -> deploy(root, "clean.jsonl") end

    assert error.message =~ "ops/host_accepted_logs.tsv line 2 gives no reason"
    refute File.exists?(Path.join(root, "ops/host/deployed"))
  end
end
