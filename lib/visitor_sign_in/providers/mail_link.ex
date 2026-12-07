defmodule VisitorSignIn.Providers.MailLink do
  @moduledoc """
  Sign-in by a link sent by mail (`accounts/FR-098`). `start/2` sends a
  single-use link valid for 15 minutes, at most 3 per address per 15
  minutes, and answers every request alike, sent or not. Opening the link
  shows `page/2`'s confirmation, which spends nothing, so a mail scanner's
  fetch signs no one in; the page's button posts to `finish/2`.

  The context carries `:mailer`, `fn email, url -> any end`, and `:link`,
  `fn token -> url end`.
  """
  @behaviour VisitorSignIn.Provider

  alias VisitorSignIn.Store

  @ttl 15 * 60
  @per_window 3

  @impl true
  def start(%{"email" => email}, ctx) when is_binary(email) do
    email = email |> String.trim() |> String.downcase()
    now = VisitorSignIn.now(ctx)

    if Store.hit(ctx.store, :mail_link_sent, Store.digest(email), now, @ttl) <= @per_window do
      token = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
      Store.put(ctx.store, :mail_link, Store.digest(token), email, nil, now + @ttl)
      ctx.mailer.(email, ctx.link.(token))
    end

    {:sent, :mail}
  end

  def start(_params, _ctx), do: {:error, :invalid}

  @doc "Whether the link's token may still sign in, spending nothing: `:confirm` or the refusal."
  @spec page(map(), VisitorSignIn.ctx()) :: {:ok, :confirm} | {:error, Store.refusal()}
  def page(%{"token" => token}, ctx) when is_binary(token) do
    with {:ok, _email} <-
           Store.peek(ctx.store, :mail_link, Store.digest(token), VisitorSignIn.now(ctx)),
         do: {:ok, :confirm}
  end

  def page(_params, _ctx), do: {:error, :invalid}

  @impl true
  def finish(%{"token" => token}, ctx) when is_binary(token) do
    with {:ok, email} <-
           Store.spend(ctx.store, :mail_link, Store.digest(token), VisitorSignIn.now(ctx)) do
      {:ok,
       %{provider: :mail_link, subject: email, email: email, email_verified?: true, name: nil}}
    end
  end

  def finish(_params, _ctx), do: {:error, :invalid}
end
