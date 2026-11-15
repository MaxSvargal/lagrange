# protects: the platform and its databases hold swap bounds below the sandboxes' in the FR-017 budget, provisioning refuses bounds past the host's swap, and a lowered bound reloads systemd without a restart (deployment/FR-396/S1-S4)
defmodule LagrangeHost.ConfinementSwapBoundsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @roles LagrangeHost.package_roles()
  @confinement Path.join(@roles, "confinement")
  @memtotal_mb 7941
  @refusal "Refuse swap bounds the host's swap cannot hold"

  # The vars a product's inventory and the play's pre_tasks give the role, on a host of
  # `@memtotal_mb` with `swap_mb` of swap and a sandbox slice using 100 MB.
  defp fixture(dir, swap_mb) do
    cgroup = Path.join(dir, "cgroup")
    File.mkdir_p!(cgroup)
    File.write!(Path.join(cgroup, "memory.current"), "104857600\n")

    File.write!(Path.join(dir, "meminfo"), """
    MemTotal:        #{@memtotal_mb * 1024} kB
    SwapTotal:       #{swap_mb * 1024} kB
    SwapFree:        #{swap_mb * 1024} kB
    """)

    File.write!(Path.join(dir, "fixture.yml"), """
    lagrange_product: demo
    lagrange_memtotal_mb: #{@memtotal_mb}
    lagrange_pg_version: "18"
    lagrange_uid: "1000"
    lagrange_sandbox_slice_memory_current: #{Path.join(cgroup, "memory.current")}
    lagrange_proc_meminfo: #{Path.join(dir, "meminfo")}
    """)
  end

  # `systemctl show` answers with the slices loaded on the host, each as `{id, MemorySwapMax}`.
  defp slices(dir, slices) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(
      Path.join(dir, "slices.txt"),
      Enum.map_join(slices, "\n", fn {id, max} -> "MemorySwapMax=#{max}\nId=#{id}\n" end)
    )

    File.write!(Path.join(bin, "systemctl"), """
    #!/bin/sh
    [ "$1" = "show" ] || exit 0
    cat "#{dir}/slices.txt"
    """)

    File.chmod!(Path.join(bin, "systemctl"), 0o755)
  end

  defp playbook(dir, args) do
    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml) ++ args,
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", @roles},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  # Renders the role's memory drop-ins from its budget rows into `dir/rendered`.
  defp render(dir, swap_mb) do
    fixture(dir, swap_mb)
    out = Path.join(dir, "rendered")
    File.mkdir_p!(out)
    templates = Path.join(@confinement, "templates")

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      vars_files:
        - #{Path.join(@roles, "host_context/defaults/main.yml")}
        - #{Path.join(@confinement, "defaults/main.yml")}
        - #{Path.join(dir, "fixture.yml")}
      tasks:
        - ansible.builtin.template:
            src: #{templates}/product.slice-20-memory.conf.j2
            dest: #{out}/serving.slice.conf
            mode: "0644"
        - ansible.builtin.template:
            src: #{templates}/postgresql-memory.conf.j2
            dest: "#{out}/{{ lagrange_cluster.name }}.service.conf"
            mode: "0644"
          loop: "{{ lagrange_pg_clusters }}"
          loop_control:
            loop_var: lagrange_cluster
        - ansible.builtin.template:
            src: #{templates}/user-product-sandbox.slice.j2
            dest: #{out}/sandbox.slice.conf
            mode: "0644"
    """)

    assert {log, 0} = playbook(dir, [])

    for name <- ~w(serving.slice platform.service tenants.service sandbox.slice),
        into: %{},
        do: {name, {File.read!(Path.join(out, name <> ".conf")), log}}
  end

  defp swap_max(conf) do
    case Regex.scan(~r/^MemorySwapMax=(\S+)$/m, conf) do
      [[_, value]] -> value
      found -> flunk("expected one MemorySwapMax line, found #{inspect(found)} in:\n#{conf}")
    end
  end

  # Runs `swap_and_oom` in `--check` on the fixture host.
  defp check(dir, swap_mb, other_slices) do
    fixture(dir, swap_mb)

    slices(
      dir,
      [
        {"-.slice", "infinity"},
        {"system.slice", "infinity"},
        {"user.slice", "infinity"},
        {"user-1000.slice", "infinity"},
        {"demo.slice", "1040187392"},
        {"demo-workload.slice", "infinity"}
      ] ++ other_slices
    )

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      ignore_errors: "{{ ansible_check_mode }}"
      vars_files:
        - #{Path.join(dir, "fixture.yml")}
      tasks:
        - ansible.builtin.include_role:
            name: confinement
            tasks_from: swap_and_oom
    """)

    playbook(dir, ["--check"])
  end

  # The output of the refusal's task, and whether any task ran after it.
  defp refusal(out) do
    case String.split(out, "TASK [confinement : #{@refusal}]", parts: 2) do
      [_, rest] ->
        [own | later] = String.split(rest, ~r/\n(?=TASK \[|RUNNING HANDLER \[|PLAY RECAP)/)
        {own, Enum.any?(later, &String.starts_with?(&1, ["TASK [", "RUNNING HANDLER ["]))}

      [_] ->
        flunk("no task named #{inspect(@refusal)} ran:\n#{out}")
    end
  end

  defp recap(out) do
    [_, changed, failed] =
      Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)\s+unreachable=\d+\s+failed=(\d+)/, out)

    {String.to_integer(changed), String.to_integer(failed)}
  end

  @mb 1_048_576

  describe "deployment/FR-396/S1" do
    @describetag scenario: "deployment/FR-396/S1"

    test "the bounds are written from the host's memory", %{tmp_dir: dir} do
      rendered = render(dir, 8192)
      bound = fn name -> rendered |> Map.fetch!(name) |> elem(0) |> swap_max() end

      assert bound.("serving.slice") == "248M"
      assert bound.("platform.service") == "248M"
      assert bound.("tenants.service") == "496M"
      assert bound.("sandbox.slice") == "992M"
    end
  end

  describe "deployment/FR-396/S2" do
    @describetag scenario: "deployment/FR-396/S2"

    test "bounds larger than the swap are refused, naming the four and the swap, before any unit",
         %{tmp_dir: dir} do
      {out, status} = check(dir, 1024, [])
      {own, later?} = refusal(out)

      refute status == 0, out
      assert own =~ "FAILED!", own

      for bound <- ~w(demo.slice=248M postgresql@18-platform.service=248M
                      postgresql@18-tenants.service=496M demo-sandbox.slice=992M),
          do: assert(own =~ bound, own)

      assert own =~ "1984MB", own
      assert own =~ "1024MB", own
      refute later?, out
      assert {0, 1} = recap(out)
    end
  end

  describe "deployment/FR-396/S4" do
    @describetag scenario: "deployment/FR-396/S4"

    test "a co-hosted product's bound counts toward the sum", %{tmp_dir: dir} do
      {out, status} = check(dir, 2048, [{"shop.slice", to_string(248 * @mb)}])
      {own, later?} = refusal(out)

      refute status == 0, out
      assert own =~ "FAILED!", own

      for bound <- ~w(demo.slice=248M postgresql@18-platform.service=248M
                      postgresql@18-tenants.service=496M demo-sandbox.slice=992M shop.slice=248M),
          do: assert(own =~ bound, own)

      assert own =~ "2232MB", own
      assert own =~ "2048MB", own
      refute own =~ "demo-workload.slice", own
      refute later?, out
      assert {0, 1} = recap(out)
    end

    test "without the other product's slice the same host passes the refusal", %{tmp_dir: dir} do
      {out, _status} = check(dir, 2048, [])
      {own, later?} = refusal(out)

      assert own =~ "ok: [localhost]", own
      refute own =~ "FAILED!", own
      assert later?, out
    end
  end

  describe "deployment/FR-396/S3" do
    @describetag scenario: "deployment/FR-396/S3"

    # Every task of a tasks file, with a block's tasks in its place.
    defp tasks(file) do
      @confinement
      |> Path.join(file)
      |> YamlElixir.read_from_file!()
      |> Enum.flat_map(&flatten/1)
    end

    defp flatten(%{"block" => block} = task), do: [task | Enum.flat_map(block, &flatten/1)]
    defp flatten(task), do: [task]

    # Whether a task or handler stops, starts or restarts a unit rather than reloading systemd.
    defp restarts?(task) do
      text = JSON.encode!(task)

      Enum.any?(Map.values(task), &(is_map(&1) and &1["state"] in ~w(restarted reloaded stopped))) or
        text =~ ~r/systemctl[^"]*\b(restart|try-restart|reload-or-restart|stop|kill)\b/
    end

    test "a unit over its new bound keeps running: the drop-in only reloads systemd",
         %{tmp_dir: dir} do
      rendered = render(dir, 8192)
      assert rendered |> Map.fetch!("platform.service") |> elem(0) |> swap_max() == "248M"

      [cluster] =
        Enum.filter(
          tasks("tasks/machine_memory.yml"),
          &(get_in(&1, ["ansible.builtin.template", "src"]) == "postgresql-memory.conf.j2")
        )

      notify = List.wrap(cluster["notify"])
      assert "Reload systemd" in notify

      handlers = tasks("handlers/main.yml")

      for name <- notify do
        handler =
          Enum.find(handlers, &(&1["name"] == name or name in List.wrap(&1["listen"]))) ||
            flunk(
              "the cluster's drop-in notifies #{inspect(name)}, which no confinement handler is"
            )

        refute restarts?(handler), "#{name} restarts a unit: #{inspect(handler)}"
      end

      reload = Enum.find(handlers, &(&1["name"] == "Reload systemd"))
      assert reload["ansible.builtin.systemd_service"] == %{"daemon_reload" => true}

      for file <- Path.wildcard(Path.join(@confinement, "tasks/*.yml")),
          task <- tasks(Path.relative_to(file, @confinement)),
          JSON.encode!(task) =~ "postgresql",
          do: refute(restarts?(task), "#{file}: #{task["name"]} restarts a cluster")
    end
  end
end
