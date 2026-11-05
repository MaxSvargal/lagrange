defmodule Lagrange.Accounts.Notification.Telegram.Updates do
  @moduledoc """
  The `telegram` inbound webhook source (`accounts/FR-044`): an update is
  taken only with the bot's secret header and handled once by its
  `update_id`. In a private chat the bot understands `/start <token>`, which
  links the chat (`accounts/FR-040`), and `/stop`, which unlinks it
  (`accounts/FR-043`); anything else gets a reply pointing to the site.
  Its functions are the callbacks of `Lagrange.Webhooks.Inbound`.
  """
  @moduledoc tier: :public

  alias Lagrange.Accounts.MessengerLink
  alias Lagrange.Accounts.Notification.Telegram

  @header "x-telegram-bot-api-secret-token"

  @doc false
  def available?, do: Telegram.available?()

  @doc false
  def verify(_raw_body, headers, secret) do
    expected = secret || Telegram.webhook_secret()

    with {_name, given} <- List.keyfind(headers, @header, 0),
         true <- is_binary(expected) and Plug.Crypto.secure_compare(given, expected) do
      :ok
    else
      _missing_or_wrong -> {:error, :unauthorized}
    end
  end

  @doc false
  def idempotency_key(%{"update_id" => update_id}), do: to_string(update_id)

  @doc false
  def normalize(payload) do
    message = payload["message"] || %{}
    chat = message["chat"] || %{}

    %{
      chat_id: chat["id"] && to_string(chat["id"]),
      private?: chat["type"] == "private",
      text: String.trim(message["text"] || "")
    }
  end

  @doc false
  def handle(%{private?: true, chat_id: chat_id, text: text}) when is_binary(chat_id) do
    case String.split(text, " ", parts: 2) do
      ["/start", token] ->
        start(chat_id, String.trim(token))

      ["/stop" | _rest] ->
        stop(chat_id)

      _other ->
        reply(chat_id, "This bot only sends notifications. Open #{site()} to manage them.")
    end
  end

  def handle(_update), do: :ok

  defp start(chat_id, token) do
    with {:ok, %MessengerLink{} = link} <-
           Lagrange.Accounts.messenger_link_by_token(:telegram, MessengerLink.hash_token(token),
             authorize?: false
           ),
         {:ok, linked} <-
           Lagrange.Accounts.link_messenger(link, token, chat_id, authorize?: false) do
      reply(chat_id, confirmation(linked.__metadata__[:urgent_subjects] || []))
    else
      _expired_or_unknown ->
        reply(chat_id, "This link has expired. Open your settings on #{site()} for a new one.")
    end
  end

  defp stop(chat_id) do
    with {:ok, links} <-
           Lagrange.Accounts.messenger_links_at(:telegram, chat_id, authorize?: false) do
      Enum.each(links, &Lagrange.Accounts.disable_messenger_link(&1, :stopped, authorize?: false))
      reply(chat_id, "Telegram is unlinked. Your notifications go by email.")
    end
  end

  defp confirmation([]), do: "Telegram is linked. Choose what reaches you here in your settings."

  defp confirmation(subjects) do
    names = Enum.map_join(subjects, "\n", &("• " <> humanize(&1)))

    "Telegram is linked. These now reach you here:\n#{names}\n" <>
      "You can turn each off in your settings."
  end

  defp humanize(subject),
    do: subject |> Atom.to_string() |> String.replace("_", " ") |> String.capitalize()

  defp reply(chat_id, text) do
    _sent_or_not = Telegram.send_message(chat_id, text)
    :ok
  end

  defp site, do: Lagrange.Accounts.IdentityUrl.absolute("/")
end
