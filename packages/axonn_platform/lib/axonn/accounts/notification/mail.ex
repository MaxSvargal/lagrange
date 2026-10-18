defmodule Axonn.Accounts.Notification.Mail do
  @moduledoc """
  The furniture every notification mail carries: the address it comes from, the
  organization it is about, the sentence naming the switch that produced it, and
  the delivery call itself.

  Shared so every sender names the preference that produced its mail and links
  to where it is changed; `because/2` is that paragraph.

  The settings addresses are plain paths made absolute by
  `Axonn.Accounts.IdentityUrl.absolute/1`, since `:axonn` has no router. A
  route rename does not break them at compile time. The section slugs repeat
  the studio's account and organization settings views.

  Row labels live in the senders and repeat the surface's wording, so a person
  can match the mail to the control.
  """
  @behaviour Axonn.Accounts.Notification.Channel

  require Logger

  alias Axonn.Accounts.IdentityUrl
  alias Axonn.Mailer
  alias Axonn.Mailer.Identity
  alias Axonn.Tenancy.Tenant

  @doc """
  The address notification mail comes from: the one configured sending identity
  the identity senders use (`accounts/FR-006`, `accounts/FR-031`).
  """
  @spec from_address() :: Identity.t()
  def from_address, do: Identity.from()

  @doc """
  What the organization is called, or a name that is true of every organization
  when it cannot be read.
  """
  # `authorize?: false`: an organization's name is a platform fact, and a
  # worker has no actor.
  @spec organization_name(Ash.UUID.t()) :: String.t()
  def organization_name(tenant_id) do
    case Ash.get(Tenant, tenant_id, authorize?: false) do
      {:ok, %Tenant{name: name}} -> name
      _unavailable -> "an organization on #{Axonn.Product.Declaration.identity().name}"
    end
  end

  @doc """
  The absolute address of a project's notifications section.
  """
  @spec project_notifications_url(Ash.UUID.t()) :: String.t()
  def project_notifications_url(project_ref) do
    IdentityUrl.absolute(
      "/workspace/studio?project=#{project_ref}&view=settings&section=notifications"
    )
  end

  @doc """
  The absolute address of the organization's notifications section. It names no
  organization: that address carries no identifier.
  """
  @spec organization_notifications_url() :: String.t()
  def organization_notifications_url do
    IdentityUrl.absolute("/workspace/organization/settings?section=organization-notifications")
  end

  @doc """
  The paragraph naming the switch that produced a mail and where to change it.
  """
  @spec because(String.t(), String.t()) :: String.t()
  def because(label, url) do
    """
    <p>You are receiving this because your <strong>#{label}</strong> notification
    preference is on. You can change it here:</p>
    <p><a href="#{url}">#{url}</a></p>
    """
  end

  @doc """
  What to call a thing that has a name, falling back to its identifier.

  A thing whose name could not be read is still identified, never blank.
  """
  @spec named(String.t() | nil, String.t() | Ash.UUID.t()) :: String.t()
  def named(name, _ref) when is_binary(name) and name != "", do: name
  def named(_no_name, ref), do: to_string(ref)

  @doc """
  Delivers `email`, logging and returning `:ok` when delivery fails. An
  `action:` is appended as one link to its path on the release's host.

  Never raises: what the mail is about is already committed, notifying must not
  undo it, and a raise in a worker would retry a delivery that may have
  succeeded.
  """
  @impl Axonn.Accounts.Notification.Channel
  @spec deliver(Swoosh.Email.t(), String.t(), keyword()) :: :ok
  def deliver(%Swoosh.Email{} = email, description, opts \\ []) do
    case email |> with_action(opts[:action]) |> Mailer.deliver() do
      {:ok, _metadata} ->
        :ok

      {:error, reason} ->
        Logger.warning("#{description} was not delivered: #{inspect(reason)}")

        :ok
    end
  end

  defp with_action(email, nil), do: email

  defp with_action(email, %{label: label, path: path}) do
    url = IdentityUrl.absolute(path)
    link = ~s(<p><a href="#{url}">#{escape(label)}</a></p>\n)
    Swoosh.Email.html_body(email, (email.html_body || "") <> link)
  end

  defp escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
  end
end
