defmodule Ops.TierInputsTest do
  use ExUnit.Case, async: true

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
      Ops.TierLanes.gate([], [tier])
    end

    assert [{:fixture_docker, _lane}] =
             Ops.TierLanes.gate([], [Keyword.put(tier, :inputs, %{@dir => []})])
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
