defmodule Lagrange.Observability.WallRecorder do
  @moduledoc """
  Writes a recorded violation as an `Lagrange.Verification.Violation`, and one
  inside a run as a `:verification` wall on it (`verification/FR-005`).
  """
  @behaviour Lagrange.Verification.Recorder

  @codes %{
    requires: :requires_violated,
    ensures: :ensures_violated,
    invariant: :invariant_violated
  }

  @doc "The wall code of each check."
  @spec codes() :: %{atom() => atom()}
  def codes, do: @codes

  @impl true
  def record(violation) do
    Lagrange.Verification.record_violation!(
      Map.take(violation, [:subject, :check, :function, :tenant_id, :run_id, :detail]),
      authorize?: false
    )

    wall(violation)
  end

  defp wall(%{run_id: run_id, check: check} = violation) when is_binary(run_id) do
    Lagrange.Engine.Walls.record(%{
      run_id: run_id,
      code: Map.fetch!(@codes, check),
      kind: :verification,
      detail:
        Map.merge(violation.detail || %{}, %{
          "subject" => violation.subject,
          "function" => violation.function
        })
    })
  end

  defp wall(_violation), do: :ok
end
