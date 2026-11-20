defmodule Gatehouse.Bookkeeping.DebtForcedTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping.Debt

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @today ~D[2031-01-01]

  @config """
  [
    bookkeeping: [
      kinds: [baseline: ["baselines/*.tsv"]],
      ratchets: [{"baselines/cc.tsv", owner: "@ana", debt: true}]
    ]
  ]
  """

  @check "defmodule A.Checks.Allows do\n  def match?, do: true\nend\n"

  @resource """
  defmodule A.Resource do
    use Ash.Resource

    policies do
      policy always() do
        authorize_if A.Checks.Allows
      end
    end
  end
  """

  @moved """
  defmodule A.Resource do
    use Ash.Resource

    policies do
      policy always() do
        authorize_if always()
      end
    end

    def allowed?, do: A.Checks.Allows.match?()
  end
  """

  defp project(root, rows, resource) do
    files = [
      {".gatehouse.exs", @config},
      {"baselines/cc.tsv", rows},
      {"packages/a/lib/a/resource.ex", resource},
      {"packages/a/lib/a/checks/allows.ex", @check}
    ]

    for {rel, body} <- files do
      path = Path.join(root, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    {_, 0} = System.cmd("git", ["add", "-A"], cd: root)
    root
  end

  defp row(tail),
    do: "packages/a\tlib/a/resource.ex\tlib/a/checks/allows.ex  # #{tail}\n"

  @tag subject: "testing/FR-1049/S1"
  test "a policies check that forces the edge passes on any date", %{tmp_dir: root} do
    project(root, row("owner: @o forced: policies"), @resource)

    assert Debt.findings(root, @today) == []
    assert Debt.findings(root, ~D[2099-12-31]) == []
  end

  @tag subject: "testing/FR-1049/S2"
  test "an edge the policies block no longer names fails naming the row and the owner", %{
    tmp_dir: root
  } do
    project(root, row("owner: @o forced: policies"), @moved)

    assert [finding] = Debt.findings(root, @today)
    assert finding.blocking
    assert finding.line == 1
    assert finding.message =~ "@o"
    assert finding.message =~ "lib/a/resource.ex"
    assert finding.message =~ "no longer forced by `policies`"
  end

  @tag subject: "testing/FR-1049/S2"
  test "an alias of the target in the policies block counts as naming it", %{tmp_dir: root} do
    aliased = """
    defmodule A.Resource do
      use Ash.Resource
      alias A.Checks, as: C

      policies do
        policy always() do
          authorize_if C.Allows
        end
      end
    end
    """

    project(root, row("owner: @o forced: policies"), aliased)
    assert Debt.findings(root, @today) == []
  end

  @tag subject: "testing/FR-1049/S3"
  test "a forced row without an owner fails naming the row", %{tmp_dir: root} do
    project(root, row("forced: policies"), @resource)

    assert [finding] = Debt.findings(root, @today)
    assert finding.blocking

    assert finding.message =~
             "`packages/a\tlib/a/resource.ex\tlib/a/checks/allows.ex` names no owner"
  end

  test "a forced row whose source file is gone fails", %{tmp_dir: root} do
    project(root, row("owner: @o forced: policies"), @resource)
    File.rm!(Path.join(root, "packages/a/lib/a/resource.ex"))

    assert [finding] = Debt.findings(root, @today)
    assert finding.message =~ "no longer forced by `policies`"
  end
end
