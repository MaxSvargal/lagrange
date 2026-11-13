defmodule Gatehouse.OpenSpec.ReviewScopeTest do
  @moduledoc "`verification/FR-906/S3`: the review names a resource a diff alters outside its change's contract."
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.ReviewScope
  alias Gatehouse.Review.{Diff, Finding}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp git!(dir, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    out
  end

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp resource(name, extra \\ ""),
    do: "defmodule #{name} do\n  use Ash.Resource, domain: Shop\n  #{extra}\nend\n"

  setup %{tmp_dir: dir} do
    git!(dir, ["init", "-q", "-b", "main"])

    put!(dir, "openspec/changes/add-item/contract.yaml", """
    version: 1
    resources:
      - module: Shop.Item
        domain: Shop
    """)

    put!(dir, "lib/shop/item.ex", resource("Shop.Item"))
    put!(dir, "lib/shop/order.ex", resource("Shop.Order"))
    put!(dir, "lib/shop/plain.ex", "defmodule Shop.Plain do\n  def a, do: 1\nend\n")
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "-m", "base"])

    put!(dir, "lib/shop/item.ex", resource("Shop.Item", "# label"))
    put!(dir, "lib/shop/order.ex", resource("Shop.Order", "# sneaky"))
    put!(dir, "lib/shop/plain.ex", "defmodule Shop.Plain do\n  def a, do: 2\nend\n")
    %{dir: dir}
  end

  @tag scenario: "verification/FR-906/S3"
  test "a resource the contract does not declare is named with the contract", %{dir: dir} do
    assert {:ok, [%Finding{} = finding]} =
             ReviewScope.run(Diff.read(dir, "main", change: "add-item"), [])

    assert finding.file == "lib/shop/order.ex"
    assert finding.line == 1
    assert finding.claim =~ "Shop.Order"
    assert finding.claim =~ "openspec/changes/add-item/contract.yaml"
  end

  test "no change named means the source did not run", %{dir: dir} do
    assert {:not_run, reason} = ReviewScope.run(Diff.read(dir, "main", change: nil), [])
    assert reason =~ "no change named"
  end

  test "a change with no contract is not graded", %{dir: dir} do
    assert {:not_run, "change other has no contract.yaml"} =
             ReviewScope.run(Diff.read(dir, "main", change: "other"), [])
  end
end
