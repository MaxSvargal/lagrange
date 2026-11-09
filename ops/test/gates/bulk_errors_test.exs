defmodule Ops.Gates.BulkErrorsTest do
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root Path.expand("../../..", __DIR__)

  defp findings(dir, body) do
    rel = "packages/p/lib/a.ex"
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "defmodule A do\n  def f(q) do\n#{body}\n  end\nend\n")
    SourceRules.findings(dir, "bulk_errors")
  end

  @tag scenario: "engine/FR-549/S2"
  test "a bulk call without return_errors? fails and names the line", %{tmp_dir: dir} do
    for body <- [
          "Ash.bulk_update!(q, :renew, %{}, strategy: :atomic, return_records?: true)",
          "q |> Ash.bulk_destroy(:prune, %{})",
          "Ash.bulk_create(rows, Stage, :record, return_errors?: false)"
        ] do
      assert [%{file: "packages/p/lib/a.ex", line: 3}] = findings(dir, body), body
    end
  end

  test "a call asking for its errors, opts from a helper and prose pass", %{tmp_dir: dir} do
    for body <- [
          "Ash.bulk_update!(q, :renew, %{}, strategy: :atomic, return_errors?: true)",
          "q |> Ash.bulk_create(Stage, :record, bulk_opts(q))",
          "Ash.bulk_destroy(q, :prune, %{}, opts)",
          "# Ash.bulk_update(q, :renew, %{})\n:ok"
        ] do
      assert findings(dir, body) == [], body
    end
  end

  test "the stage lease renewal before FR-549 fails", %{tmp_dir: dir} do
    rel = "packages/lagrange_engine/lib/lagrange/engine/stage_lease.ex"
    source = File.read!(Path.join(@root, rel))
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Regex.replace(~r/,\s*return_errors\?: true/, source, ""))

    assert SourceRules.findings(dir, "bulk_errors") != []
    File.write!(path, source)
    assert SourceRules.findings(dir, "bulk_errors") == []
  end
end
