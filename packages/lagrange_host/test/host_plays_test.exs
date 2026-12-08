defmodule LagrangeHost.HostPlaysTest do
  @moduledoc """
  `deployment/FR-227/S2`: the host play runs each role's host part and the tenant play its
  product part. The plays are resolved from the derived `site.yml` down to the tasks each
  would run, following imports and includes into the kernel's roles and dropping a task whose
  `when:` names the other play's `lagrange_host_tenant`, or `lagrange_db_loop` outside the
  loop play.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)
  @roles LagrangeHost.package_roles()
  @single Path.expand("fixtures/host_plays/single_play.tsv", __DIR__)
  @gate "lagrange_host_tenant | bool"
  @loop_gate "lagrange_db_loop | default(false) | bool"
  @guest_gate "lagrange_backup_guest | bool"

  # Both plays write these. The helpers each play writes under its own name
  # (`deployment/FR-209/S7`), and the product's accounts and secrets, which the machine's
  # roles read until the machine secrets move to the host play.
  @both [
    {"toolchain", "as.yml"},
    {"platform", "status_reader.yml"},
    {"accounts", "account.yml"},
    {"accounts", "restore.yml"},
    {"accounts", "secrets.yml"}
  ]

  defp derived_plays(fixture, root) do
    File.cp_r!(Path.join(@fixtures, fixture), root)
    config = LagrangeHost.load(root)

    LagrangeHost.Playbook.derive(config, root, [], [@roles])
    |> Map.fetch!("site.yml")
    |> YamlElixir.read_from_string!()
  end

  defp run(play) do
    off = off_conditions(play["vars"])
    [%{"block" => roles}] = play["tasks"]
    [%{"block" => post}] = play["post_tasks"]
    resolve = &Enum.flat_map(&1, fn task -> tasks(task, {nil, nil}, off) end)
    %{pre: resolve.(play["pre_tasks"]), roles: resolve.(roles), post: resolve.(post)}
  end

  defp tasks(task, at, off) do
    cond do
      off?(task["when"], off) ->
        []

      block = task["block"] ->
        Enum.flat_map(block ++ (task["rescue"] || []), &tasks(&1, at, off))

      ref = task["ansible.builtin.import_role"] || task["ansible.builtin.include_role"] ->
        if File.dir?(Path.join(@roles, ref["name"])),
          do: file(ref["name"], ref["tasks_from"] || "main", off),
          else: [leaf(task, at)]

      ref = task["ansible.builtin.import_tasks"] || task["ansible.builtin.include_tasks"] ->
        file(elem(at, 0), if(is_map(ref), do: ref["file"], else: ref), off)

      true ->
        [leaf(task, at)]
    end
  end

  defp file(role, name, off) do
    name = Path.rootname(name) <> ".yml"

    Path.join([@roles, role, "tasks", name])
    |> YamlElixir.read_from_file!()
    |> Enum.flat_map(&tasks(&1, {role, name}, off))
  end

  # A read changes nothing on the host: a fact, an assertion, a notice, a stat or a command
  # that runs in check mode too. Each part may read what it needs.
  @reads ~w(set_fact assert debug fail meta slurp stat getent)
  defp leaf({role, file}, task) when is_binary(role), do: leaf(task, {role, file})

  defp leaf(task, {role, file}) do
    module = task |> Map.keys() |> Enum.find("", &String.starts_with?(&1, "ansible.builtin."))

    read =
      String.replace_prefix(module, "ansible.builtin.", "") in @reads or
        task["check_mode"] == false

    %{task: {role, uncited(task["name"])}, file: {role, file}, read: read}
  end

  # `single_play.tsv` keeps the names without the ids they cite, which no spec there holds.
  defp uncited(nil), do: nil
  defp uncited(name), do: String.replace(name, ~r/ \([a-z-]+\/FR-[^)]*\)$/, "")

  # The `when:` conditions false in a play with `vars`: the other play's tenant gate, a guest's
  # own backups, as no fixture here is a guest, and the loop host's gate in every play but the
  # loop play, the only one that sets it.
  defp off_conditions(vars) do
    tenant = if vars["lagrange_host_tenant"], do: "not " <> @gate, else: @gate
    off = [tenant, @guest_gate]
    if vars["lagrange_db_loop"] == true, do: off, else: off ++ [@loop_gate]
  end

  defp off?(nil, _off), do: false
  defp off?(when_, off) when is_binary(when_), do: off?([when_], off)
  defp off?(conditions, off), do: Enum.any?(conditions, &(&1 in off))

  defp counts(leaves), do: Enum.frequencies_by(leaves, & &1.task)

  # The play a product alone ran before the host and the tenant plays: every role's main
  # tasks once with `lagrange_host_tenant` false, between the pre-tasks and post-tasks the
  # owner's play had. `single_play.tsv` holds it as resolved before the roles were split.
  defp single_play do
    for line <- File.read!(@single) |> String.split("\n", trim: true) do
      [part, role, name] = String.split(line, "\t")
      {String.to_atom(part), {if(role == "", do: nil, else: role), name}}
    end
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  describe "deployment/FR-227/S2" do
    @describetag scenario: "deployment/FR-227/S2"
    @describetag subject: "deployment/FR-227/S2"

    test "a product alone runs every task the single play ran", %{tmp_dir: root} do
      [host, tenant] = Enum.map(derived_plays("demo", root), &run/1)
      have = counts(Enum.flat_map([host, tenant], &(&1.pre ++ &1.roles ++ &1.post)))
      before = single_play()
      want = Enum.frequencies(before.pre ++ before.roles ++ before.post)

      lost = for {task, n} <- want, Map.get(have, task, 0) < n, do: task
      assert lost == []
    end

    test "a product alone runs each role's writes once", %{tmp_dir: root} do
      [host, tenant] = Enum.map(derived_plays("demo", root), &run/1)
      before = Enum.frequencies(single_play().roles)

      writes =
        for leaf <- host.roles ++ tenant.roles, not leaf.read, leaf.file not in @both, do: leaf

      twice =
        for {task, n} <- counts(writes), n > Map.get(before, task, 1), do: {task, n}

      assert twice == []
    end

    test "the host fixture plans no release, unit or product role", %{tmp_dir: root} do
      [host] = Enum.map(derived_plays("host", Path.join(root, "host")), &run/1)
      [_host, tenant] = Enum.map(derived_plays("demo", Path.join(root, "demo")), &run/1)
      files = MapSet.new(host.roles, & &1.file)

      release = [{"platform", "release_env.yml"}, {"platform", "units.yml"}]
      assert Enum.filter(release, &(&1 in files)) == []
      assert Enum.filter(files, &(elem(&1, 0) in ~w(storage escrow alerting))) == []

      product = for leaf <- tenant.roles, not leaf.read, leaf.file not in @both, do: leaf.task
      shared = for leaf <- host.roles, not leaf.read, leaf.task in product, do: leaf.task
      assert shared == []
    end
  end

  describe "deployment/FR-247 (the loop play)" do
    @describetag scenario: "deployment/FR-247/S1"
    @describetag subject: "deployment/FR-247/S1"

    defp loop_play(root), do: hd(derived_plays("loop_host", root))

    defp loop_roles(play) do
      [%{"block" => block}] = play["tasks"]

      for %{"ansible.builtin.import_role" => %{"name" => name} = role} <- block,
          do: {name, role["tasks_from"]}
    end

    test "the loop play lists the loop roles, the kernel facilities and swap of confinement alone, no firewall",
         %{tmp_dir: root} do
      assert [play] = [loop_play(root)]

      assert play["name"] == "Converge the loop host"
      assert play["hosts"] == "loop"

      assert loop_roles(play) == [
               {"base", nil},
               {"toolchain", nil},
               {"access", nil},
               {"databases", nil},
               {"confinement", "kernel_facilities"},
               {"confinement", "swap"},
               {"loop_host", nil},
               {"egress_proxy", nil},
               {"observe", nil},
               {"host_backup", nil},
               {"tenant_backup_target", nil}
             ]

      refute Enum.any?(loop_roles(play), &(elem(&1, 0) in ~w(firewall platform accounts)))
    end

    test "the loop play masks no service, serves no tenant and takes no converge lock",
         %{tmp_dir: root} do
      play = loop_play(root)

      assert play["vars"]["lagrange_masked_services"] == []
      assert play["vars"]["lagrange_restart_services"] == true
      assert play["vars"]["lagrange_host_tenant"] == false
      assert play["vars"]["lagrange_toolchain_owner"] == "root"
      assert play["vars"]["lagrange_mise_data"] == "/opt/mise"
      assert play["vars"]["lagrange_product"] == "lagrange-loop"
      refute inspect(play) =~ "converge_lock"
      refute inspect(play) =~ "host_ledger"
    end

    test "a row whose account the host lacks stops the converge in a pre-task, before any role",
         %{tmp_dir: root} do
      play = loop_play(root)

      assert [%{"ansible.builtin.include_role" => %{"name" => "loop_host", "tasks_from" => file}}] =
               play["pre_tasks"]

      assert file == "accounts_exist"
      assert File.regular?(Path.join([@roles, "loop_host/tasks", file <> ".yml"]))
      assert Map.keys(play) |> Enum.member?("pre_tasks")
    end

    test "the host and product fixtures keep the plays they had", %{tmp_dir: root} do
      assert [%{"name" => "Provision the host and its tenants"}] =
               derived_plays("host", Path.join(root, "host"))

      assert [%{"hosts" => "platform"}, %{"hosts" => "platform"}] =
               derived_plays("demo", Path.join(root, "demo"))
    end
  end

  describe "deployment/FR-296/S1" do
    @describetag scenario: "deployment/FR-296/S1"
    @describetag subject: "deployment/FR-296/S1"

    test "a loop host with a tenant row runs the host play, then the loop play",
         %{tmp_dir: root} do
      File.cp_r!(Path.join(@fixtures, "loop_host_tenant"), root)
      assert {:ok, [:host, :loop]} = LagrangeHost.Inventory.plays(LagrangeHost.load(root), root)

      assert [host, loop] = derived_plays("loop_host_tenant", root)

      assert {host["name"], host["hosts"]} == {"Provision the host and its tenants", "platform"}
      assert {loop["name"], loop["hosts"]} == {"Converge the loop host", "loop"}
    end
  end
end

defmodule LagrangeHost.HostPlaysLoopTenantTest do
  @moduledoc "`deployment/FR-296/S2`: a loop host is never another host's tenant."
  # Sync: cwd -- host.converge reads the declaration from the working directory
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  describe "deployment/FR-296/S2" do
    @describetag scenario: "deployment/FR-296/S2"
    @describetag subject: "deployment/FR-296/S2"

    test "a loop host that sets lagrange_host is refused naming it, and nothing runs",
         %{tmp_dir: root} do
      File.cp_r!(Path.join(@fixtures, "loop_host"), root)

      File.write!(
        Path.join(root, "ops/ansible/inventory/group_vars/all/host.yml"),
        "lagrange_host: box\n"
      )

      test = self()

      runner = fn exe, args, _opts ->
        send(test, {:ran, exe, args})
        {"", 0}
      end

      error =
        assert_raise ArgumentError, fn ->
          File.cd!(root, fn ->
            Mix.Tasks.Host.Converge.run(["--dry-run"],
              tools: fn _, _ -> :ok end,
              runner: runner,
              dirs: [LagrangeHost.package_roles()]
            )
          end)
        end

      assert error.message =~ "lagrange_host"
      refute_received {:ran, _exe, _args}
    end
  end
end
