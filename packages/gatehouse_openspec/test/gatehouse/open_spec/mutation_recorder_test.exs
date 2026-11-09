defmodule Gatehouse.OpenSpec.MutationRecorderTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.Mutation.{Mutant, Report}
  alias Gatehouse.OpenSpec.MutationRecorder

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks """
  ## 1. Limits

  - [x] 1.1 Add the module.

  ## 2. Behaviour

  - [ ] 2.1 Grade adults.
    Verify: the adult test passes.
  - [ ] 2.2 Label sizes.
  """

  @killed %Mutant{
    id: "m1",
    file: "lib/demo/limits.ex",
    line: 4,
    module: Demo.Limits,
    function: {:adult?, 1},
    operator: :comparison,
    from: ">=",
    to: ">",
    outcome: :killed,
    caught_by: %{file: "test/demo/limits_test.exs", line: 7, test: "an adult is 18"}
  }

  @survivor %Mutant{
    @killed
    | id: "m2",
      line: 9,
      function: {:label, 1},
      from: "<",
      to: "<=",
      outcome: :survived,
      caught_by: nil
  }

  setup %{tmp_dir: root} do
    put(root, "openspec/changes/demo/.openspec.yaml", "status: in-progress\n")
    put(root, "openspec/changes/demo/tasks.md", @tasks)
    %{tasks: Path.join(root, "openspec/changes/demo/tasks.md")}
  end

  defp block(tasks, id) do
    [head | rest] =
      tasks
      |> File.read!()
      |> String.split("\n")
      |> Enum.drop_while(&(not String.starts_with?(&1, "- [") or not (&1 =~ " #{id} ")))

    [
      head
      | Enum.take_while(
          rest,
          &(not String.starts_with?(&1, "- [") and not String.starts_with?(&1, "#"))
        )
    ]
  end

  @tag subject: "verification/FR-025/a-killed-mutant-is-written-under"

  test "a killed mutant is written under its task", %{tasks: tasks} do
    assert :ok = MutationRecorder.write(tasks, "2.1", @killed)

    assert block(tasks, "2.1") == [
             "- [ ] 2.1 Grade adults.",
             "  Verify: the adult test passes.",
             "  Fault-injection: lib/demo/limits.ex -- comparison `>=` -> `>` in Demo.Limits.adult?/1, line 4",
             "  Caught-by: test/demo/limits_test.exs:7 -- \"an adult is 18\""
           ]
  end

  @tag subject: "verification/FR-025/recording-a-task-twice-leaves-one"

  test "recording a task twice leaves one record and the other tasks untouched", %{tasks: tasks} do
    assert :ok = MutationRecorder.write(tasks, "2.1", @killed)
    assert :ok = MutationRecorder.write(tasks, "2.1", @killed)

    lines = block(tasks, "2.1")
    assert Enum.count(lines, &(&1 =~ "Fault-injection:")) == 1
    assert Enum.count(lines, &(&1 =~ "Caught-by:")) == 1
    assert block(tasks, "2.2") == ["- [ ] 2.2 Label sizes.", ""]
  end

  @tag subject: "verification/FR-025/a-survivor-or-an-unknown-task"

  test "a survivor or an unknown task writes nothing", %{tasks: tasks} do
    assert {:error, :not_killed} = MutationRecorder.write(tasks, "2.1", @survivor)
    assert {:error, :no_task} = MutationRecorder.write(tasks, "9.9", @killed)
    assert File.read!(tasks) == @tasks
  end

  @tag subject: "verification/FR-026/a-survivor-is-accepted-under-a"

  test "a survivor is accepted under a task with its reason, and never without one", %{
    tasks: tasks
  } do
    assert {:error, :reason_required} = MutationRecorder.accept(tasks, "2.2", @survivor, "  ")
    assert File.read!(tasks) == @tasks

    assert :ok = MutationRecorder.accept(tasks, "2.2", @survivor, "decoration")
    [line] = tasks |> block("2.2") |> Enum.filter(&(&1 =~ "Survivor-accepted:"))
    assert line =~ "lib/demo/limits.ex:9 -- comparison"
    assert line =~ "decoration"
  end

  @tag subject: "verification/FR-026/a-survivor-becomes-an-open-task"

  test "a survivor becomes an open task under a Survivors section", %{tasks: tasks} do
    assert {:ok, "3.1"} = MutationRecorder.to_task(tasks, @survivor, "mix mutate")
    assert {:ok, "3.2"} = MutationRecorder.to_task(tasks, @survivor, "mix mutate")

    body = File.read!(tasks)
    assert body =~ "## 3. Survivors"
    assert body =~ "- [ ] 3.1 Kill the survivor at lib/demo/limits.ex:9 comparison"
    assert body =~ "Verify: mix mutate --function Demo.Limits.label/1 kills it."
  end

  test "the recorder takes the CLI's flags against the change's tasks", %{
    tmp_dir: root,
    tasks: tasks
  } do
    report = %Report{root: root, mutants: [@killed, @survivor]}

    capture_io(fn ->
      assert :ok = MutationRecorder.record(report, record: "demo/2.1")

      assert :ok =
               MutationRecorder.record(report, accept: "demo/2.2", mutant: "m2", reason: "noise")

      assert :ok = MutationRecorder.record(report, to_task: "demo")
    end)

    body = File.read!(tasks)
    assert body =~ "Caught-by: test/demo/limits_test.exs:7"
    assert body =~ "Survivor-accepted: lib/demo/limits.ex:9"
    assert body =~ "Verify: mix gatehouse.mutate --function"
  end

  test "bad flags are refused before a run" do
    assert {:error, "--accept needs --mutant and --reason"} =
             MutationRecorder.validate(accept: "demo/2.2")

    assert {:error, "--record takes CHANGE/TASK" <> _} = MutationRecorder.validate(record: "demo")
    assert :ok = MutationRecorder.validate(record: "demo/2.1", to_task: "demo")
  end

  test "a target with no tasks.md is a usage error", %{tmp_dir: root} do
    assert_raise Mix.Error, ~r/no tasks.md/, fn ->
      MutationRecorder.record(%Report{root: root, mutants: []}, record: "gone/1.1")
    end
  end
end
