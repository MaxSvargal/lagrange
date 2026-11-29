# protects: coding-loop/FR-045 the release's content digest reaches `mix host.deploy --json`, so the staging tag can name it
defmodule LagrangeHost.HostDeployDigestTest do
  @moduledoc """
  `mix host.deploy --json` names the content digest the build printed, read from the
  deploy's own output, so a staging tag records the artifact a promotion checks.
  """
  # Sync: cwd -- the host tasks read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag subject: "Mix.Tasks.Host.Deploy.run/2"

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
  @healthy ~s({"sandboxes": null, "alerts": []}\n)
  @built "sha256:9c1e4b7d"

  defp product(root, deploy) do
    write(root, "ops/host.exs", inspect(%{release: "demo", settle: 0}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    write(root, "ops/host/deploy.sh", "#!/bin/sh\n" <> deploy)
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

  # The host: a clean journal, a healthy release, and `host.status` naming the
  # release that served before, whose digest differs.
  defp host do
    fn _exe, [_target, command], _opts ->
      cond do
        command =~ "journalctl" -> {@clean_journal, 0}
        command =~ "host-health.sh" -> {@healthy, 0}
        true -> {"ok release demo previous digest sha256:0ld\n", 0}
      end
    end
  end

  defp deploy(root) do
    Mix.Task.reenable("host.deploy")
    deps = [runner: host(), state: root]
    File.cd!(root, fn -> Mix.Tasks.Host.Deploy.run(["--json"], deps) end)
  end

  defp items(out) do
    for line <- String.split(out, "\n", trim: true),
        {:ok, %{"item" => _} = item} <- [JSON.decode(line)],
        do: item
  end

  defp digest(out), do: Enum.find(items(out), &(&1["item"] == "digest"))

  test "a good deploy names the digest the build printed", %{tmp_dir: root} do
    product(root, "echo 'deploy: build abc'\necho 'digest: #{@built}'\nexit 0\n")

    out = capture_io(fn -> assert :ok = deploy(root) end)

    assert %{"status" => "ok", "detail" => @built} = digest(out)
  end

  test "a failed cutover names the build's digest, not the release still serving",
       %{tmp_dir: root} do
    product(root, "echo 'digest: #{@built}'\necho 'deploy: activate failed' >&2\nexit 1\n")

    out =
      capture_io(fn ->
        with_io(:stderr, fn -> assert_raise Mix.Error, fn -> deploy(root) end end)
      end)

    assert %{"detail" => @built} = digest(out)
    refute out =~ "sha256:0ld"
  end

  test "a deploy that printed no digest names none", %{tmp_dir: root} do
    product(root, "exit 0\n")

    out = capture_io(fn -> assert :ok = deploy(root) end)

    assert digest(out) == nil
  end

  test "the host half prints the build's digest before the cutover" do
    script = File.read!(Path.join(LagrangeHost.priv(), "bin/deploy.sh"))
    [_, after_build] = String.split(script, ~s("$BIN/release.sh" build "$HOST_SHA"), parts: 2)
    [before_activate, _] = String.split(after_build, ~s("$BIN/release.sh" activate), parts: 2)
    assert before_activate =~ ~s(printf 'digest: %s\\n')
  end
end
