defmodule LagrangeWebKit.LiveAuth do
  @moduledoc """
  Revocation for a signed-in LiveView: an open view leaves the moment its
  sign-in is revoked, rather than at its next request.
  """

  @doc """
  Subscribes a connected `socket` to `:topic` on `:pubsub` and redirects it
  to `:to` when `:disconnect` arrives there. Other messages pass on.
  """
  @spec revocable(Phoenix.LiveView.Socket.t(), keyword()) :: Phoenix.LiveView.Socket.t()
  def revocable(socket, opts) do
    pubsub = Keyword.fetch!(opts, :pubsub)
    topic = Keyword.fetch!(opts, :topic)
    to = Keyword.fetch!(opts, :to)

    if Phoenix.LiveView.connected?(socket), do: Phoenix.PubSub.subscribe(pubsub, topic)

    Phoenix.LiveView.attach_hook(socket, :revocable, :handle_info, fn
      :disconnect, socket -> {:halt, Phoenix.LiveView.redirect(socket, to: to)}
      _message, socket -> {:cont, socket}
    end)
  end
end
