defmodule Ops.Gates.AlertResolutionTest do
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp findings(dir, body) do
    path = Path.join(dir, "packages/p/lib/a.ex")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "defmodule A do\n  def f(now) do\n#{body}\n  end\nend\n")
    SourceRules.findings(dir, "alert_resolution")
  end

  @tag scenario: "observability/FR-012/S4"
  test "a fire without a literal resolves: fails and names the line", %{tmp_dir: dir} do
    for body <- [
          ~S|Lagrange.Observability.fire_alert!(%{rule: "r", fired_at: now}, authorize?: false)|,
          ~S|Observability.fire_alert(%{rule: "r", burn: 1.0}, authorize?: false)|,
          ~S|Lagrange.Observability.fire_alert!(params, authorize?: false)|
        ] do
      assert [%{file: "packages/p/lib/a.ex", line: 3}] = findings(dir, body), body
    end
  end

  test "a declared fire and prose pass", %{tmp_dir: dir} do
    for body <- [
          ~S|Lagrange.Observability.fire_alert!(%{rule: "r", resolves: :notice}, authorize?: false)|,
          ~S|Lagrange.Observability.fire_alert(%{rule: "r", resolves: :condition, fired_at: now})|,
          ~S|# Lagrange.Observability.fire_alert!(%{rule: "r"})| <> "\n:ok"
        ] do
      assert findings(dir, body) == [], body
    end
  end
end
