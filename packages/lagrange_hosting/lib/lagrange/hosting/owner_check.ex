defmodule Lagrange.Hosting.OwnerCheck do
  @moduledoc """
  Filters `Lagrange.Hosting` rows to those whose `owner_ref` equals the actor's.

  Hosting declares its own: `ash_sandbox`'s equivalent is `AshSandbox.Internal.*`,
  private to that package.

  ⚠️ The reference is compared, never interpreted: no splitting, downcasing or
  trimming, which would collapse two distinct owners.

  ⚠️ An actor with no owner reference yields `false`, never an empty filter, which
  would match every row.

  `Lagrange.Hosting.Actor` is the one place the actor this reads is built.
  """
  use Ash.Policy.FilterCheck

  @impl true
  def describe(_opts), do: "record's owner_ref matches the actor's"

  @doc "The attribute this check isolates on, for `Lagrange.Resource.TenantIsolation`."
  @spec isolates_on() :: :owner_ref
  def isolates_on, do: :owner_ref

  @impl true
  def filter(actor, _authorizer, _opts) do
    case owner_ref(actor) do
      nil -> expr(false)
      owner_ref -> expr(owner_ref == ^owner_ref)
    end
  end

  defp owner_ref(%{owner_ref: owner_ref}) when is_binary(owner_ref), do: owner_ref
  defp owner_ref(_actor), do: nil
end
