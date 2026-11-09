defmodule Ops.Gates.SourceRules.AlertResolution do
  @moduledoc """
  A fired alert says how it resolves (`observability/FR-012`): each
  `fire_alert`/`fire_alert!` call carries a literal `resolves:`. The attribute
  refuses a fire without it at runtime; this moves that failure to the gate.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @fire [:fire_alert, :fire_alert!]

  @impl true
  def rules do
    [
      forbids(
        "alert_resolution",
        ["packages/*/lib/**/*.ex"],
        code(ast(&undeclared?/1)),
        "fires an alert without a literal `resolves:` (`observability/FR-012`)"
      )
    ]
  end

  defp undeclared?({{:., _, [_module, fun]}, _, args}) when fun in @fire and is_list(args),
    do: not Enum.any?(args, &declares?/1)

  defp undeclared?(_node), do: false

  defp declares?({:%{}, _, fields}), do: Keyword.has_key?(fields, :resolves)

  defp declares?(fields) when is_list(fields),
    do: Keyword.keyword?(fields) and Keyword.has_key?(fields, :resolves)

  defp declares?(_arg), do: false
end
