# protects: `mix host.converge --tags access` converges the access role alone, with the hardening flag (deployment/FR-477);
# `--tags lane_gate` reaches the loop_host lane-gate entry and the account include that writes its settings, and no
# other role's tasks but the `always` ones; `--tags health` reaches the health pass and the disk keeper the same way
defmodule LagrangeHost.HostConvergeTagsTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)
  @others ~w(base toolchain databases confinement loop_host)

  defp root(dir) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    inventory = Path.join(root, "ops/ansible/inventory/hosts.yml")

    File.write!(
      inventory,
      String.replace(
        File.read!(inventory),
        "      ansible_host: 192.0.2.20\n",
        "      ansible_host: 192.0.2.20\n      ansible_user: admin\n"
      )
    )

    config = LagrangeHost.load(root)
    derived = LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])
    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derived)
    root
  end

  @tag scenario: "deployment/FR-477/S1"
  test "a tag-scoped converge keeps the hardening flag", %{tmp_dir: dir} do
    test = self()

    out =
      File.cd!(root(dir), fn ->
        capture_io(fn ->
          Mix.Tasks.Host.Converge.run(["--dry-run", "--tags", "access"],
            tools: fn _, _ -> :ok end,
            runner: fn _exe, args, _opts ->
              send(test, {:args, args})
              {"", 0}
            end,
            dirs: [LagrangeHost.package_roles()]
          )
        end)
      end)

    assert_received {:args, args}
    pairs = Enum.chunk_every(args, 2, 1)
    assert ["--tags", "access"] in pairs
    assert ["-e", "lagrange_admin_verified=true"] in pairs
    assert out =~ ~r/^plan note --tags access selects the roles access$/m, out
  end

  @tag :local_play
  @tag scenario: "deployment/FR-477/S2"
  test "the loop play under the access tag", %{tmp_dir: dir} do
    root = root(dir)
    config = LagrangeHost.load(root)

    {_exe, args, opts} =
      LagrangeHost.converge(config, root, args: ["--list-tasks", "--tags", "access"])

    {out, status} = LagrangeHost.LocalPlay.cmd(args, Keyword.put(opts, :cd, dir))

    assert status == 0, out
    assert out =~ "access : The hardening drop-in", out
    assert out =~ "access : Read-back, sshd -T reports each hardened value", out

    for role <- @others,
        line <- String.split(out, "\n"),
        line =~ ~r/^\s+#{role} : /,
        do: assert(line =~ "TAGS: [always", "#{line} runs under --tags access")
  end

  @tag :local_play
  @tag scenario: "deployment/FR-9362/S1"
  test "a lane_gate-only converge on a rotational root keeps the IO bound", %{tmp_dir: dir} do
    _bin =
      LagrangeHost.LoopHostCase.write_bins(dir, %{
        "findmnt" => "#!/bin/sh\necho /dev/stub\n",
        "lsblk" => "#!/bin/sh\necho 1\n"
      })

    out = Path.join(dir, "lane-gate.env")
    role = Path.join(LagrangeHost.package_roles(), "loop_host")

    tasks = [
      %{"ansible.builtin.import_role" => %{"name" => "loop_host", "tasks_from" => "disk_io.yml"}},
      %{
        "ansible.builtin.template" => %{
          "src" => Path.join(role, "templates/lane-gate.env.j2"),
          "dest" => out
        },
        "tags" => ["lane_gate"]
      }
    ]

    vars = %{
      "lagrange_acct_lane_gate_passes" => "",
      "lagrange_acct_lane_gate_path" => dir,
      "lagrange_acct_lane_gate_repo" => "demo",
      "lagrange_acct_logs" => dir,
      "lagrange_lane_gate_row" => %{},
      "lagrange_gl_sweep_units" => dir,
      "lagrange_io_sysctl" => Path.join(dir, "sysctl.conf"),
      "lagrange_io_fstab" => Path.join(dir, "fstab"),
      "lagrange_lane_build_tmpfs" => Path.join(dir, "build")
    }

    {log, status} =
      LagrangeHost.LoopHostCase.run_play(dir, vars, tasks, [], ~w(--tags lane_gate))

    assert status == 0, log
    assert File.read!(out) =~ "LANE_GATE_IO_FULL=30\n", log
  end

  @tag :local_play
  test "the loop play under the lane_gate tag", %{tmp_dir: dir} do
    root = root(dir)
    config = LagrangeHost.load(root)

    {_exe, args, opts} =
      LagrangeHost.converge(config, root, args: ["--list-tasks", "--tags", "lane_gate"])

    {out, status} = LagrangeHost.LocalPlay.cmd(args, Keyword.put(opts, :cd, dir))

    assert status == 0, out
    assert out =~ "loop_host : The entry that runs a lane's commit gate on a bundled tree", out
    assert out =~ "loop_host : The loop owner's profile, checkouts and setup", out
    refute out =~ "loop_host : The helper that starts and awaits a prepush run", out

    for role <- @others -- ["loop_host"],
        line <- String.split(out, "\n"),
        line =~ ~r/^\s+#{role} : /,
        do: assert(line =~ "TAGS: [always", "#{line} runs under --tags lane_gate")
  end

  @tag scenario: "deployment/FR-9365/S6"
  test "the health tag stands on the health pass, the disk keeper and the mix shim alone" do
    tagged =
      for file <- Path.wildcard(Path.join(LagrangeHost.package_roles(), "*/tasks/*.yml")),
          task <- YamlElixir.read_from_file!(file) || [],
          "health" in List.wrap(task["tags"]) do
        include = task["ansible.builtin.include_tasks"]
        if include, do: assert(include["apply"]["tags"] == ["loop_host", "health"])
        {Path.basename(file), include["file"] || task["ansible.builtin.copy"]["src"]}
      end

    assert Enum.sort(tagged) == [
             {"left_mix.yml", nil},
             {"left_mix.yml", "lagrange-mix"},
             {"main.yml", "disk_keeper.yml"},
             {"main.yml", "health.yml"},
             {"nobuild.yml", "lagrange-mix"}
           ]
  end

  @tag :local_play
  @tag scenario: "deployment/FR-9365/S6"
  test "the loop play under the health tag", %{tmp_dir: dir} do
    root = root(dir)
    config = LagrangeHost.load(root)

    {_exe, args, opts} =
      LagrangeHost.converge(config, root, args: ["--list-tasks", "--tags", "health"])

    {out, status} = LagrangeHost.LocalPlay.cmd(args, Keyword.put(opts, :cd, dir))

    assert status == 0, out

    selected =
      for line <- String.split(out, "\n"),
          line =~ ~r/^\s+\w+ : /,
          not (line =~ "TAGS: [always"),
          do: line |> String.split("TAGS:") |> hd() |> String.trim()

    assert [
             "loop_host : The mix of a loop host that builds nothing",
             "loop_host : Whether a host with no check host still has the mix" <> _,
             "loop_host : The mix an earlier converge left here" <> _,
             "loop_host : The health pass of the loop host" <> _,
             "loop_host : The hourly disk keeper of the loop host" <> _
           ] = selected
  end
end
