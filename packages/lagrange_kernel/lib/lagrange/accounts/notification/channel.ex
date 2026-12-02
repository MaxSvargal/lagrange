defmodule Lagrange.Accounts.Notification.Channel do
  @moduledoc """
  The port every notification leaves through (`platform/FR-035`,
  `accounts/FR-042`): the adapter the product declares for `:email`,
  `Lagrange.Accounts.Notification.Mail` when it declares none, and each
  messenger channel the person turned on (`accounts/FR-041`).

  A messenger adapter answers `{:gone, reason}` when the chat no longer takes
  the bot's messages: the link is disabled with that reason and the mail is
  sent instead, once, unless the person gets it by email already
  (`accounts/FR-043`). `{:retry_after, seconds}` holds
  the message for that long.
  """
  @moduledoc tier: :extension

  alias Lagrange.Accounts.Notification
  alias Lagrange.Accounts.Workers.DeliverMessengerWorker

  @type action :: %{label: String.t(), path: String.t()}

  @typedoc """
  Whom the notification is for and what it is about, so the port can pick the
  person's channels. Without it a notification goes by email.
  """
  @type recipient :: %{
          user_id: Ash.UUID.t(),
          tenant_id: Ash.UUID.t(),
          subject: atom(),
          subject_ref: Ash.UUID.t() | nil
        }

  @typedoc "What a messenger adapter delivers: the chat and the text, in its markup."
  @type messenger_message :: %{address: String.t(), text: String.t()}

  @typedoc """
  What an adapter is handed besides the message: the action, the recipient,
  the case key and title the sender rendered, and the text it gave.
  """
  @type deliver_opts :: [
          action: action(),
          recipient: recipient(),
          case: String.t(),
          title: String.t(),
          text: String.t(),
          tenant_id: Ash.UUID.t()
        ]

  @callback deliver(message :: term(), description :: String.t(), opts :: deliver_opts()) ::
              :ok | {:gone, atom()} | {:retry_after, pos_integer()}

  @doc """
  The person's address on this channel when it needs no linked chat, as the
  in-app channel does (`accounts/FR-087`); `:none` when they have none. An
  adapter without it is addressed by the person's enabled messenger link.
  """
  @callback address(user_id :: Ash.UUID.t()) :: {:ok, term()} | :none

  @doc """
  Whether the adapter can deliver for organization `tenant_id`, as a channel
  backed by the organization's own provider connection answers
  (`accounts/FR-093`). A notification on a channel that answers `false` goes
  by email instead. An adapter without it delivers for every organization.
  Called once per recipient, so it reads a cached or indexed value.
  """
  @callback available_for?(tenant_id :: Ash.UUID.t()) :: boolean()

  @optional_callbacks address: 1, available_for?: 1

  @forwarded [:action, :recipient, :case, :title, :text]

  @mail Lagrange.Accounts.Notification.Mail

  @doc """
  Delivers `message`, a mail, on the recipient's channels; `description`
  names it in the log when delivery fails. An `action:` is a label and a path
  on the release's host the adapter offers the person. `recipient:` names the
  person and subject; `text:` is what a messenger shows, the mail's subject
  when absent. `case:` and `title:` reach the adapter with them, so the
  in-app channel keeps one entry per case. Always returns `:ok`.
  """
  @spec deliver(term(), String.t(), keyword()) :: :ok
  def deliver(message, description, opts \\ []) do
    case Keyword.fetch(opts, :recipient) do
      {:ok, %{} = recipient} ->
        channels =
          Notification.channels(
            recipient.user_id,
            recipient.tenant_id,
            recipient.subject,
            recipient.subject_ref
          )

        opts = Keyword.put(opts, :mailed?, {:email, nil} in channels)
        Enum.each(channels, &deliver_on(&1, message, description, opts))

      :error ->
        mail(message, description, opts)
    end
  end

  defp deliver_on({:email, nil}, message, description, opts),
    do: mail(message, description, opts)

  defp deliver_on({channel, address}, message, description, opts) do
    messenger = %{address: address, text: opts[:text] || escape(message.subject)}

    case messenger(channel, messenger, message, description, opts) do
      {:retry_after, seconds} ->
        DeliverMessengerWorker.hold(channel, messenger, message, description, opts, seconds)

      :ok ->
        :ok
    end
  end

  @doc false
  @spec messenger(atom(), messenger_message(), term(), String.t(), keyword()) ::
          :ok | {:retry_after, pos_integer()}
  def messenger(channel, messenger, message, description, opts) do
    case Lagrange.Product.Declaration.adapter(channel) do
      nil ->
        mail(message, description, opts)

      adapter ->
        case adapter.deliver(messenger, description, Keyword.take(opts, @forwarded)) do
          {:gone, reason} ->
            disable(channel, messenger.address, reason)
            if opts[:mailed?], do: :ok, else: mail(message, description, opts)

          answer ->
            answer
        end
    end
  end

  defp mail(message, description, opts) do
    tenant =
      case opts[:recipient] do
        %{tenant_id: tenant_id} when is_binary(tenant_id) -> [tenant_id: tenant_id]
        _none -> []
      end

    (Lagrange.Product.Declaration.adapter(:email) || @mail).deliver(
      message,
      description,
      Keyword.take(opts, [:action]) ++ tenant
    )
  end

  defp disable(channel, address, reason) do
    with {:ok, links} <- Lagrange.Accounts.messenger_links_at(channel, address, authorize?: false) do
      Enum.each(links, &Lagrange.Accounts.disable_messenger_link(&1, reason, authorize?: false))
    end
  end

  defp escape(nil), do: ""

  defp escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end
end
