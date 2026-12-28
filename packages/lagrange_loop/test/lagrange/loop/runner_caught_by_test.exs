# protects: verification/FR-10453 the runner's task gate runs a tick's Caught-by file and task_ledger refuses the tick unless it ran green
defmodule Lagrange.Loop.RunnerCaughtByTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.TaskLedger

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
  @tasks "openspec/changes/c/tasks.md"

  defp root!(dir),
    do: repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: @config, gate_default: true)

  # The guards are the real task_ledger over the slot, run as the agent with the runner's env.
  defp guard(test) do
    fn dir, opts ->
      file = :proplists.get_value("GATEHOUSE_TASK_GATE", opts[:env] || [], nil)
      send(test, {:gate_result, file && TaskLedger.gate_result(gate_result: file)})

      case TaskLedger.run(dir,
             base: "main",
             openspec_root: "openspec",
             actor: :agent,
             gate_result: file
           ) do
        :ok ->
          %{check(dir) | passed: true, findings: [], failing: []}

        {_, message} ->
          %{
            check(dir)
            | passed: false,
              failing: ["task_ledger"],
              findings: [
                %{
                  step: "task_ledger",
                  file: @tasks,
                  line: nil,
                  message: message,
                  fix: nil,
                  owner: :agent
                }
              ]
          }
      end
    end
  end

  defp edit do
    %{
      write: %{
        "lib/a.ex" => "a",
        "test/a_test.exs" => "a",
        @tasks =>
          tasks(["1.1 One"]) <>
            "  Fault-injection: lib/a.ex -- a broken\n  Caught-by: test/a_test.exs:1 -- \"a\"\n"
      }
    }
  end

  defp focus(test, status) do
    fn _dir, paths ->
      send(test, {:focus, paths})
      status
    end
  end

  @tag scenario: "verification/FR-10453/S4"
  test "a tick whose Caught-by file ran green in the front check closes", %{dir: dir} do
    test = self()

    {{:ok, :converged, loop}, _} =
      run_loop(root!(dir), ["c"], [edit()], guard: guard(test), focus: focus(test, 0))

    assert_received {:focus, ["test/a_test.exs"]}
    assert_received {:gate_result, ["test/a_test.exs"]}
    assert Enum.map(events(loop, "closed"), & &1.data["task"]) == ["1.1"]
  end

  @tag scenario: "verification/FR-10453/S5"
  test "a tick whose Caught-by file failed in the front check does not close", %{dir: dir} do
    test = self()

    {{:ok, _outcome, loop}, _} =
      run_loop(root!(dir), ["c"], [edit()], guard: guard(test), focus: focus(test, 1))

    assert_received {:focus, ["test/a_test.exs"]}
    assert_received {:gate_result, []}
    assert events(loop, "closed") == []
  end

  defp cites(paths) do
    records = Enum.map_join(paths, "", &"  Caught-by: #{&1} -- \"a\"\n")

    %{
      write: %{
        "lib/a.ex" => "a",
        @tasks => tasks(["1.1 One"]) <> "  Fault-injection: lib/a.ex -- a broken\n" <> records
      }
    }
  end

  defp outside!(dir) do
    repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
      config: @config,
      gate_default: true,
      files: %{"test/green_test.exs" => "g", "test/red_test.exs" => "r"}
    )
  end

  # Only a run of `test/green_test.exs` files alone is green.
  defp by_file(test) do
    fn _dir, paths ->
      send(test, {:focus, paths})
      if Enum.all?(paths, &(&1 =~ "green")), do: 0, else: 1
    end
  end

  @tag scenario: "verification/FR-10453/S6"
  test "a tick citing a green test outside its diff closes; a red or a missing one is refused", %{
    dir: dir
  } do
    test = self()

    for {name, cited, closed} <- [
          {"green", ["test/green_test.exs"], ["1.1"]},
          {"red", ["test/red_test.exs"], []},
          {"missing", ["test/missing_green_test.exs"], []}
        ] do
      {{:ok, _outcome, loop}, _} =
        run_loop(outside!(Path.join(dir, name)), ["c"], [cites(cited)],
          guard: guard(test),
          focus: by_file(test)
        )

      assert Enum.map(events(loop, "closed"), & &1.data["task"]) == closed, name
    end
  end

  @tag scenario: "verification/FR-10453/S7"
  test "a red or missing file leaves the green one cited beside it proven", %{dir: dir} do
    test = self()
    cited = ["test/green_test.exs", "test/red_test.exs", "test/missing_green_test.exs"]

    {{:ok, _outcome, loop}, _} =
      run_loop(outside!(dir), ["c"], [cites(cited)], guard: guard(test), focus: by_file(test))

    assert_received {:gate_result, ["test/green_test.exs"]}
    assert events(loop, "closed") == []
  end

  @tag scenario: "verification/FR-10453/S8"
  test "a tick closes beside an earlier one its branch holds and main does not", %{dir: dir} do
    test = self()

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}},
        config: @config,
        gate_default: true
      )

    record =
      &"  Fault-injection: lib/#{&1}.ex -- broken\n  Caught-by: test/#{&1}_test.exs -- \"a\"\n"

    first = "One\n" <> record.("a") <> "- [ ] 1.2 Two\n"

    steps = [
      %{
        write: %{
          "lib/a.ex" => "a",
          "test/a_test.exs" => "a",
          @tasks => "## 1. Work\n\n- [ ] 1.1 " <> first
        }
      },
      %{
        write: %{
          "lib/b.ex" => "b",
          "test/b_test.exs" => "b",
          @tasks => "## 1. Work\n\n- [x] 1.1 " <> first <> record.("b")
        }
      }
    ]

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], steps, guard: guard(test), focus: focus(test, 0))

    assert_received {:gate_result, ["test/a_test.exs"]}
    assert_received {:gate_result, ["test/b_test.exs"]}
    assert Enum.map(events(loop, "closed"), & &1.data["task"]) == ["1.1", "1.2"]
  end
end
