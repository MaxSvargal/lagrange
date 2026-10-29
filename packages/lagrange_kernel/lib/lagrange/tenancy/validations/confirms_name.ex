defmodule Lagrange.Tenancy.Validations.ConfirmsName do
  @moduledoc """
  An operator offboards a tenant only by typing its name.

  Compared exactly after trimming; case matters, since two tenants may differ
  only in case. The system actor needs no name. Enforced here, not in the
  admin form, so a crafted event is refused too.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, context) do
    if Lagrange.Resource.operator?(Map.get(context, :actor)),
      do: confirmed(changeset),
      else: :ok
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  defp confirmed(changeset) do
    typed = Ash.Changeset.get_argument(changeset, :confirm_name)

    if is_binary(typed) and String.trim(typed) == changeset.data.name,
      do: :ok,
      else: {:error, field: :confirm_name, message: "type the organization's name exactly"}
  end
end
