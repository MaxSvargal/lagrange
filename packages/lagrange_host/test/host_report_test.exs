defmodule LagrangeHost.HostReportTest do
  @moduledoc "`deployment/FR-096`: host tasks preview and report as data."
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

  defp product(root) do
    write(root, "ops/host.exs", inspect(%{release: "demo", settle: 0}))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)

    write(root, "ops/host/deploy.sh", """
    #!/bin/sh
    touch "$(dirname "$0")/deployed"
    echo deployed
    """)

    File.chmod!(Path.join(root, "ops/host/deploy.sh"), 0o755)
    git = &System.cmd("git", &1, cd: root, stderr_to_stdout: true)
    {_, 0} = git.(["init", "-b", "main", "-q"])

    {_, 0} =
      git.([
        "-c",
        "user.email=t@t",
        "-c",
        "user.name=t",
        "commit",
        "-q",
        "--allow-empty",
        "-m",
        "x"
      ])

    {sha, 0} = git.(["rev-parse", "HEAD"])
    String.trim(sha)
  end

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp recording(output, status) do
    test = self()

    fn exe, args, _opts ->
      send(test, {:remote, exe, args})

      if List.last(args) =~ "host-health.sh",
        do: {~s({"sandboxes":{"failed":0,"stuck":0},"alerts":[]}\n), 0},
        else: {output, status}
    end
  end

  defp task(root, module, argv, deps) do
    Mix.Task.reenable(Mix.Task.task_name(module))
    File.cd!(root, fn -> module.run(argv, deps) end)
  end

  describe "deployment/FR-098/S3" do
    @describetag scenario: "deployment/FR-098/S3"

    @tag subject: "deployment/FR-098/S3"
    test "a product without a deploy script deploys with Lagrange's", %{tmp_dir: root} do
      sha = product(root)
      File.rm!(Path.join(root, "ops/host/deploy.sh"))
      deps = [runner: recording("", 0), state: root]

      out = capture_io(fn -> task(root, Mix.Tasks.Host.Deploy, ["--dry-run"], deps) end)
      script = Path.join(LagrangeHost.priv(), "bin/deploy.sh")

      assert out =~
               ~r"env LAGRANGE_PRODUCT=demo [^\n]*#{Regex.escape(script)} --push max@10.0.0.1"

      assert out =~
               "ssh max@10.0.0.1 'sudo -n -u demo-deploy env LAGRANGE_PRODUCT=demo " <>
                 "/usr/local/lib/lagrange/demo/bin/deploy.sh --host #{sha}'"

      rollback = capture_io(fn -> task(root, Mix.Tasks.Host.Rollback, ["--dry-run"], deps) end)
      assert rollback =~ "env LAGRANGE_PRODUCT=demo /usr/local/lib/lagrange/demo/bin/deploy.sh"
      refute_received {:remote, _, _}
    end
  end

  describe "deployment/FR-267: host.deploy names the tags the push converges" do
    @tag scenario: "deployment/FR-267/S2"
    test "a product that names no push tags converges runtime", %{tmp_dir: root} do
      product(root)
      File.rm!(Path.join(root, "ops/host/deploy.sh"))
      deps = [runner: recording("", 0), state: root]

      out = capture_io(fn -> task(root, Mix.Tasks.Host.Deploy, ["--dry-run"], deps) end)

      assert out =~ "LAGRANGE_PUSH_TAGS=runtime LAGRANGE_HOST=box "
    end

    @tag scenario: "deployment/FR-267/S3"
    test "a product's push tags replace runtime", %{tmp_dir: root} do
      product(root)
      File.rm!(Path.join(root, "ops/host/deploy.sh"))

      write(
        root,
        "ops/host.exs",
        inspect(%{release: "demo", settle: 0, push_tags: ~w(browser toolchain)})
      )

      deps = [runner: recording("", 0), state: root]

      out = capture_io(fn -> task(root, Mix.Tasks.Host.Deploy, ["--dry-run"], deps) end)

      assert out =~ "LAGRANGE_PUSH_TAGS=browser,toolchain LAGRANGE_HOST=box "
      refute out =~ "runtime"
    end
  end

  describe "deployment/FR-096/S1" do
    @describetag scenario: "deployment/FR-096/S1"

    @tag subject: "deployment/FR-096/S1"
    test "a dry-run deploy prints the push and the remote deploy and calls nothing",
         %{tmp_dir: root} do
      sha = product(root)
      deps = [runner: recording("", 0), state: root]

      out = capture_io(fn -> task(root, Mix.Tasks.Host.Deploy, ["--dry-run"], deps) end)

      assert out =~ "dry run, nothing runs"
      assert out =~ "plan host max@10.0.0.1"
      assert out =~ "ops/host/deploy.sh --push max@10.0.0.1"
      assert out =~ "ssh max@10.0.0.1 'sudo -n /opt/demo/build/ops/host/deploy.sh --host #{sha}'"
      refute File.exists?(Path.join(root, "ops/host/deployed"))
      refute_received {:remote, _, _}
    end

    @tag subject: "deployment/FR-096/S1"
    test "dry-run rollback and pg_upgrade print their commands and call nothing",
         %{tmp_dir: root} do
      product(root)
      deps = [runner: recording("", 0)]

      rollback = capture_io(fn -> task(root, Mix.Tasks.Host.Rollback, ["--dry-run"], deps) end)

      assert rollback =~
               "ssh max@10.0.0.1 'sudo -n /opt/demo/build/ops/host/deploy.sh --rollback'"

      json =
        capture_io(fn -> task(root, Mix.Tasks.Host.PgUpgrade, ["--dry-run", "--json"], deps) end)

      items = json |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

      assert %{"status" => "plan", "item" => "command", "detail" => command} =
               Enum.find(items, &(&1["item"] == "command"))

      assert command =~ "pg-upgrade.sh --push max@10.0.0.1 --playbook /opt/demo/deployed/current/"
      assert command =~ ~r/--playbook \S+ --limit \S+/
      refute_received {:remote, _, _}
    end

    @tag subject: "deployment/FR-096/S1"
    test "a dry-run converge prints the playbook command, then runs it under --check --diff only",
         %{tmp_dir: root} do
      product(root)

      File.cp!(
        Path.join(LagrangeHost.priv(), "ansible/tools.pin"),
        Path.join(root, "ops/ansible/tools.pin")
      )

      deps = [runner: recording("", 0)]

      out = capture_io(fn -> task(root, Mix.Tasks.Host.Converge, ["--dry-run"], deps) end)

      assert out =~ "every host of ops/ansible/inventory/hosts.yml"
      assert out =~ "ansible-playbook"
      assert out =~ "runs under --check --diff, which skips command and shell tasks"
      assert_received {:remote, "uvx", args}
      assert Enum.take(args -- (args -- ["--check", "--diff"]), 2) == ["--check", "--diff"]
      refute_received {:remote, _, _}
    end
  end

  describe "deployment/FR-096/S2" do
    @describetag scenario: "deployment/FR-096/S2"

    @tag subject: "deployment/FR-096/S2"
    test "status --json prints one object per item, the failed unit's naming its logs",
         %{tmp_dir: root} do
      product(root)
      status = "ok release demo abc123\nfail units failed: x.service\nwarn drift 2 changed\n"
      deps = [runner: recording(status, 1)]

      out =
        capture_io(fn ->
          assert_raise Mix.Error, fn -> task(root, Mix.Tasks.Host.Status, ["--json"], deps) end
        end)

      items = out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      assert Enum.map(items, & &1["item"]) == ~w(release units drift)

      assert %{
               "status" => "fail",
               "detail" => "failed: x.service",
               "next" => "mix host.logs x.service"
             } =
               Enum.at(items, 1)

      assert_received {:remote, "ssh", ["max@10.0.0.1", "sudo /usr/local/bin/lagrange-status"]}
    end
  end

  describe "deployment/FR-096/S3" do
    @describetag scenario: "deployment/FR-096/S3"

    @tag subject: "deployment/FR-096/S3"
    test "a deploy that succeeds into a failing status ends with that item's next command",
         %{tmp_dir: root} do
      product(root)
      deps = [runner: recording("ok release demo abc\nfail backup:wal 3h old\n", 1), state: root]

      {out, error} =
        with_io(fn ->
          assert_raise Mix.Error, fn -> task(root, Mix.Tasks.Host.Deploy, [], deps) end
        end)
        |> then(fn {error, out} -> {out, error} end)

      assert File.exists?(Path.join(root, "ops/host/deployed"))
      assert out =~ "deployed\n"

      assert out |> String.split("\n", trim: true) |> List.last() ==
               "next: mix host.logs demo-wal.service"

      assert error.message =~ "next: mix host.logs demo-wal.service"
    end
  end

  defp failing_deploy(root, argv, deps) do
    {error, out} =
      with_io(fn ->
        assert_raise Mix.Error, fn -> task(root, Mix.Tasks.Host.Deploy, argv, deps) end
      end)

    {out, error}
  end

  describe "deployment/FR-200/S1" do
    @describetag scenario: "deployment/FR-200/S1"

    @tag subject: "deployment/FR-200/S1"
    test "a failed cutover says so and exits 1", %{tmp_dir: root} do
      product(root)
      write(root, "ops/host/deploy.sh", "#!/bin/sh\nexit 7\n")

      {out, error} = failing_deploy(root, [], runner: recording("", 0), state: root)

      assert out =~ "fail cutover the cutover failed: deploy.sh exited 7"
      refute out =~ "warn redeploy"
      assert error.message =~ "the cutover failed"
      assert error.mix == 1
      assert_received {:remote, "ssh", [_, "sudo /usr/local/bin/lagrange-status"]}
      refute_received {:remote, _, _}
    end
  end

  describe "deployment/FR-200/S2" do
    @describetag scenario: "deployment/FR-200/S2"

    @tag subject: "deployment/FR-200/S2"
    test "a later check failing exits 3 and warns against deploying again", %{tmp_dir: root} do
      sha = product(root)
      status = "fail release no serving release\nfail backup:wal 3h old\n"
      deps = [runner: recording(status, 1), state: root]

      {out, error} = failing_deploy(root, [], deps)

      assert out =~ "ok cutover #{sha}"
      assert out =~ "warn redeploy deploy at most once more before mix host.rollback"
      assert out =~ "previous-2"
      refute out =~ "next: mix host.deploy"
      assert out =~ "next: mix host.status"
      assert out |> String.split("\n", trim: true) |> List.last() =~ "next: "

      assert error.message =~ "the cutover succeeded and a later check failed"
      assert error.message =~ "deploy at most once more before mix host.rollback"
      assert error.message =~ "backup:wal 3h old"
      assert error.mix == 3
    end

    @tag subject: "deployment/FR-200/S2"
    test "--json carries the same items", %{tmp_dir: root} do
      product(root)
      deps = [runner: recording("fail release no serving release\n", 1), state: root]

      {out, error} = failing_deploy(root, ["--json"], deps)
      items = out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

      assert Enum.map(items, &{&1["status"], &1["item"]}) ==
               [
                 {"ok", "cutover"},
                 {"fail", "logs"},
                 {"ok", "sandboxes"},
                 {"ok", "alerts"},
                 {"fail", "release"},
                 {"warn", "redeploy"}
               ]

      assert Enum.find(items, &(&1["item"] == "release"))["next"] == "mix host.status"
      assert error.mix == 3
    end
  end

  describe "deployment/FR-200/S3" do
    @describetag scenario: "deployment/FR-200/S3"

    @tag subject: "deployment/FR-200/S3"
    test "a deploy whose checks pass reports the cutover and returns", %{tmp_dir: root} do
      sha = product(root)
      deps = [runner: recording("ok release demo abc\n", 0), state: root]

      out = capture_io(fn -> task(root, Mix.Tasks.Host.Deploy, [], deps) end)

      assert out =~ "ok cutover #{sha}"
      refute out =~ "warn redeploy"
    end

    @tag subject: "deployment/FR-200/S3"
    test "--no-start has no cutover to report and exits 1", %{tmp_dir: root} do
      product(root)
      deps = [runner: recording("fail release no serving release\n", 1), state: root]

      {out, error} = failing_deploy(root, ["--no-start"], deps)

      refute out =~ "ok cutover"
      refute out =~ "warn redeploy"
      assert out =~ "next: mix host.deploy"
      assert error.mix == 1
    end
  end
end
