defmodule Gatehouse.Tests.RuleTestsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.RuleTests

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @baseline "ops/baselines/rule_tests.tsv"

  @enumerate "Application" <> ".spec"

  @rule_test """
  defmodule A.EveryResourceTest do
    use ExUnit.Case, async: true

    test "every resource declares isolation" do
      for resource <- #{@enumerate}(:a, :modules) do
        assert A.Resource.Info.isolation(resource)
      end
    end
  end
  """

  @fixture_test """
  defmodule A.VerifierTest do
    use ExUnit.Case, async: true

    test "a fixture without isolation is refused" do
      assert_raise Spark.Error.DslError, fn ->
        defmodule Bad do
          use A.Resource
        end
      end

      assert A.Resource.Info.isolation(Good)
    end
  end
  """

  setup %{tmp_dir: root} do
    {_, 0} = System.cmd("git", ~w(init -b main -q), cd: root)

    put(
      root,
      ".gatehouse.exs",
      inspect(tests: [tests: ["apps/*/test/**/*_test.exs"], rule_tests: @baseline])
    )

    put(root, "apps/a/test/a/verifier_test.exs", @fixture_test)
    put(root, @baseline, "# rows\n")
    %{root: root}
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @tag subject: "testing/FR-085/S1"
  test "a new rule test is reported and the check passes", %{root: root} do
    put(root, "apps/a/test/a/every_resource_test.exs", @rule_test)

    refute RuleTests.blocking?()
    assert [finding] = RuleTests.findings(root)
    assert finding.file == "apps/a/test/a/every_resource_test.exs"
    assert finding.message =~ "verifier"
    assert {:ok, _} = Gatehouse.Gates.run_check(RuleTests, root)

    put(root, @baseline, "# rows\napps/a/test/a/every_resource_test.exs\n")
    assert RuleTests.findings(root) == []
  end

  @tag subject: "testing/FR-085/S2"
  test "a moved rule's row is reported until removed", %{root: root} do
    put(root, @baseline, "# rows\napps/a/test/a/every_resource_test.exs\n")

    assert [finding] = RuleTests.findings(root)
    assert finding.file == @baseline
    assert finding.message =~ "apps/a/test/a/every_resource_test.exs no longer enforces"
    assert {:ok, _} = Gatehouse.Gates.run_check(RuleTests, root)
  end

  test "a verifier's fixture test is not counted", %{root: root} do
    assert RuleTests.census(root) == []
  end
end
