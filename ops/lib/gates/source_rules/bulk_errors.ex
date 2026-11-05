defmodule Ops.Gates.SourceRules.BulkErrors do
  @moduledoc """
  A bulk call asks for its errors (`engine/FR-549`). Without
  `return_errors?: true` a failed bulk call reports "no errors were produced",
  and the cause is lost. Options built elsewhere, a helper's keyword list, are
  not read; the literal ones are.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @bulk [:bulk_create, :bulk_create!, :bulk_update, :bulk_update!, :bulk_destroy, :bulk_destroy!]

  @impl true
  def rules do
    [
      forbids(
        "bulk_errors",
        ["packages/*/lib/**/*.ex"],
        code(ast(&drops_errors?/1)),
        "runs a bulk call without `return_errors?: true`; its failure would name no cause (`engine/FR-549`)"
      )
    ]
  end

  defp drops_errors?({{:., _, [{:__aliases__, _, [:Ash]}, fun]}, _, args})
       when fun in @bulk and is_list(args),
       do: not asks?(List.last(args))

  defp drops_errors?(_node), do: false

  defp asks?(opts) when is_list(opts), do: {:return_errors?, true} in opts

  defp asks?({name, _, args}) when is_atom(name) and is_list(args) and name not in [:%{}, :%],
    do: true

  defp asks?({{:., _, _}, _, args}) when is_list(args), do: true
  defp asks?({name, _, context}) when is_atom(name) and is_atom(context), do: true
  defp asks?(_literal), do: false
end
