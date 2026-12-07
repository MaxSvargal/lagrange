defmodule VisitorSignIn.TelegramTest do
  # protects: a Telegram login signs in only with the bot's own hash, within a day, once
  use VisitorSignIn.ProviderCase,
    async: true,
    provider: VisitorSignIn.Providers.Telegram,
    ttl: 86_400

  alias VisitorSignIn.Providers.Telegram

  @bot_token "123456:own-bot-token"

  setup do
    {:ok, pid} = VisitorSignIn.Store.Memory.start_link()

    ctx = %{
      host: "a.example",
      store: {VisitorSignIn.Store.Memory, pid},
      now: 1_800_000_000,
      secrets: %{bot_token: @bot_token}
    }

    %{ctx: ctx}
  end

  def answer(%{ctx: ctx}),
    do: {signed(fields(System.unique_integer([:positive]), ctx.now), @bot_token), ctx}

  defp fields(id, auth_date) do
    %{
      "id" => Integer.to_string(id),
      "first_name" => "Ann",
      "username" => "ann",
      "auth_date" => Integer.to_string(auth_date)
    }
  end

  defp signed(fields, bot_token) do
    check =
      fields |> Enum.sort() |> Enum.map_join("\n", fn {key, value} -> "#{key}=#{value}" end)

    hash =
      :crypto.mac(:hmac, :sha256, :crypto.hash(:sha256, bot_token), check)
      |> Base.encode16(case: :lower)

    Map.put(fields, "hash", hash)
  end

  @tag scenario: "accounts/FR-100/S1"
  test "a stale or forged login", %{ctx: ctx} do
    stale = signed(fields(7, ctx.now - 25 * 3600), @bot_token)
    assert {:error, :expired} = Telegram.finish(stale, ctx)

    forged = signed(fields(7, ctx.now), "654321:another-bot-token")
    assert {:error, :invalid} = Telegram.finish(forged, ctx)

    assert {:ok, %{provider: :telegram, subject: "7", email: nil, email_verified?: false}} =
             Telegram.finish(signed(fields(7, ctx.now - 23 * 3600), @bot_token), ctx)
  end

  test "start sends the visitor to Telegram for the bot", %{ctx: ctx} do
    assert {:redirect, "https://oauth.telegram.org/auth?" <> query} =
             Telegram.start(%{}, Map.put(ctx, :return_to, "https://a.example/sign-in/telegram"))

    assert %{"bot_id" => "123456", "origin" => "https://a.example"} = URI.decode_query(query)
  end
end
