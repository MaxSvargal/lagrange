defmodule Lagrange.Assets.Checks.ClaimsOwnTenant do
  @moduledoc """
  The `tenant_id` being written is the one the action is scoped to.

  ## Why this is a check module rather than an `expr/1`

  A filter expression is evaluated against **persisted** data, and on a create
  there is none -- `Lagrange.Scope.Checks` records the whole argument, and
  a custom domain registration has the same trap. Where the sharper
  remedy applies, the resource points at a second row whose
  owner is persisted and cannot be supplied, and the check reads it.

  `Lagrange.Assets.Tag` points at nothing. A tag is the person's own vocabulary
  and carries no system meaning, so there is no second owner
  to disagree with the claim and the equality *is* the whole answer here. What
  it still buys is the half that matters on any create: a caller cannot write
  another tenant's id onto a row, which is the column every read policy in the
  domain filters on.

  ⚠️ Not for `Lagrange.Assets.Asset` or `Lagrange.Assets.AssetTag`: they point at owned
  rows, where this check alone is a cross-tenant hole (see `OwnsProject`, `OwnsBothSides`).
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  alias Lagrange.Scope.Checks

  @impl true
  def describe(_opts), do: "the tenant_id written is the scope's own"

  @impl true
  def match?(_actor, %{changeset: %Ash.Changeset{} = changeset}, _opts) do
    with {:ok, tenant_id} <- Checks.scope_tenant(changeset),
         claimed when is_binary(claimed) <-
           Ash.Changeset.get_attribute(changeset, :tenant_id) do
      claimed == tenant_id
    else
      _ -> false
    end
  end

  def match?(_actor, _context, _opts), do: false
end
