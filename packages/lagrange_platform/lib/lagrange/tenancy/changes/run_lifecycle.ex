defmodule Lagrange.Tenancy.Changes.RunLifecycle do
  @moduledoc """
  Runs one step of `Lagrange.Tenancy.Lifecycle` in the action's transaction
  (`platform/FR-013`). `step: :plan_changed` runs after the write, so
  participants read the new plan; `:offboarding` and `:offboarded` run before
  it, and a refusal adds an error that rolls the action back.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Ash.Changeset
  alias Lagrange.Tenancy.Lifecycle

  @impl true
  def init(opts) do
    if opts[:step] in [:plan_changed, :offboarding, :offboarded],
      do: {:ok, opts},
      else: {:error, "step must be :plan_changed, :offboarding or :offboarded"}
  end

  @impl true
  def change(changeset, opts, context) do
    case opts[:step] do
      :plan_changed ->
        Changeset.after_action(changeset, &plan_changed/2)

      :offboarded ->
        changeset
        |> Changeset.before_action(&before(&1, :offboarded, context.actor))
        |> Changeset.after_transaction(&committed/2)

      step ->
        Changeset.before_action(changeset, &before(&1, step, context.actor))
    end
  end

  defp plan_changed(changeset, tenant) do
    case Lifecycle.run(:plan_changed, [tenant, changeset.data.plan, tenant.plan]) do
      :ok -> {:ok, tenant}
      {:refuse, reason} -> {:error, invalid(reason)}
      {:error, reason} -> {:error, reason}
    end
  end

  defp before(changeset, step, actor) do
    case Lifecycle.run(step, [changeset.data], actor: actor) do
      :ok -> changeset
      {:refuse, reason} -> Changeset.add_error(changeset, invalid(reason))
      {:error, reason} -> Changeset.add_error(changeset, reason)
    end
  end

  defp committed(changeset, {:ok, _tenant} = result) do
    Lifecycle.run(:offboarding_committed, [changeset.data.id])
    result
  end

  defp committed(_changeset, result), do: result

  defp invalid(message),
    do: Ash.Error.Changes.InvalidAttribute.exception(field: :id, message: message)
end
