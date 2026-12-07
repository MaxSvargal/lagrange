defmodule Gatehouse.OpenSpec.PromotedPointersTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{ArchivedScenarios, PromotedPointers}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @ledger "openspec/promoted.tsv"

  setup %{tmp_dir: root} do
    git_init(root)

    put(
      root,
      @ledger,
      "# change\ttest\tlive\n" <>
        "2026-01-01-a\tcontract/a_test.exs\ttest/promoted/a_test.exs\n" <>
        "2026-01-01-a\tcontract/b_test.exs\ttest/kept_test.exs\n"
    )

    put(root, "test/promoted/a_test.exs", "defmodule A.PromotedTest do\n  use ExUnit.Case\nend\n")
    put(root, "test/kept_test.exs", "defmodule KeptTest do\n  use ExUnit.Case\nend\n")
    commit(root, "seed")
    :ok
  end

  defp ledger(root), do: File.read!(Path.join(root, @ledger))

  @tag subject: [
         "Gatehouse.OpenSpec.PromotedPointers/promoted-pointers-a-renamed-target-s-pointer-is-rewritten",
         "testing/FR-023/S1"
       ]
  test "a renamed target's row is rewritten to its last name, and no other line", %{
    tmp_dir: root
  } do
    File.mkdir_p!(Path.join(root, "test/moved"))
    git(root, ["mv", "test/promoted/a_test.exs", "test/moved/a_test.exs"])
    commit(root, "move once")
    git(root, ["mv", "test/moved/a_test.exs", "test/moved/b_test.exs"])
    commit(root, "move twice")

    assert [%{change: "2026-01-01-a", test: "contract/a_test.exs"}] = PromotedPointers.stale(root)

    assert [%{from: "test/promoted/a_test.exs", to: "test/moved/b_test.exs"}] =
             PromotedPointers.fix(root)

    assert ledger(root) ==
             "# change\ttest\tlive\n" <>
               "2026-01-01-a\tcontract/a_test.exs\ttest/moved/b_test.exs\n" <>
               "2026-01-01-a\tcontract/b_test.exs\ttest/kept_test.exs\n"

    assert PromotedPointers.stale(root) == []
  end

  @tag subject: [
         "Gatehouse.OpenSpec.PromotedPointers/promoted-pointers-a-deleted-target-s-pointer-is-left",
         "testing/FR-023/S2"
       ]
  test "a deleted target's row is left and still reported", %{tmp_dir: root} do
    git(root, ["rm", "-q", "test/promoted/a_test.exs"])
    commit(root, "delete")
    before = ledger(root)

    assert PromotedPointers.fix(root) == []

    assert ledger(root) == before
    assert [%{test: "contract/a_test.exs", line: 2}] = PromotedPointers.stale(root)
  end

  test "a missing ledger has no rows", %{tmp_dir: root} do
    File.rm!(Path.join(root, @ledger))

    assert PromotedPointers.read(root, "openspec") == []
    assert PromotedPointers.fix(root) == []
  end

  describe "a row whose test lives upstream" do
    @change "2026-01-01-k"
    @namespace "platform-fixture"
    @key "#{@namespace}/FR-001/S1"
    @platform_test "packages/k/test/k_test.exs"

    setup %{tmp_dir: root} do
      config(root, upstream: ["platform"])

      put(root, "openspec/changes/archive/#{@change}/contract.yaml", """
      version: 1
      scenarios:
        - id: #{@key}
          test: contract/k_test.exs
      """)

      put(root, "platform/#{@platform_test}", """
      defmodule K.Test do
        use ExUnit.Case

        @tag scenario: "#{@key}"
        test "k" do
        end
      end
      """)

      :ok
    end

    defp row(root, live),
      do: put(root, @ledger, "# change\ttest\tlive\n#{@change}\tcontract/k_test.exs\t#{live}\n")

    @tag scenario: "testing/FR-943/S1"
    test "testing/FR-943/S1 a moved platform test keeps an id row passing", %{tmp_dir: root} do
      row(root, @key)
      assert ArchivedScenarios.findings(root) == []
      assert PromotedPointers.stale(root) == []

      File.mkdir_p!(Path.join(root, "platform/packages/k/test/moved"))

      File.rename!(
        Path.join(root, "platform/#{@platform_test}"),
        Path.join(root, "platform/packages/k/test/moved/k_test.exs")
      )

      assert ArchivedScenarios.findings(root) == []

      row(root, @platform_test)
      assert [dangling] = messages(ArchivedScenarios.findings(root))
      assert dangling =~ "#{@platform_test}, which does not exist"
    end

    test "an id keyed by an upstream ops test counts", %{tmp_dir: root} do
      row(root, @key)
      File.mkdir_p!(Path.join(root, "platform/ops/test/promoted"))

      File.rename!(
        Path.join(root, "platform/#{@platform_test}"),
        Path.join(root, "platform/ops/test/promoted/k_test.exs")
      )

      assert ArchivedScenarios.findings(root) == []
    end

    test "an id row no test keys fails naming it", %{tmp_dir: root} do
      row(root, "#{@namespace}/FR-001/S2")

      assert [line] = messages(ArchivedScenarios.findings(root))
      assert line =~ "#{@namespace}/FR-001/S2, which no test here or upstream keys"
    end

    @tag scenario: "testing/FR-943/S2"
    test "testing/FR-943/S2 a path into the platform fails naming the row and its id", %{
      tmp_dir: root
    } do
      row(root, @platform_test)

      assert [line] = messages(ArchivedScenarios.findings(root))
      assert line =~ "openspec/promoted.tsv:2"
      assert line =~ "#{@change} contract/k_test.exs is promoted to #{@platform_test}"
      assert line =~ "(#{@key})"

      assert {[%{from: @platform_test, to: @key}], []} = PromotedPointers.rekey(root)
      assert ledger(root) == "# change\ttest\tlive\n#{@change}\tcontract/k_test.exs\t#{@key}\n"
      assert ArchivedScenarios.findings(root) == []
    end

    test "rekey leaves a path whose test keys no id", %{tmp_dir: root} do
      put(root, "platform/#{@platform_test}", "defmodule K.Test do\nend\n")
      row(root, @platform_test)

      assert {[], [%{live: @platform_test}]} = PromotedPointers.rekey(root)
      assert ArchivedScenarios.findings(root) == []
    end
  end
end
