defmodule Lagrange.Scope.Checks.OwnsParent do
  @moduledoc """
  The scope's tenant owns the parent row a create points at.

      authorize_if({OwnsParent, parent: MyApp.Catalog.Order, attribute: :order_id})

  Options:

    * `:parent` (required) -- the resource the foreign key points at.
    * `:attribute` (required) -- the foreign key on the changeset. Its name
      without `_id` is the noun `describe/1` reports.
    * `:owner` -- the parent's field holding its tenant, default `:tenant_id`
      (`:owner_ref` on a sandbox project).
    * `:two_sided?` -- default `true`: the changeset's own `tenant_id` must
      also agree (`Lagrange.Scope.Checks.agrees?/3`). `false` for a row that
      carries no `tenant_id`, such as a run stage.

  See `Lagrange.Scope.Checks` for why a create needs this rather than a filter
  expression.

  ⚠️ Load-bearing: rows are policy-isolated, so this keeps one tenant's rows
  off another tenant's parent.
  """
  @moduledoc tier: :public
  use Ash.Policy.SimpleCheck

  alias Lagrange.Scope.Checks

  @impl true
  def describe(opts) do
    noun = opts |> Keyword.fetch!(:attribute) |> to_string() |> String.trim_trailing("_id")
    "the scope's tenant owns the target #{noun}"
  end

  @impl true
  def match?(_actor, %{changeset: %Ash.Changeset{} = changeset}, opts) do
    with {:ok, tenant_id} <- Checks.scope_tenant(changeset),
         parent_id when is_binary(parent_id) <-
           Ash.Changeset.get_attribute(changeset, Keyword.fetch!(opts, :attribute)) do
      owner =
        case Checks.parent(changeset, Keyword.fetch!(opts, :parent), parent_id) do
          nil -> nil
          parent -> Map.fetch!(parent, Keyword.get(opts, :owner, :tenant_id))
        end

      if Keyword.get(opts, :two_sided?, true) do
        Checks.agrees?(Ash.Changeset.get_attribute(changeset, :tenant_id), owner, tenant_id)
      else
        owner == tenant_id
      end
    else
      _ -> false
    end
  end

  # No changeset means this is not a create. Refusing rather than passing keeps
  # an unexpected context from becoming an authorization.
  def match?(_actor, _context, _opts), do: false
end
