defmodule Lagrange.Scope.Checks do
  @moduledoc """
  Reading the scope's tenant in a create-time ownership check, for every
  domain, and `Lagrange.Scope.Checks.OwnsParent`, the check built on it.

  On a create there is no persisted data, so
  `authorize_if(expr(tenant_id == ^context(:tenant_id)))` only compares the
  caller's own input against the scope. A create-time check reads the parent's
  owner instead, and needs the scope's tenant and a comparison of the claimed
  tenant and the owner against it. Those two are here, with `owner_of/3`
  and `parent/3`.

  On a create there is no persisted row, so a filter expression only compares
  the caller's input with its scope. It says nothing about the record being
  pointed *at*. The remedy is to read the parent's persisted owner.

  The tenant comes from the action context, where `Lagrange.Scope` always puts
  `:tenant_id`; the signed-in user actor carries none.

  It sits beside `Lagrange.Scope`, outside every domain, so any domain's check can
  read the scope without depending on another domain.
  """
  @moduledoc tier: :public

  @doc """
  The owning value persisted on `resource`'s row `id`, read as `field`, or
  `nil` when there is no such row.

  A read that FAILS raises rather than answering `nil`: a catch-all would
  turn a dropped connection into `Ash.Error.Forbidden` for a run the caller
  owns, and send the reader hunting a policy defect that is not there.

  `nil` means the parent is genuinely absent, which IS a refusal: a row hung
  off a missing parent cannot have its owner checked.

  `authorize?: false` because this read *is* the authorization.
  """
  @spec owner_of(Ash.Resource.t(), term(), atom()) :: term() | nil
  def owner_of(resource, id, field) do
    case read(resource, id) do
      nil -> nil
      record -> Map.fetch!(record, field)
    end
  end

  @doc """
  `resource`'s row `id` as `Lagrange.Resource.Changes.ReadParent` kept it on
  `changeset`, or, when nothing is kept under `{resource, id}`, read as
  `owner_of/3` reads it. `nil` when there is no such row.
  """
  @spec parent(Ash.Changeset.t(), Ash.Resource.t(), term()) :: Ash.Resource.Record.t() | nil
  def parent(%Ash.Changeset{context: context}, resource, id) do
    case context do
      %{lagrange_parent: %{{^resource, ^id} => row}} -> row
      _absent -> read(resource, id)
    end
  end

  defp read(resource, id) do
    case Ash.get(resource, id, authorize?: false, not_found_error?: false) do
      {:ok, record} -> record
      {:error, error} -> raise Ash.Error.to_error_class(error)
    end
  end

  @doc """
  The tenant id the action is scoped to, or `:error`.

  Read off the changeset's context, which is where `Ash.Scope.ToOpts.get_context/1`
  puts it.
  """
  @spec scope_tenant(Ash.Changeset.t()) :: {:ok, Ash.UUID.t()} | :error
  def scope_tenant(%Ash.Changeset{context: %{tenant_id: tenant_id}})
      when is_binary(tenant_id),
      do: {:ok, tenant_id}

  def scope_tenant(_changeset), do: :error

  @doc """
  Whether `claimed` (caller input) and `owner` (persisted) are both present and
  both equal to the scope's tenant.

  Both, because either alone leaves a hole: the owner check alone lets a caller
  write a wrong `tenant_id` onto a row it owns, and the equality check alone is
  the cross-tenant hole described in the moduledoc.
  """
  @spec agrees?(term(), term(), Ash.UUID.t()) :: boolean()
  def agrees?(claimed, owner, tenant_id)
      when is_binary(claimed) and is_binary(owner) and is_binary(tenant_id),
      do: claimed == tenant_id and owner == tenant_id

  def agrees?(_claimed, _owner, _tenant_id), do: false
end
