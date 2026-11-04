defmodule LagrangeWeb.Shell.Test.TranscriptLive do
  @moduledoc """
  A LiveView holding only the transcript pane, tracking the conversation its
  events name. With `"hold"` in the session, each async result waits for
  `:go` from that pid before the view handles it.
  """
  use Phoenix.LiveView
  use LagrangeWeb.Shell.Live.RunFeed

  alias LagrangeWeb.Shell.Live.TranscriptPane
  alias LagrangeWeb.Shell.Transcript

  @impl true
  def mount(_params, %{"scope" => scope} = session, socket) do
    {:ok,
     socket
     |> assign(:scope, scope)
     |> hold(session["hold"])
     |> TranscriptPane.init()}
  end

  defp hold(socket, nil), do: socket

  defp hold(socket, holder) do
    attach_hook(socket, :hold, :handle_async, fn _name, _result, socket ->
      send(holder, {:held, self()})

      receive do
        :go -> {:cont, socket}
      end
    end)
  end

  @impl true
  def handle_event("track", %{"thread" => thread_id}, socket),
    do: {:noreply, TranscriptPane.track(socket, thread_id)}

  def handle_event("retrack", _params, socket), do: {:noreply, TranscriptPane.retrack(socket)}

  @impl LagrangeWeb.Shell.Live.RunFeed
  def handle_feed(delivered, socket), do: TranscriptPane.feed(socket, delivered)

  @impl true
  def render(assigns) do
    ~H"""
    <Transcript.transcript
      turns={@streams.transcript_turns}
      empty?={@transcript_empty?}
      reading?={not is_nil(@transcript_reading)}
    />
    """
  end
end
