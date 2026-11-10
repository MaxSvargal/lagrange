defmodule Ops.TierInputsTest do
  use ExUnit.Case, async: true

  # protects: a Molecule test file keys over its own scenario's inputs and no other scenario's role (testing/FR-1072)

  alias Gatehouse.Tests.{Closure, Settings, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @dir "packages/lagrange_host"
  @test "packages/lagrange_host/test/scenario_test.exs"
  @role "packages/lagrange_host/priv/ansible/roles/base/tasks/main.yml"
  @globs ["packages/lagrange_host/priv/ansible/**"]
  @lane {"tier-integration_docker-host", @dir, ["--only", "integration_docker"], []}

  setup %{tmp_dir: root} do
    put(root, "mix.lock", "%{}\n")
    put(root, "docs/notes.md", "notes\n")
    put(root, @role, "- name: base\n")
    put(root, "packages/lagrange_host/lib/lagrange_host.ex", "defmodule LagrangeHost do\nend\n")

    put(root, @test, """
    defmodule LagrangeHost.ScenarioTest do
      use ExUnit.Case
      @moduletag :integration_docker
      test "converges", do: assert(LagrangeHost)
    end
    """)

    %{root: root, passes: Path.join(root, "store/lagrange-test-passes")}
  end

  defp put(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp graph(root) do
    settings =
      Settings.build(root,
        sources: ["packages/*/lib/**/*.ex"],
        tests: ["packages/*/test/**/*_test.exs"],
        globals: ["mix.lock"],
        app_depth: 2
      )

    Closure.build(root, settings: settings, ports: %{})
  end

  defp record_passing(root, passes, inputs) do
    [{_, _, _, env}] = Ops.Lanes.due_tier(@lane, inputs, graph(root), passes)
    %{store: store, keys: keys} = env |> Map.new() |> Map.fetch!("GATEHOUSE_TEST_PASSES") |> run()
    Enum.each(Map.values(keys), &Store.record(store, &1))
  end

  defp run(file), do: file |> File.read!() |> :erlang.binary_to_term()

  @play_lane {"tier-local_play-host", @dir, ["--only", "local_play"], []}
  @play_inputs ["packages/lagrange_host/priv/**"]

  defp play_tree(root) do
    put(root, "packages/lagrange_host/lib/lagrange_host/molecule.ex", """
    defmodule LagrangeHost.Molecule do
    end
    """)

    put(root, "packages/lagrange_host/test/repo_play_test.exs", """
    defmodule LagrangeHost.RepoPlayTest do
      use ExUnit.Case
      @moduletag :local_play
      test "converges", do: assert(LagrangeHost)
    end
    """)

    [{_, _, _, env}] = Ops.Lanes.due_tier(@play_lane, @play_inputs, graph(root), passes(root))
    %{store: store, keys: keys} = env |> Map.new() |> Map.fetch!("GATEHOUSE_TEST_PASSES") |> run()
    Enum.each(Map.values(keys), &Store.record(store, &1))
  end

  defp passes(root), do: Path.join(root, "store/lagrange-test-passes")

  @tag scenario: "testing/FR-1188/S1"
  test "testing/FR-1188/S1 a lib change outside a play's closure runs no local play", %{
    root: root
  } do
    play_tree(root)

    put(
      root,
      "packages/lagrange_host/lib/lagrange_host/molecule.ex",
      "defmodule LagrangeHost.Molecule do\n  def x, do: 1\nend\n"
    )

    assert Ops.Lanes.due_tier(@play_lane, @play_inputs, graph(root), passes(root)) == []
  end

  @tag scenario: "testing/FR-1188/S2"
  test "testing/FR-1188/S2 a role change runs the host lane with --only local_play", %{root: root} do
    play_tree(root)

    put(
      root,
      "packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml",
      "- name: repo\n"
    )

    assert [{"tier-local_play-host", @dir, ["--only", "local_play" | files], _}] =
             Ops.Lanes.due_tier(@play_lane, @play_inputs, graph(root), passes(root))

    assert files == ["test/repo_play_test.exs"]
  end

  @ansible "packages/lagrange_host/priv/ansible"

  # A host package's Ansible tree with two scenarios: `cohost` reaches `shared` by `roles:` and
  # `viainc` by `include_role` alone, `escrow` reaches `shared` and `escrowkit`. No container.
  defp ansible_tree(root) do
    put(root, @ansible <> "/roles/roles.exs", "%{roles: []}\n")
    put(root, @ansible <> "/group_vars/all/main.yml", "lagrange_x: 1\n")
    put(root, @ansible <> "/tools.pin", "ANSIBLE_CORE=2.18.6\n")

    for role <- ~w(shared viainc escrowkit stray) do
      put(
        root,
        "#{@ansible}/roles/#{role}/tasks/main.yml",
        "- name: #{role}\n  ansible.builtin.ping:\n"
      )
    end

    put(root, @ansible <> "/roles/viainc/templates/unit.j2", "unit\n")

    put(root, @ansible <> "/molecule/cohost/converge.yml", """
    - hosts: all
      roles: [shared]
      tasks:
        - ansible.builtin.include_role:
            name: viainc
    """)

    put(root, @ansible <> "/molecule/escrow/converge.yml", """
    - hosts: all
      roles:
        - shared
        - role: escrowkit
    """)

    put(root, "packages/lagrange_host/priv/molecule/Dockerfile.molecule", "FROM scratch\n")
    put(root, "packages/lagrange_host/priv/bin/render.sh", "#!/bin/sh\n")
    put(root, "services.env", "LAGRANGE_X=1\n")
  end

  defp touches?({:ok, globs}, path), do: Gatehouse.Glob.match?(globs, path)

  @tag scenario: "testing/FR-1072/S1"
  test "testing/FR-1072/S1 a role only escrow reaches is no input of cohost", %{root: root} do
    ansible_tree(root)
    role = @ansible <> "/roles/escrowkit/tasks/main.yml"

    assert touches?(LagrangeHost.Molecule.inputs(root, "escrow"), role)
    refute touches?(LagrangeHost.Molecule.inputs(root, "cohost"), role)

    refute touches?(
             LagrangeHost.Molecule.inputs(root, "cohost"),
             @ansible <> "/roles/stray/tasks/main.yml"
           )

    refute touches?(
             LagrangeHost.Molecule.inputs(root, "cohost"),
             @ansible <> "/molecule/escrow/converge.yml"
           )
  end

  @tag scenario: "testing/FR-1072/S2"
  test "testing/FR-1072/S2 a role reached by include_role alone is an input", %{root: root} do
    ansible_tree(root)
    template = @ansible <> "/roles/viainc/templates/unit.j2"

    assert touches?(LagrangeHost.Molecule.inputs(root, "cohost"), template)
    refute touches?(LagrangeHost.Molecule.inputs(root, "escrow"), template)
  end

  @tag scenario: "testing/FR-1072/S3"
  test "testing/FR-1072/S3 a file under no role is an input of every scenario", %{root: root} do
    ansible_tree(root)

    for scenario <- ~w(cohost escrow),
        file <- ["group_vars/all/main.yml", "tools.pin", "roles/roles.exs"] do
      assert touches?(LagrangeHost.Molecule.inputs(root, scenario), "#{@ansible}/#{file}")
    end
  end

  test "the harness a scenario runs in is an input of every scenario", %{root: root} do
    ansible_tree(root)

    for scenario <- ~w(cohost escrow),
        file <- ~w(packages/lagrange_host/priv/molecule/Dockerfile.molecule
                   packages/lagrange_host/priv/bin/render.sh services.env) do
      assert touches?(LagrangeHost.Molecule.inputs(root, scenario), file)
    end
  end

  test "a name no package keeps as a scenario has no inputs", %{root: root} do
    ansible_tree(root)
    assert :error == LagrangeHost.Molecule.inputs(root, "nope")
  end

  @scenario_inputs {:scenario, @globs}
  @cohost "packages/lagrange_host/test/host_cohost_molecule_test.exs"
  @escrow "packages/lagrange_host/test/host_escrow_molecule_test.exs"
  @stray "packages/lagrange_host/test/host_named_by_env_molecule_test.exs"

  # A checkout under `base` with both Molecule files, one that names its scenario by the
  # environment, and the setup's file that runs no scenario.
  defp checkout(base, name) do
    root = Path.join(base, name)
    put(root, "mix.lock", "%{}\n")
    put(root, "packages/lagrange_host/lib/lagrange_host.ex", "defmodule LagrangeHost do\nend\n")
    put(root, "packages/lagrange_host/test/scenario_test.exs", File.read!(Path.join(base, @test)))
    ansible_tree(root)

    for {file, call} <- [
          {@cohost, ~s|LagrangeHost.Molecule.run(%{}, "/", "cohost")|},
          {@escrow, ~s|LagrangeHost.Molecule.run(%{}, "/", "escrow", runner: nil)|},
          {@stray, ~s|LagrangeHost.Molecule.run(%{}, "/", System.get_env("SCENARIO"))|}
        ] do
      put(root, file, """
      defmodule #{Macro.camelize(Path.basename(file, ".exs"))} do
        use ExUnit.Case
        @moduletag :integration_docker
        test "converges", do: assert(#{call})
      end
      """)
    end

    root
  end

  defp planned(root, passes) do
    case Ops.Lanes.due_tier(@lane, @scenario_inputs, graph(root), passes) do
      [] -> []
      [{_, @dir, ["--only", "integration_docker" | files], _}] -> Enum.sort(files)
    end
  end

  defp stamp(root, rel), do: put(root, rel, File.read!(Path.join(root, rel)) <> "# changed\n")

  defp test_file(path), do: Path.relative_to(path, @dir)

  defp git(root, args) do
    identity = [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.test",
      "-c",
      "commit.gpgsign=false"
    ]

    {_, 0} = System.cmd("git", identity ++ args, cd: root, stderr_to_stdout: true)
  end

  @tag scenario: "testing/FR-1072/S1"
  test "testing/FR-1072/S1 a role only escrow reaches makes the escrow file due and not cohost",
       %{
         root: root,
         passes: passes
       } do
    lane = checkout(root, "lane")
    record_passing(lane, passes, @scenario_inputs)
    assert [] == planned(lane, passes)

    stamp(lane, @ansible <> "/roles/escrowkit/tasks/main.yml")

    due = planned(lane, passes)
    assert test_file(@escrow) in due
    refute test_file(@cohost) in due
  end

  @tag scenario: "testing/FR-1072/S2"
  test "testing/FR-1072/S2 a template of a role reached by include_role makes the scenario due",
       %{
         root: root,
         passes: passes
       } do
    lane = checkout(root, "lane")
    record_passing(lane, passes, @scenario_inputs)

    stamp(lane, @ansible <> "/roles/viainc/templates/unit.j2")

    due = planned(lane, passes)
    assert test_file(@cohost) in due
    refute test_file(@escrow) in due
  end

  @tag scenario: "testing/FR-1072/S3"
  test "testing/FR-1072/S3 a group_vars file makes every Molecule file due", %{
    root: root,
    passes: passes
  } do
    lane = checkout(root, "lane")
    record_passing(lane, passes, @scenario_inputs)

    stamp(lane, @ansible <> "/group_vars/all/main.yml")

    assert Enum.all?([@cohost, @escrow], &(test_file(&1) in planned(lane, passes)))
  end

  @tag scenario: "testing/FR-1072/S4"
  test "testing/FR-1072/S4 a lane's pass holds on a merge that moved only roles it does not reach",
       %{
         root: root,
         passes: passes
       } do
    lane = checkout(root, "lane")
    record_passing(lane, passes, @scenario_inputs)

    # The merge: the lane's tree, then what `main` changed since, in another checkout.
    merged = checkout(root, "merged")
    git(merged, ["init", "-q", "-b", "main"])
    git(merged, ["add", "-A"])
    git(merged, ["commit", "-q", "-m", "lane"])
    stamp(merged, @ansible <> "/roles/escrowkit/tasks/main.yml")
    git(merged, ["commit", "-q", "-am", "main"])

    due = planned(merged, passes)
    refute test_file(@cohost) in due
    assert test_file(@escrow) in due
  end

  @tag scenario: "testing/FR-1072/S5"
  test "testing/FR-1072/S5 a file with no literal scenario name is due on any fallback change", %{
    root: root,
    passes: passes
  } do
    lane = checkout(root, "lane")
    record_passing(lane, passes, @scenario_inputs)

    stamp(lane, @ansible <> "/roles/stray/tasks/main.yml")

    due = planned(lane, passes)
    assert test_file(@stray) in due
    assert "test/scenario_test.exs" in due
    refute test_file(@cohost) in due
  end

  test "a Molecule file of a scenario no package keeps keys over the fallback", %{
    root: root,
    passes: passes
  } do
    lane = checkout(root, "lane")
    path = Path.join(lane, @cohost)
    File.write!(path, String.replace(File.read!(path), "cohost", "missing"))
    record_passing(lane, passes, @scenario_inputs)

    stamp(lane, @ansible <> "/roles/stray/tasks/main.yml")

    assert test_file(@cohost) in planned(lane, passes)
  end

  @tag scenario: "testing/FR-1041/S1"
  test "testing/FR-1041/S1 a role edit makes the host tier due", %{root: root, passes: passes} do
    record_passing(root, passes, @globs)
    assert [] == Ops.Lanes.due_tier(@lane, @globs, graph(root), passes)

    put(root, @role, "- name: base, changed\n")

    assert [{_, @dir, ["--only", "integration_docker", "test/scenario_test.exs"], _}] =
             Ops.Lanes.due_tier(@lane, @globs, graph(root), passes)
  end

  @tag scenario: "testing/FR-1041/S2"
  test "testing/FR-1041/S2 a docs edit leaves the host tier recorded", %{
    root: root,
    passes: passes
  } do
    record_passing(root, passes, @globs)
    put(root, "docs/notes.md", "notes, changed\n")

    assert [] == Ops.Lanes.due_tier(@lane, @globs, graph(root), passes)

    assert_received {:mix_shell, :info,
                     ["tier-integration_docker-host: 1 tagged files, every one recorded passing"]}
  end

  @tag scenario: "testing/FR-1041/S3"
  test "testing/FR-1041/S3 a gate tier with no inputs fails the plan, naming it" do
    tier = [tag: :fixture_docker, lane: {:gate, [@dir]}, lane_os: nil, lane_env: []]

    assert_raise ArgumentError, ~r/tier fixture_docker declares no inputs: for #{@dir}/, fn ->
      LagrangeTestKit.Lanes.gate([], [tier])
    end

    assert [{:fixture_docker, _lane}] =
             LagrangeTestKit.Lanes.gate([], [Keyword.put(tier, :inputs, %{@dir => []})])
  end

  @tag scenario: "testing/FR-1041/S4"
  test "testing/FR-1041/S4 a tier declaring :all runs every tagged file", %{
    root: root,
    passes: passes
  } do
    record_passing(root, passes, :all)

    assert [{_, @dir, ["--only", "integration_docker", "test/scenario_test.exs"], _}] =
             Ops.Lanes.due_tier(@lane, :all, graph(root), passes)
  end
end
