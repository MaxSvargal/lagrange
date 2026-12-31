# protects: coding-loop/FR-12494 and coding-loop/FR-12495: a host whose profile says so checks each
# task by its own tests, a task without a Verify command by the test files it names and changed.
defmodule Lagrange.Loop.TaskOwnTestsTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, HostProfile, TaskVerify}

  defp profile!(text), do: File.write!(LagrangeTestKit.Env.get("LAGRANGE_LOOP_HOST"), text)

  defp product!(dir, config),
    do:
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: config,
        gate_default: true,
        files: %{"test/shop/named_test.exs" => "a\n", "test/shop/other_test.exs" => "b\n"}
      )

  # The commands a check ran, each answered with `status`.
  defp ran(root, text, status) do
    test = self()

    execute = fn command, ^root, _env ->
      send(test, {:ran, command})
      {"1 test, 1 failure", status}
    end

    check = TaskVerify.run(root, %{text: text}, execute: execute)
    {check, flush()}
  end

  defp flush do
    receive do
      {:ran, command} -> [command | flush()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-12494/S1"
  test "the profile's mode stands where the repository keeps the default", %{dir: dir} do
    root = product!(dir, "[]")
    assert Config.load(root)[:task_gate] == :async

    profile!("[task_gate: :end]")
    assert Config.load(root)[:task_gate] == :end
    assert Config.load(root)[:finish_gate] == "prepush"
  end

  @tag scenario: "coding-loop/FR-12494/S2"
  test "a repository that names the gate in the slot keeps it", %{dir: dir} do
    profile!("[task_gate: :end]")
    assert Config.load(product!(dir, "[task_gate: :sync]"))[:task_gate] == :sync
  end

  @tag scenario: "coding-loop/FR-12494/S3"
  test "a profile with another mode is refused by its key", %{dir: dir} do
    profile!("[task_gate: :never]")
    assert {:error, reason} = HostProfile.load(dir)
    assert reason =~ "`task_gate`"
  end

  @tag scenario: "coding-loop/FR-12495/S1"
  test "a task without a command runs the files it names and its turn changed", %{dir: dir} do
    root = product!(dir, "[]")
    write!(root, "test/shop/new_test.exs", "c\n")

    text = """
    1.1 One. Проверка: `test/shop/named_test.exs`, `test/shop/gone_test.exs`
      Fault-injection: lib/a.ex:1 -- broke
      Caught-by: test/shop/other_test.exs:3 -- went red
    """

    assert {%{passed: true}, ["mix lagrange.focus " <> files]} = ran(root, text, 0)
    assert files == "test/shop/named_test.exs test/shop/new_test.exs"
  end

  @tag scenario: "coding-loop/FR-12495/S2"
  test "a red file blocks the task, a run without a verdict does not", %{dir: dir} do
    root = product!(dir, "[]")
    text = "1.1 One. Проверка: `test/shop/named_test.exs`"

    assert {%{passed: false, failing: ["verify"], findings: [finding]}, _} = ran(root, text, 2)
    assert finding.message =~ "1 test, 1 failure"

    for status <- [75, 124], do: assert({%{passed: true}, [_]} = ran(root, text, status))
  end

  @tag scenario: "coding-loop/FR-12495/S3"
  test "a Verify command is the check of its task on its own", %{dir: dir} do
    root = product!(dir, "[]")
    text = "1.1 One. Verify: `mix test test/shop/other_test.exs` beside test/shop/named_test.exs"
    assert {%{passed: true}, ["mix test test/shop/other_test.exs"]} = ran(root, text, 0)
    assert {%{passed: false}, [_]} = ran(root, text, 124)
  end
end
