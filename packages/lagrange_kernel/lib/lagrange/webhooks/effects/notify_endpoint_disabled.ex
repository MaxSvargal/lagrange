defmodule Lagrange.Webhooks.Effects.NotifyEndpointDisabled do
  @moduledoc "Mails a tenant's members that an endpoint was disabled (`webhooks/FR-003`)."
  @moduledoc tier: :internal
  @behaviour Lagrange.Resource.Effect

  import Swoosh.Email

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.MailLayout
  alias Lagrange.Accounts.Notification.Mail

  @impl true
  def run(%{"id" => id, "tenant_id" => tenant_id}, _context) do
    with {:ok, endpoint} <- Ash.get(Lagrange.Webhooks.Endpoint, id, authorize?: false),
         {:ok, memberships} <-
           Lagrange.Accounts.memberships_in(tenant_id, load: [:user], authorize?: false) do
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
    locale = user.locale
    subject = subject(locale)

    new()
    |> to(to_string(user.email))
    |> subject(subject)
    |> Mail.frame(locale, subject, body(locale, endpoint))
    |> IdentityMail.deliver_later()
  end

  defp subject(:ru), do: "Адрес вебхука отключён"
  defp subject(_en), do: "A webhook endpoint was disabled"

  defp body(:ru, endpoint) do
    """
    <p>Доставки на <strong>#{MailLayout.escape(endpoint.url)}</strong> не удались
    #{endpoint.failure_count} раз подряд, поэтому адрес отключён.</p>
    <p>Пропущенные доставки сохранены. Включите адрес, когда он снова начнёт
    отвечать, и повторите нужные доставки.</p>
    """
  end

  defp body(_en, endpoint) do
    """
    <p>Deliveries to <strong>#{MailLayout.escape(endpoint.url)}</strong> failed
    #{endpoint.failure_count} times in a row, so the endpoint was disabled.</p>
    <p>The deliveries it missed are kept. Enable the endpoint once it answers,
    and replay the ones you need.</p>
    """
  end
end
