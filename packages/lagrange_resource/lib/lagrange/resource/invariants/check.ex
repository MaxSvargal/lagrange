defmodule Lagrange.Resource.Invariants.Check do
  @moduledoc """
  Checks the invariants an action can break, after it and before its
  transaction commits (`platform/FR-127`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Resource.Invariants.{Info, Rows}

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, result ->
      changeset.resource
      |> Info.invariants()
      |> Enum.filter(&(changeset.action.name in &1.after))
      |> Enum.reduce_while({:ok, result}, fn invariant, ok ->
        case check(invariant, changeset, result) do
          :ok -> {:cont, ok}
          {:error, error} -> {:halt, {:error, error}}
        end
      end)
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  defp check(invariant, changeset, result) do
    case Rows.broken(invariant, tenant(changeset), Rows.touched(invariant, result, changeset)) do
      {:ok, []} -> :ok
      {:ok, _broken} -> {:error, refusal(invariant)}
      {:error, error} -> {:error, error}
    end
  end

  defp refusal(invariant) do
    Ash.Error.Invalid.exception(
      errors: [Ash.Error.Changes.InvalidChanges.exception(message: invariant.explain)]
    )
  end

  defp tenant(changeset),
    do: changeset.to_tenant || changeset.tenant || changeset.context[:tenant_id]
end
