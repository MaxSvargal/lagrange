defmodule Lagrange.Hosting.Routing.Validations.ClaimableLabel do
  @moduledoc """
  Refuses a label whose shape could be read as another label's qualified
  form.

  The rule itself is `Lagrange.Hosting.Routing.Label.refusal/1`; this is the enforcement
  at the write.

  Enforced at the write, not only in the allocator, and declared on `:claim`, the
  only action that writes a label.
  """
  use Ash.Resource.Validation

  alias Lagrange.Hosting.Routing.Label

  @impl true
  def validate(changeset, _opts, _context) do
    case Ash.Changeset.get_attribute(changeset, :label) do
      nil ->
        :ok

      label ->
        case Label.refusal(label) do
          :ok -> :ok
          {:error, reason} -> {:error, field: :label, message: Label.message(reason)}
        end
    end
  end
end
