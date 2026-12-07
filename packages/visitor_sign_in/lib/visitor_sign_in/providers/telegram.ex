defmodule VisitorSignIn.Providers.Telegram do
  @moduledoc """
  Sign-in by the Telegram login widget (`accounts/FR-100`). `finish/2`
  takes the widget's fields only when their hash is the bot's, from the
  context's `secrets.bot_token`, and `auth_date` is within 24 hours, once.
  The identity carries no email. `start/2` sends the visitor to Telegram's
  login page for the bot, returning to the context's `:return_to`.
  """
  @behaviour VisitorSignIn.Provider

  alias VisitorSignIn.Store

  @ttl 24 * 3600

  @impl true
  def start(_params, ctx) do
    [bot_id | _] = String.split(bot_token(ctx), ":")

    query =
      URI.encode_query(%{
        "bot_id" => bot_id,
        "origin" => "https://" <> ctx.host,
        "return_to" => Map.get(ctx, :return_to, "https://" <> ctx.host),
        "request_access" => "write"
      })

    {:redirect, "https://oauth.telegram.org/auth?" <> query}
  end

  @impl true
  def finish(%{"hash" => hash, "id" => id, "auth_date" => auth_date} = params, ctx)
      when is_binary(hash) do
    with :ok <- signed(params, hash, bot_token(ctx)),
         {:ok, auth_date} <- auth_date(auth_date),
         :ok <- fresh(auth_date, VisitorSignIn.now(ctx)),
         :ok <- Store.claim(ctx.store, :telegram_login, Store.digest(hash), auth_date + @ttl) do
      {:ok,
       %{
         provider: :telegram,
         subject: to_string(id),
         email: nil,
         email_verified?: false,
         name: name(params)
       }}
    end
  end

  def finish(_params, _ctx), do: {:error, :invalid}

  defp signed(params, hash, bot_token) do
    check =
      params
      |> Map.delete("hash")
      |> Enum.sort()
      |> Enum.map_join("\n", fn {key, value} -> "#{key}=#{value}" end)

    expected =
      :crypto.mac(:hmac, :sha256, :crypto.hash(:sha256, bot_token), check)
      |> Base.encode16(case: :lower)

    if Plug.Crypto.secure_compare(expected, String.downcase(hash)),
      do: :ok,
      else: {:error, :invalid}
  end

  defp auth_date(value) do
    case Integer.parse(to_string(value)) do
      {seconds, ""} -> {:ok, seconds}
      _other -> {:error, :invalid}
    end
  end

  defp fresh(auth_date, now) when now - auth_date <= @ttl, do: :ok
  defp fresh(_auth_date, _now), do: {:error, :expired}

  defp name(params) do
    case Enum.reject([params["first_name"], params["last_name"]], &(&1 in [nil, ""])) do
      [] -> params["username"]
      parts -> Enum.join(parts, " ")
    end
  end

  defp bot_token(ctx), do: Map.fetch!(ctx.secrets, :bot_token)
end
