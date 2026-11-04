defmodule Lagrange.Engine.Run.Kind do
  @moduledoc """
  A run's kind: the `run_kind` of the first role declaring one that ran a
  stage, else its pipeline's `default_run_kind` (`engine/FR-428`).
  """
  @moduledoc tier: :public
  use Ash.Resource.Calculation

  require Ash.Expr

  alias Lagrange.Engine.Pipelines

  @doc "Every kind a run can have, across the registered pipelines."
  @spec kinds() :: [atom()]
  def kinds do
    defaults = Enum.map(Pipelines.names(), &Pipelines.default_run_kind/1)
    (defaults ++ Enum.map(declared(), &elem(&1, 1))) |> Enum.reject(&is_nil/1) |> Enum.uniq()
  end

  @impl true
  def expression(_opts, _context) do
    fallback =
      Enum.reduce(
        Pipelines.names(),
        Pipelines.default() && Pipelines.default_run_kind(nil),
        fn name, acc ->
          stored = Enum.filter(Pipelines.stored_names(), &(Pipelines.name(&1) == name))
          kind = Pipelines.default_run_kind(name)
          Ash.Expr.expr(if pipeline in ^stored, do: ^kind, else: ^acc)
        end
      )

    declared()
    |> Enum.reverse()
    |> Enum.reduce(fallback, fn {role, kind}, acc ->
      Ash.Expr.expr(if exists(stages, role == ^role), do: ^kind, else: ^acc)
    end)
  end

  defp declared do
    for name <- Pipelines.names(),
        role <- Pipelines.roles_with(name, :run_kind),
        do: {role, Pipelines.capability(name, role, :run_kind)}
  end
end
