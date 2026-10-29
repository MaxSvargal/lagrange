defmodule Lagrange.Hosting.Routing.Validations.ClaimableLabel do
  @moduledoc """
  Refuses a label whose shape could be read as another label's qualified
  form.

  The rule itself is `Lagrange.Hosting.Routing.Label.refusal/1`; this is the enforcement
  at the write.

  Enforced at the write, not only in the allocator: a banned label that
  reaches the table is not a refused request, it is a project holding a name
  it can never be addressed on, since the registration's `unique_hostname`
  index will refuse the attach. That is a silent half-provisioned state.

  Declared on `:claim` rather than resource-wide, because `:claim` is the
  only action that writes a label, and the narrower declaration keeps
  `:release` from re-validating a row it is deleting.
  """
  use Ash.Resource.Validation

  alias Lagrange.Hosting.Routing.Label

  @impl true
  def validate(changeset, _opts, _context) do
    case Ash.Changeset.get_attribute(changeset, :label) do
      # `allow_nil? false` on the attribute is the authority on absence.
      nil ->
        :ok

      label ->
        case Label.refusal(label) do
          :ok -> :ok
          {:error, reason} -> {:error, field: :label, message: Label.message(reason)}
        end
    end
  end

  # No `atomic/3`: the submitted label is on the changeset, not in the data
  # layer, so an action declaring `require_atomic? true` should fail loudly
  # rather than quietly skip this.
end
