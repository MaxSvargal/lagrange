defmodule Lagrange.Accounts.Notification.Telegram do
  @moduledoc """
  The Telegram channel adapter (`accounts/FR-040`, `accounts/FR-043`,
  `accounts/FR-046`): `sendMessage` in HTML with a notification's action as
  one URL button, through `Lagrange.Http`. A 403 is `{:gone, :blocked}`, a 429
  `{:retry_after, seconds}`.

  Configured by `config :lagrange_kernel, Lagrange.Accounts.Notification.Telegram,
  bot_token:, bot_username:, webhook_secret:, operator_chat_id:`; a release without a bot token
  has no Telegram channel.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Accounts.Notification.Channel

  require Logger

  alias Lagrange.Accounts.IdentityUrl

  @api "https://api.telegram.org"

  @doc "Whether this release has a bot."
  @spec available?() :: boolean()
  def available?, do: config(:bot_token) not in [nil, ""]

  @doc "The operator chat that in-app alerts are posted to, or nil (`observability/FR-005`)."
  @spec operator_chat_id() :: String.t() | nil
  def operator_chat_id, do: config(:operator_chat_id)

  @doc "The bot link that carries `token` to `/start`."
  @spec deep_link(String.t()) :: String.t()
  def deep_link(token), do: "https://t.me/#{config(:bot_username)}?start=#{token}"

  @doc "The secret Telegram sends in `X-Telegram-Bot-Api-Secret-Token`."
  @spec webhook_secret() :: String.t() | nil
  def webhook_secret, do: config(:webhook_secret)

  @impl Lagrange.Accounts.Notification.Channel
  def deliver(%{address: chat_id, text: text}, description, opts \\ []) do
    case send_message(chat_id, text, opts[:action]) do
      :ok ->
        :ok

      {:error, %{status: 403}} ->
        {:gone, :blocked}

      {:error, %{status: 429, reason: body}} ->
        {:retry_after, retry_after(body)}

      {:error, error} ->
        Logger.warning(
          "#{description} was not delivered on Telegram: #{Lagrange.Http.describe(error)}"
        )

        :ok
    end
  end

  @doc false
  @spec send_message(
          String.t() | integer(),
          String.t(),
          Lagrange.Accounts.Notification.Channel.action() | nil
        ) ::
          :ok | {:error, Lagrange.Http.error()}
  def send_message(chat_id, text, action \\ nil) do
    body =
      %{chat_id: chat_id, text: text, parse_mode: "HTML", disable_web_page_preview: true}
      |> Map.merge(keyboard(action))

    with {:ok, _response} <- call("sendMessage", body), do: :ok
  end

  @doc "Points the bot's updates at `url`, with the configured secret (`accounts/FR-044`)."
  @spec set_webhook(String.t()) :: :ok | {:error, Lagrange.Http.error()}
  def set_webhook(url) do
    body = %{url: url, secret_token: webhook_secret(), allowed_updates: ["message"]}
    with {:ok, _response} <- call("setWebhook", body), do: :ok
  end

  @doc """
  Points the bot's updates at `/webhooks/telegram` on the identity host, the
  `telegram.register` operator command. Idempotent: Telegram keeps one
  webhook per bot.
  """
  @spec register() :: {:ok, String.t()} | {:error, String.t()}
  def register do
    {:ok, _apps} = Application.ensure_all_started(:req)
    url = IdentityUrl.absolute("/webhooks/telegram")

    cond do
      not available?() ->
        {:error, "telegram -- no bot token: set TELEGRAM_BOT_TOKEN"}

      webhook_secret() in [nil, ""] ->
        {:error, "telegram -- no webhook secret: set LAGRANGE_TELEGRAM_WEBHOOK_SECRET"}

      true ->
        case set_webhook(url) do
          :ok -> {:ok, "telegram -- webhook: #{url}"}
          {:error, error} -> {:error, "telegram -- failed: #{inspect(error)}"}
        end
    end
  end

  defp keyboard(nil), do: %{}

  defp keyboard(%{label: label, path: path}),
    do: %{reply_markup: %{inline_keyboard: [[%{text: label, url: IdentityUrl.absolute(path)}]]}}

  defp call(method, body) do
    [method: :post, url: "#{@api}/bot#{config(:bot_token)}/#{method}", json: body]
    |> Keyword.merge(config(:req_options) || [])
    |> then(&Lagrange.Http.request(__MODULE__, &1))
  end

  defp retry_after(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, decoded} -> retry_after(decoded)
      _undecodable -> 1
    end
  end

  defp retry_after(%{"parameters" => %{"retry_after" => seconds}})
       when is_integer(seconds) and seconds > 0,
       do: seconds

  defp retry_after(_body), do: 1

  defp config(key),
    do: :lagrange_kernel |> Lagrange.Config.get_env(__MODULE__, []) |> Keyword.get(key)
end
