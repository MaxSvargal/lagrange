# protects: a loop host declaration whose loops, watches, gates and staging would hold more of the loop cluster's connections than it keeps free is refused before any command runs, naming every figure; a host inside its budget passes (deployment/FR-376); open sessions above the computed limit raise the limit the budget counts (deployment/FR-379); each lane-gate seat's share of the cluster is the room over the seats, and a share under a gate's need is refused (deployment/FR-581)
defmodule LagrangeHost.LoopConnectionsTest do
  use ExUnit.Case, async: true

  @loop_rows "ops/ansible/inventory/group_vars/all/loop.yml"

  # The dev server's rows on 2026-11-13: two accounts of 16 turns, two watching
  # repositories, three heavy runs and a staging with a pool of 5.
  @dev_server """
  lagrange_loop_owner: {name: dev1}
  lagrange_loop_claude_accounts:
    - {name: dev1, turns: 16}
    - {name: dev2, user: dev2, turns: 16}
  lagrange_loop_heavy_runs: 3
  lagrange_loop_repos:
    - {name: lagrange, branch: main, watch: true}
    - name: resher
      branch: main
      watch: true
      serve:
        domain: resher.example.org
        port: 4950
        release: resher
        migrate: Resher.Release.migrate()
        env: {POOL_SIZE: "5"}
  """

  defp load(root, rows) do
    File.cp_r!(Path.join(__DIR__, "fixtures/loop_host"), root)
    File.write!(Path.join(root, @loop_rows), rows)
    LagrangeHost.load(root)
  end

  describe "deployment/FR-376/S1" do
    @describetag scenario: "deployment/FR-376/S1"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "the dev server's rows fit a cluster of 400", %{tmp_dir: root} do
      rows = @dev_server <> "lagrange_loop_db_max_connections: 400\n"

      assert %{kind: :loop_host} = load(root, rows)

      inputs = YamlElixir.read_from_string!(rows)

      assert %{owner: 104, turns: 32, answers: 8} =
               LagrangeHost.LoopConnections.budget(&inputs[&1])
    end

    test "the same rows with a pool of ten per run are refused naming every figure", %{
      tmp_dir: root
    } do
      rows =
        @dev_server <>
          "lagrange_loop_db_max_connections: 400\nlagrange_loop_db_run_pool: 10\n"

      error = assert_raise ArgumentError, fn -> load(root, rows) end

      for figure <- [
            "budget 477 exceeds 380",
            "the loop database 424",
            "max_connections 400",
            "reserve 20",
            "40 units (32 turns, 8 answers) x 10",
            "2 watches x 4",
            "16 for commands",
            "3 heavy runs x 16",
            "staging 5"
          ],
          do: assert(error.message =~ figure, error.message)
    end
  end

  describe "deployment/FR-376/S2" do
    @describetag scenario: "deployment/FR-376/S2"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "rows that name no figure fit the cluster the role makes", %{tmp_dir: root} do
      assert %{kind: :loop_host} =
               load(root, """
               lagrange_loop_owner: {name: dev1}
               lagrange_loop_claude_accounts:
                 - {name: dev1}
                 - {name: dev2}
               lagrange_loop_repos:
                 - {name: lagrange, branch: main, watch: true}
               """)
    end

    test "the dev server's rows on the default cluster pass, and with 64 turns they are refused",
         %{tmp_dir: root} do
      assert %{kind: :loop_host} = load(Path.join(root, "a"), @dev_server)

      rows = String.replace(@dev_server, "turns: 16", "turns: 32")
      error = assert_raise ArgumentError, fn -> load(Path.join(root, "b"), rows) end
      assert error.message =~ "lagrange_loop_db_max_connections", error.message
    end
  end

  describe "deployment/FR-376/S3" do
    @describetag scenario: "deployment/FR-376/S3"

    test "a serve without POOL_SIZE counts Ecto's default of ten" do
      inputs = %{
        "lagrange_loop_claude_accounts" => [%{"name" => "dev1", "turns" => 4}],
        "lagrange_loop_repos" => [
          %{"name" => "shop", "serve" => %{"env" => %{}}},
          %{"name" => "web", "serve" => %{"env" => %{"POOL_SIZE" => 3}}}
        ]
      }

      assert %{staging: 13, owner: 24} = LagrangeHost.LoopConnections.budget(&inputs[&1])
    end
  end

  # One account of 16 turns, no watch and no staging: a loop database of 48.
  # `rows` lane-gate rows of `per_row` seats each (deployment/FR-581).
  defp gate_rows(rows, per_row) do
    repos =
      Enum.map_join(1..rows, fn n -> "  - {name: repo#{n}, branch: main, prepush: true}\n" end)

    """
    lagrange_loop_owner: {name: dev1}
    lagrange_loop_claude_accounts:
      - {name: dev1, turns: 16}
    lagrange_loop_lane_gate_seats: #{per_row}
    lagrange_loop_repos:
    """ <> repos
  end

  defp share(rows) do
    inputs = YamlElixir.read_from_string!(rows)
    LagrangeHost.LoopConnections.gate_share(&inputs[&1])
  end

  describe "deployment/FR-581/S1" do
    @describetag scenario: "deployment/FR-581/S1"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "the defaults give each of two seats 66", %{tmp_dir: root} do
      rows = gate_rows(1, 2)
      assert %{kind: :loop_host} = load(root, rows)

      inputs = YamlElixir.read_from_string!(rows)

      assert %{owner: 48, max_connections: 200, reserve: 20, staging: 0} =
               LagrangeHost.LoopConnections.budget(&inputs[&1])

      assert share(rows) == 66
    end
  end

  describe "deployment/FR-581/S2" do
    @describetag scenario: "deployment/FR-581/S2"

    test "a second repository's seats divide the same cluster" do
      assert share(gate_rows(2, 2)) == 33
      assert share(gate_rows(2, 2) <> "lagrange_loop_lane_gate_db_connections: 12\n") == 12
    end

    test "a row without prepush or with lane_gate false has no seats, one with lane_gate true has" do
      rows =
        gate_rows(1, 2) <>
          "  - {name: watched, branch: main, prepush: true, lane_gate: false}\n" <>
          "  - {name: plain, branch: main}\n" <>
          "  - {name: gated, branch: main, lane_gate: true}\n"

      assert share(rows) == 33
    end
  end

  describe "deployment/FR-581/S3" do
    @describetag scenario: "deployment/FR-581/S3"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "a share under a gate's need is refused naming every figure", %{tmp_dir: root} do
      rows = gate_rows(2, 3) <> "lagrange_loop_db_max_connections: 100\n"

      error = assert_raise ArgumentError, fn -> load(root, rows) end

      for figure <- [
            "share of the loop cluster's connections is 5, under the need of 16",
            "max_connections 100",
            "reserve 20",
            "the loop database 48",
            "staging 0",
            "over 6 seats",
            "lagrange_loop_db_max_connections"
          ],
          do: assert(error.message =~ figure, error.message)
    end

    test "an inventory share is the operator's and is not refused", %{tmp_dir: root} do
      rows =
        gate_rows(2, 3) <>
          "lagrange_loop_db_max_connections: 100\nlagrange_loop_lane_gate_db_connections: 12\n"

      assert %{kind: :loop_host} = load(root, rows)
      assert share(rows) == 12
    end
  end

  describe "deployment/FR-379/S3" do
    @describetag scenario: "deployment/FR-379/S3"

    test "open sessions above the computed limit raise the limit the budget counts" do
      inputs = %{"lagrange_loop_claude_accounts" => [%{"name" => "dev1", "turns" => 4}]}

      assert %{owner: 24} = LagrangeHost.LoopConnections.budget(&inputs[&1])
      assert %{owner: 24} = LagrangeHost.LoopConnections.budget(&inputs[&1], 4)
      assert %{owner: 260, budget: budget} = LagrangeHost.LoopConnections.budget(&inputs[&1], 240)
      assert budget == 260 + 2 * 16
    end
  end

  # One account of 16 turns, no staging, one lane-gate row of the role's 2 seats.
  @one_row """
  lagrange_loop_owner: {name: dev1}
  lagrange_loop_claude_accounts:
    - {name: dev1, turns: 16}
  lagrange_loop_repos:
    - {name: demo, branch: develop, prepush: true}
  """

  describe "deployment/FR-581/S1 from the role inputs" do
    @describetag scenario: "deployment/FR-581/S1"

    test "the defaults give one row's two seats 66" do
      inputs = YamlElixir.read_from_string!(@one_row)

      assert %{owner: 48} = LagrangeHost.LoopConnections.budget(&inputs[&1])
      assert LagrangeHost.LoopConnections.gate_share(&inputs[&1]) == 66
    end
  end

  describe "deployment/FR-581/S2 from the role inputs" do
    @describetag scenario: "deployment/FR-581/S2"

    test "a second repository's seats divide the same cluster, and the inventory's figure replaces it" do
      inputs =
        YamlElixir.read_from_string!(
          @one_row <> "  - {name: second, branch: develop, lane_gate: true}\n"
        )

      assert LagrangeHost.LoopConnections.gate_share(&inputs[&1]) == 33

      pinned = Map.put(inputs, "lagrange_loop_lane_gate_db_connections", 12)
      assert LagrangeHost.LoopConnections.gate_share(&pinned[&1]) == 12
    end

    test "a row with lane_gate: false and the heavy runs as the floor of the seats" do
      inputs =
        YamlElixir.read_from_string!(
          @one_row <> "  - {name: off, branch: develop, prepush: true, lane_gate: false}\n"
        )

      assert LagrangeHost.LoopConnections.gate_share(&inputs[&1]) == 66

      wide = Map.put(inputs, "lagrange_loop_heavy_runs", 4)
      assert LagrangeHost.LoopConnections.gate_share(&wide[&1]) == 33
    end
  end

  describe "deployment/FR-581/S3 from the role inputs" do
    @describetag scenario: "deployment/FR-581/S3"
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "a share under a gate's need is refused naming each figure", %{tmp_dir: root} do
      rows =
        @one_row <>
          "lagrange_loop_lane_gate_seats: 6\nlagrange_loop_db_max_connections: 100\n"

      error = assert_raise ArgumentError, fn -> load(root, rows) end

      for figure <- [
            "is 5, under the need of 16",
            "the loop database 48",
            "reserve 20",
            "over 6 seats",
            "lagrange_loop_db_max_connections"
          ],
          do: assert(error.message =~ figure, error.message)
    end

    test "an inventory figure is the operator's, and is not refused", %{tmp_dir: root} do
      rows =
        @one_row <>
          "lagrange_loop_lane_gate_seats: 6\nlagrange_loop_db_max_connections: 100\n" <>
          "lagrange_loop_lane_gate_db_connections: 5\n"

      assert %{kind: :loop_host} = load(root, rows)
    end
  end
end
