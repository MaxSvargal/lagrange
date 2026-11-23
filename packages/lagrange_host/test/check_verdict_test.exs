defmodule LagrangeHost.CheckVerdictTest do
  @moduledoc "`deployment/FR-197`: `mix host.converge --check` says what it proved."
  # Sync: cwd -- the host tasks read the product from the working directory
  use ExUnit.Case, async: false

  @moduletag :local_play

  import ExUnit.CaptureIO

  alias LagrangeHost.CheckReport

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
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
  @refusals [
    {"accounts/tasks/proc_hidepid.yml", "An existing /proc line"},
    {"accounts/tasks/restore.yml", "Refuse to generate"},
    {"alerting/tasks/main.yml", "A secret under its old file name"},
    {"confinement/tasks/swap_and_oom.yml", "Refuse a soft limit"},
    {"confinement/tasks/swap_bounds.yml", "Refuse swap bounds"},
    {"toolchain/tasks/main.yml", "The toolchain pins"},
    {"platform/tasks/foreign_products.yml", "stops the converge"},
    {"platform/tasks/host_ledger.yml", "stops the converge"},
    {"platform/tasks/converge_lock.yml", "stops this one"}
  ]

  defp role(dir, name, tasks) do
    path = Path.join([dir, "roles", name, "tasks"])
    File.mkdir_p!(path)
    File.write!(Path.join(path, "main.yml"), JSON.encode!(tasks))
  end

  defp assertion(name, that, msg \\ "the host is wrong") do
    %{name: name, "ansible.builtin.assert": %{that: that, fail_msg: msg, quiet: true}}
  end

  defp ansible(dir, roles, env) do
    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          ignore_errors: "{{ ansible_check_mode }}",
          tasks:
            Enum.map(roles, &%{name: "Role #{&1}", "ansible.builtin.import_role": %{name: &1}}) ++
              [%{"ansible.builtin.debug": %{msg: "reached the end"}}]
        }
      ])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
        ["-c", "local", "--check", "play.yml"],
      cd: dir,
      stderr_to_stdout: true,
      env:
        env ++
          [
            {"ANSIBLE_NOCOLOR", "1"},
            {"PYTHONDONTWRITEBYTECODE", "1"},
            {"ANSIBLE_ROLES_PATH", Path.join(dir, "roles")}
          ]
    )
  end

  defp check(dir, roles) do
    File.mkdir_p!(Path.join(dir, "ops/ansible/inventory"))
    File.write!(Path.join(dir, "ops/host.exs"), inspect(%{release: "demo"}))
    File.write!(Path.join(dir, "ops/ansible/inventory/hosts.yml"), @inventory)
    File.write!(Path.join(dir, "ops/ansible/site.yml"), "[]\n")
    File.cp!(@pins, Path.join(dir, "ops/ansible/tools.pin"))
    test = self()

    runner = fn _exe, _args, opts ->
      {out, status} = ansible(dir, roles, opts[:env])
      send(test, {:ran, out, status})
      {out, status}
    end

    Mix.Task.reenable("host.converge")

    capture_io(fn ->
      send(
        test,
        {:verdict,
         try do
           File.cd!(dir, fn ->
             Mix.Tasks.Host.Converge.run(["--check", "--json"],
               tools: fn _, _ -> :ok end,
               runner: runner,
               state: dir
             )
           end)

           :ok
         rescue
           error in Mix.Error -> {:raised, Exception.message(error)}
         end}
      )
    end)
    |> then(fn printed ->
      assert_received {:verdict, verdict}
      assert_received {:ran, out, status}
      items = printed |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      %{verdict: verdict, out: out, status: status, items: items}
    end)
  end

  defp status_of(result, item), do: Enum.find(result.items, &(&1["item"] == item))["status"]

  describe "deployment/FR-197/S1" do
    @describetag scenario: "deployment/FR-197/S1"

    @tag subject: "deployment/FR-197/S1/a-read-back-that-really-failed"
    test "a read-back that really failed exits non-zero, past ansible's own zero", %{tmp_dir: dir} do
      role(dir, "first", [assertion("Read-back, the host is right", "1 == 2")])
      role(dir, "second", [assertion("Read-back, this one holds", "1 == 1")])

      result = check(dir, ~w(first second))

      assert result.status == 0
      assert result.out =~ "failed=0"
      assert result.out =~ "reached the end"
      assert {:raised, _message} = result.verdict
      assert status_of(result, "failed:first") == "fail"
      refute status_of(result, "failed:second")
    end

    @tag subject: "deployment/FR-197/S1/every-failed-read-back-is-named"
    test "the check runs on, so every failed read-back is named", %{tmp_dir: dir} do
      role(dir, "first", [assertion("Read-back one", "1 == 2")])
      role(dir, "second", [assertion("Read-back two", "1 == 2")])

      result = check(dir, ~w(first second))

      assert status_of(result, "failed:first") == "fail"
      assert status_of(result, "failed:second") == "fail"
    end

    @tag subject: "deployment/FR-197/S1/another-role-changing-takes-no-proof"
    test "a change in an earlier role takes no proof from a later one", %{tmp_dir: dir} do
      written = Path.join(dir, "written")

      role(dir, "first", [
        %{name: "A write", "ansible.builtin.copy": %{content: "x", dest: written}}
      ])

      role(dir, "second", [assertion("Read-back, the host is right", "1 == 2")])

      result = check(dir, ~w(first second))

      assert {:raised, _message} = result.verdict
      assert status_of(result, "failed:second") == "fail"
    end

    @tag subject: "deployment/FR-197/S1/a-clean-check-exits-zero"
    test "a check with nothing to name exits zero", %{tmp_dir: dir} do
      role(dir, "first", [assertion("Read-back, the host is right", "1 == 1")])

      result = check(dir, ~w(first))

      assert result.verdict == :ok
      assert Enum.map(result.items, & &1["item"]) == ["converge"]
    end
  end

  describe "deployment/FR-197/S2" do
    @describetag scenario: "deployment/FR-197/S2"

    @tag subject: "deployment/FR-197/S2/after-a-task-that-did-not-really-run"
    test "a read-back after a write in its role is unproven, and the check reaches the end", %{
      tmp_dir: dir
    } do
      written = Path.join(dir, "written")

      role(dir, "first", [
        %{name: "A write", "ansible.builtin.copy": %{content: "x", dest: written}},
        %{name: "Read it", "ansible.builtin.stat": %{path: written}, register: "seen"},
        assertion("Read-back, the write landed", "seen.stat.exists")
      ])

      result = check(dir, ~w(first))

      assert result.verdict == :ok
      assert result.out =~ "reached the end"
      assert status_of(result, "unproven:first") == "warn"
      refute File.exists?(written)
    end

    @tag subject: "deployment/FR-197/S2/a-read-the-check-skipped"
    test "a read-back of a read the check skipped is unproven", %{tmp_dir: dir} do
      role(dir, "first", [
        %{name: "Read", "ansible.builtin.command": "true", register: "seen"},
        assertion("Read-back, the read holds", "seen.rc == 0"),
        assertion("Read-back, a later one", "1 == 2")
      ])

      result = check(dir, ~w(first))

      assert result.verdict == :ok
      assert status_of(result, "unproven:first") == "warn"
      refute status_of(result, "failed:first")
    end

    @tag subject: "deployment/FR-197/S2/a-module-that-failed-is-unproven"
    test "a module failing under a check is unproven", %{tmp_dir: dir} do
      role(dir, "first", [
        %{name: "A read that fails", "ansible.builtin.slurp": %{src: Path.join(dir, "absent")}}
      ])

      result = check(dir, ~w(first))

      assert result.verdict == :ok
      assert status_of(result, "unproven:first") == "warn"
    end

    @tag subject: "deployment/FR-197/S2/an-empty-secret-does-not-hold-the-check"
    test "a crypt secret the check found empty is skipped, not read from a stdin left open", %{
      tmp_dir: dir
    } do
      obscured =
        LagrangeHost.package_roles()
        |> Path.join("backups/tasks/objects.yml")
        |> YamlElixir.read_from_file!()
        |> Enum.find(&(&1["register"] == "lagrange_backup_obscured"))

      role(dir, "first", [
        Map.put(obscured, "vars", %{
          lagrange_backup_rclone_env: Path.join(dir, "rclone.env"),
          lagrange_backup_secret_values: %{RCLONE_CRYPT_PASSWORD: "", RCLONE_CRYPT_SALT: ""}
        })
      ])

      result = check(dir, ~w(first))

      assert result.verdict == :ok
      assert result.out =~ "reached the end"
      assert result.out =~ "skipped=1"
    end

    @tag subject: "deployment/FR-197/S2/no-result-reaches-the-report"
    test "the report holds a task's name and no result", %{tmp_dir: dir} do
      role(dir, "first", [
        assertion("Read-back, loud", "1 == 2", "the-secret-value"),
        %{
          name: "Read-back, censored",
          "ansible.builtin.assert": %{that: "1 == 2", fail_msg: "the-censored-value"},
          no_log: true
        }
      ])

      result = check(dir, ~w(first))

      refute inspect(result.items) =~ "the-secret-value"
      refute inspect(result.items) =~ "the-censored-value"
      assert status_of(result, "failed:first") == "fail"
    end
  end

  describe "deployment/FR-197/S3" do
    @describetag scenario: "deployment/FR-197/S3"

    @tag subject: "deployment/FR-197/S3/a-refusal-stops-the-check"
    test "a refusal stops the check with a real failure", %{tmp_dir: dir} do
      role(dir, "first", [
        %{
          name: "Refuse this host",
          "ansible.builtin.fail": %{msg: "refused"},
          ignore_errors: false
        }
      ])

      role(dir, "second", [%{name: "After", "ansible.builtin.debug": %{msg: "past the refusal"}}])

      result = check(dir, ~w(first second))

      assert result.status == 2
      assert result.out =~ "failed=1"
      refute result.out =~ "past the refusal"
      assert {:raised, _message} = result.verdict
      assert status_of(result, "refused:first") == "fail"
    end

    @tag subject: "deployment/FR-197/S3/the-kernels-refusals-run-for-real"
    test "each refusal of the kernel's roles runs for real" do
      for {file, name} <- @refusals do
        tasks = refusal_tasks(file)
        found = Enum.filter(tasks, &String.contains?(&1["name"] || "", name))

        assert found != [], "#{file} holds no task named #{name}"

        for task <- found do
          assert task["ignore_errors"] == false, "#{file}: #{task["name"]}"
        end
      end
    end
  end

  defp refusal_tasks(file) do
    LagrangeHost.package_roles()
    |> Path.join(file)
    |> YamlElixir.read_from_file!()
    |> Enum.flat_map(&[&1 | Map.get(&1, "block", [])])
  end

  test "a run that wrote no report has no items", %{tmp_dir: dir} do
    assert CheckReport.items(nil) == []
    assert CheckReport.items(Path.join(dir, "absent")) == []
  end
end
