defmodule Lagrange.Hosting.OwnerCheck do
  @moduledoc """
  Filters `Lagrange.Hosting` rows to those whose `owner_ref` equals the actor's.

  ## Why hosting declares its own rather than naming the library's

  `ash_sandbox` carries an equivalent check, and the six templates it ships
  apply it to the resources they generate. That module is `AshSandbox.Internal.*`,
  which `priv/boundary.md` names **Private** — no compatibility promise, and
  naming it from a consuming application is a coupling the package boundary test
  forbids ("only documented-public modules are referenced"). The three
  resources here are the product's own, not template-derived, so the check is
  the product's to declare. The owner concept is the host's: the package contract
  lists `owner_ref` under *what a consumer must supply*.

  ## The reference is compared, never interpreted

  Two owner references match when they are equal. No splitting, downcasing, or
  trimming — normalising them would collapse two distinct owners whose
  references differ only in case, which is a tenant isolation failure produced
  by being helpful.

  ## An unrecognised actor matches nothing

  An actor with no owner reference — `nil`, a bare atom, a struct with other
  fields — yields `false` rather than an empty filter. An empty filter matches
  every row, so failing open here would make the policy a no-op for exactly
  the callers that got the actor shape wrong.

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
