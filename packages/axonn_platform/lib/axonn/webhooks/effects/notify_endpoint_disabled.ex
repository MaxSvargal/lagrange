defmodule Axonn.Webhooks.Effects.NotifyEndpointDisabled do
  @moduledoc "Mails a tenant's members that an endpoint was disabled (`webhooks/FR-003`)."
  @behaviour Axonn.Resource.Effect

  import Swoosh.Email

  alias Axonn.Accounts.IdentityMail

  @impl true
  def run(%{"id" => id, "tenant_id" => tenant_id}, _context) do
    with {:ok, endpoint} <- Ash.get(Axonn.Webhooks.Endpoint, id, authorize?: false),
         {:ok, memberships} <-
           Axonn.Accounts.memberships_in(tenant_id, load: [:user], authorize?: false) do
      Enum.reduce_while(memberships, :ok, fn membership, :ok ->
        case mail(membership.user, endpoint) do
          {:ok, _job} -> {:cont, :ok}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)
    end
  end

  defp mail(nil, _endpoint), do: {:ok, :no_user}

  defp mail(user, endpoint) do
    new()
    |> to(to_string(user.email))
    |> subject("A webhook endpoint was disabled")
    |> html_body("""
    <p>Deliveries to <strong>#{endpoint.url}</strong> failed
    #{endpoint.failure_count} times in a row, so the endpoint was disabled.</p>
    <p>The deliveries it missed are kept. Enable the endpoint once it answers,
    and replay the ones you need.</p>
    """)
    |> IdentityMail.deliver_later()
  end
end
