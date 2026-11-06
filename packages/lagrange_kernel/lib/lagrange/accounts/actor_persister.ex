defmodule Lagrange.Accounts.ActorPersister do
  @moduledoc """
  The kernel's `AshOban.ActorPersister` (`engine/FR-554`), named by
  `config :ash_oban, :actor_persister`: a user is stored as its resource
  and id, and a stored map that names a `"tenant_id"` loads only while the
  user holds a membership in that tenant. Any other actor stores as `nil`.

  `lookup/1` checks the membership itself because ash_oban does not tell a
  persister the job's tenant; reported upstream as
  https://github.com/ash-project/ash_oban/issues/230.
  """
  use AshOban.ActorPersister

  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.User

  # `inspect(User)` written out: calling it in the module body made this
  # module compile-connected to the resource (`platform/FR-064`).
  @resource "Lagrange.Accounts.User"

  @impl true
  def store(%User{id: id}) when is_binary(id), do: %{"resource" => @resource, "id" => id}
  def store(_actor), do: nil

  @impl true
  def lookup(%{"resource" => @resource, "id" => id} = stored) when is_binary(id) do
    with {:ok, %User{} = user} <- Ash.get(User, id, authorize?: false, not_found_error?: false),
         true <- member?(user, stored["tenant_id"]) do
      {:ok, user}
    else
      _unavailable -> {:error, Ash.Error.Forbidden.exception([])}
    end
  end

  def lookup(_stored), do: {:ok, nil}

  defp member?(_user, nil), do: true
  defp member?(user, tenant_id), do: Binding.member?(user, tenant_id)
end
