defmodule Gatehouse.OpenSpec.CaughtByAssertionTest do
  # protects: verification/FR-9149 a task commit refuses a fault plan whose Caught-by test has no assertion or whose fault lies in a test file
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.TaskCommit

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @change "pace-calls"
  @tasks "openspec/changes/#{@change}/tasks.md"
  @id "fixture-x/FR-1/S1"

  defp tasks(box, fault, caught) do
    """
    ## 1. Pace

    - [#{box}] 1.1 Count the calls of each connection in a window
      Fault-injection: #{fault} -- never wait
      Caught-by: #{caught}
    """
  end

  defp setup_repo(root, test_body, support \\ nil, fault \\ "lib/pace.ex") do
    caught = "test/a_test.exs -- `#{@id}` (the call is refused)"
    config(root, [])
    change(root, @change, %{"tasks.md" => tasks(" ", fault, caught)})
    git_init(root)
    commit(root, "Base")
    put(root, "lib/pace.ex", "defmodule Pace do\nend\n")
    put(root, fault, "x\n")
    put(root, "test/a_test.exs", test_body)
    if support, do: put(root, "test/support/ledger_case.ex", support)
    put(root, @tasks, tasks("x", fault, caught))
    git(root, ["add", "-A"])
  end

  defp test_file(body) do
    """
    defmodule ATest do
      use ExUnit.Case

      @tag scenario: "#{@id}"
      test "it is refused" do
    #{body}
      end
    end
    """
  end

  @tag scenario: "verification/FR-9149/S1"
  test "a setup-only test is refused", %{tmp_dir: root} do
    setup_repo(root, test_file("    _ = Pace.start()\n    :ok"))

    assert {:error, message} = TaskCommit.commit_ticked(root, @change, [])
    assert message =~ "caught_by_no_assertion"
    assert message =~ "1.1"
    assert message =~ "test/a_test.exs"
  end

  @tag scenario: "verification/FR-9149/S1"
  test "a test that asserts is accepted", %{tmp_dir: root} do
    setup_repo(root, test_file("    assert Pace.start() == :ok"))

    assert {:ok, _sha} = TaskCommit.commit_ticked(root, @change, [])
  end

  @tag scenario: "verification/FR-9149/S1"
  test "a tagged test inside a describe is found", %{tmp_dir: root} do
    body =
      String.replace(
        test_file("    assert Pace.start() == :ok"),
        "  @tag",
        "  describe \"d\" do\n  @tag"
      )

    setup_repo(root, String.replace(body, "\nend\n", "\nend\nend\n"))

    assert {:ok, _sha} = TaskCommit.commit_ticked(root, @change, [])
  end

  @tag scenario: "verification/FR-9149/S1"
  test "a Caught-by file with no test tagged with the scenario is refused", %{tmp_dir: root} do
    setup_repo(
      root,
      "defmodule ATest do\n  use ExUnit.Case\n  test \"x\" do\n    assert true\n  end\nend\n"
    )

    assert {:error, message} = TaskCommit.commit_ticked(root, @change, [])
    assert message =~ "caught_by_no_assertion"
  end

  @tag scenario: "verification/FR-9149/S2"
  test "a fault in a test file is refused", %{tmp_dir: root} do
    setup_repo(root, test_file("    assert true"), nil, "test/support/fixtures.ex")

    assert {:error, message} = TaskCommit.commit_ticked(root, @change, [])
    assert message =~ "fault_in_test"
    assert message =~ "test/support/fixtures.ex"
  end

  @tag scenario: "verification/FR-9149/S3"
  test "an assertion through a Case helper passes", %{tmp_dir: root} do
    support = """
    defmodule LedgerCase do
      def assert_posted(entry), do: assert(entry.posted)
    end
    """

    setup_repo(root, test_file("    assert_posted(%{posted: true})"), support)

    assert {:ok, _sha} = TaskCommit.commit_ticked(root, @change, [])
  end

  @tag scenario: "verification/FR-9149/S3"
  test "a helper of a support module with no assertion does not count", %{tmp_dir: root} do
    support = "defmodule LedgerCase do\n  def assert_posted(entry), do: entry\nend\n"
    setup_repo(root, test_file("    assert_posted(%{posted: true})"), support)

    assert {:error, message} = TaskCommit.commit_ticked(root, @change, [])
    assert message =~ "caught_by_no_assertion"
  end
end
