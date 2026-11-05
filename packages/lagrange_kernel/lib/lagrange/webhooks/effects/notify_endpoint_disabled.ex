defmodule Lagrange.Webhooks.Effects.NotifyEndpointDisabled do
  @moduledoc "Mails a tenant's members that an endpoint was disabled (`webhooks/FR-003`)."
  @moduledoc tier: :internal
  @behaviour Lagrange.Resource.Effect
  use Gettext, backend: Lagrange.Accounts.Gettext

  import Swoosh.Email

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.Locale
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

    {subject, body} =
      Gettext.with_locale(Atom.to_string(locale || Locale.default()), fn ->
        {subject(), body(endpoint)}
      end)

    new()
    |> to(to_string(user.email))
    |> subject(subject)
    |> Mail.frame(locale, subject, body)
    |> IdentityMail.deliver_later()
  end

  defp subject, do: dgettext("mail", "A webhook endpoint was disabled")

  defp body(endpoint) do
    dgettext(
      "mail",
      """
      <p>Deliveries to <strong>%{url}</strong> failed
      %{count} times in a row, so the endpoint was disabled.</p>
      <p>The deliveries it missed are kept. Enable the endpoint once it answers,
      and replay the ones you need.</p>
      """,
      url: MailLayout.escape(endpoint.url),
      count: endpoint.failure_count
    )
  end
end
