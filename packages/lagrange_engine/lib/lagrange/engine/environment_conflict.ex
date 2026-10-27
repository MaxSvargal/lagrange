defmodule Lagrange.Engine.EnvironmentConflict do
  @moduledoc """
  Tells an environment conflict apart from every other reason a run failed to
  start: two runs contending to be live on one environment, which a partial
  unique index refuses. Called by
  `Lagrange.Engine.Workers.StageWorker.contended/4`.
  """
  @moduledoc tier: :internal

  @doc """
  Whether `reason` is an environment conflict.

  ⚠️ Matched on the field the constraint names, not its message: a reworded
  message would fail open and cancel the losing run instead of letting it wait.
  `AshPostgres` takes the field from the index's own `fields`.
  """
  @spec conflict?(term()) :: boolean()
  def conflict?(%{errors: errors}) when is_list(errors), do: Enum.any?(errors, &conflict?/1)
  def conflict?(%{field: :environment_id}), do: true
  def conflict?(%{fields: fields}) when is_list(fields), do: :environment_id in fields
  def conflict?(_reason), do: false
end
