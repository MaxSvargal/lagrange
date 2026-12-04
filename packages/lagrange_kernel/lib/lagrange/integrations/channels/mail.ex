defmodule Lagrange.Integrations.Channels.Mail do
  @moduledoc """
  The email notification channel over the organization's own mail
  connection (`platform/FR-309`). A product declares
  `channel :email, adapter: Lagrange.Integrations.Channels.Mail`.

  Given the recipient's `tenant_id:`, a notification is framed as
  `Lagrange.Accounts.Notification.Mail` frames it and sent through the
  organization's default active `:mail` connection. Without a tenant, without
  such a connection, or when that delivery fails, it is sent once through
  `Lagrange.Accounts.Notification.Mail`, the platform's mailer. Sign-in and
  account mail never pass through a notification channel.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Accounts.Notification.Channel

  require Logger

  alias Lagrange.Accounts.{IdentityUrl, MailLayout}
  alias Lagrange.Accounts.Notification.Mail, as: PlatformMail
  alias Lagrange.Integrations
  alias Swoosh.Email

  @impl true
  def deliver(%Email{} = email, description, opts \\ []) do
    case organization(email, opts) do
      :ok ->
        :ok

      :platform ->
        PlatformMail.deliver(email, description, Keyword.take(opts, [:action]))

      {:failed, reason} ->
        Logger.warning(
          "#{description}: the organization's mail failed, sent by the platform: " <>
            inspect(reason)
        )

        PlatformMail.deliver(email, description, Keyword.take(opts, [:action]))
    end
  end

  defp organization(email, opts) do
    case opts[:tenant_id] do
      tenant_id when is_binary(tenant_id) ->
        case Integrations.deliver(tenant_id, :mail, message(email, opts[:action])) do
          {:ok, _receipt} -> :ok
          {:error, reason} when reason in [:no_connection, :paused] -> :platform
          {:error, reason} -> {:failed, reason}
        end

      _none ->
        :platform
    end
  end

  defp message(email, action) do
    framed =
      MailLayout.put(
        email,
        MailLayout.language(email),
        email.subject || "",
        email.html_body || "",
        action(action)
      )

    %{
      to: framed.to,
      cc: framed.cc,
      subject: framed.subject || "",
      text: framed.text_body || "",
      html: framed.html_body
    }
  end

  defp action(nil), do: nil
  defp action(%{label: label, path: path}), do: {label, IdentityUrl.absolute(path)}
end
