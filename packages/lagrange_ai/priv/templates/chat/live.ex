defmodule MyAppWeb.ChatLive do
  @moduledoc """
  The chat: the person's conversation, the reply as
  it streams, and a notice when they must wait or may retry.
  """
  use MyAppWeb, :live_view

  alias MyApp.Chat

  @impl true
  def mount(_params, session, socket) do
    # template: if who?
    person = MyAppWeb.Who.from_session(session)
    # template: else
    person = %{visitor_id: session["visitor_id"], user: nil, organization_id: nil}
    # template: end
    conversation = Chat.conversation(person)

    {:ok,
     assign(socket,
       person: person,
       conversation: conversation,
       messages: Chat.messages(conversation),
       pending: [],
       streaming: nil,
       notice: nil,
       retry?: false,
       refusals: []
     )}
  end

  @impl true
  def handle_event("send", %{"message" => text}, socket) when is_binary(text) do
    text = String.trim(text)

    cond do
      text == "" or socket.assigns.streaming != nil ->
        {:noreply, socket}

      true ->
        case Chat.admit(socket.assigns.person) do
          :ok ->
            conversation = Chat.say(socket.assigns.conversation, socket.assigns.person, text)

            socket
            |> assign(
              conversation: conversation,
              messages: Chat.messages(conversation),
              pending: []
            )
            |> answer()

          {:error, at} ->
            {:noreply,
             assign(socket,
               pending: [%{role: :user, content: text}],
               notice: limited(at),
               retry?: false
             )}
        end
    end
  end

  def handle_event("send", _params, socket), do: {:noreply, socket}

  def handle_event(
        "retry",
        _params,
        %{assigns: %{retry?: true, streaming: nil, conversation: %{}}} = socket
      ) do
    case Chat.admit(socket.assigns.person) do
      :ok -> answer(socket)
      {:error, at} -> {:noreply, assign(socket, notice: limited(at), retry?: false)}
    end
  end

  def handle_event("retry", _params, socket), do: {:noreply, socket}

  def handle_event(decision, %{"id" => id}, socket) when decision in ["confirm", "cancel"] do
    outcome =
      Chat.settle(
        socket.assigns.conversation,
        socket.assigns.person,
        id,
        if(decision == "confirm", do: :confirmed, else: :cancelled)
      )

    refusals =
      case outcome do
        {:refused, sentences} -> sentences
        _done -> []
      end

    {:noreply,
     assign(socket, messages: Chat.messages(socket.assigns.conversation), refusals: refusals)}
  end

  @impl true
  def handle_info({:chat_text, text}, socket) do
    {:noreply, assign(socket, streaming: (socket.assigns.streaming || "") <> text)}
  end

  @impl true
  def handle_async(:reply, {:ok, {:ok, _message}}, socket) do
    {:noreply,
     assign(socket, messages: Chat.messages(socket.assigns.conversation), streaming: nil)}
  end

  def handle_async(:reply, {:ok, {:error, {:cap_reached, at}}}, socket) do
    {:noreply,
     assign(socket,
       streaming: nil,
       notice: "The chat has used this month's allowance. " <> again(at),
       retry?: false
     )}
  end

  def handle_async(:reply, _failed, socket) do
    {:noreply,
     assign(socket,
       streaming: nil,
       notice: "The reply could not be written. Your message is saved.",
       retry?: true
     )}
  end

  defp answer(socket) do
    live = self()
    conversation = socket.assigns.conversation
    person = socket.assigns.person

    {:noreply,
     socket
     |> assign(streaming: "", notice: nil, retry?: false, refusals: [])
     |> start_async(:reply, fn ->
       Chat.answer(conversation, person, &send(live, {:chat_text, &1}))
     end)}
  end

  defp limited(at), do: "You have sent the most messages an hour allows. " <> again(at)

  defp again(at), do: "You can write again at " <> Calendar.strftime(at, "%H:%M UTC") <> "."

  @impl true
  def render(assigns) do
    ~H"""
    <main class="chat">
      <h1>Chat</h1>
      <ol class="chat-messages">
        <li :for={message <- @messages ++ @pending} data-chat="message" data-role={message.role}>
          <p>{message.content}</p>
          <ul :if={Map.get(message, :proposals, []) != []} class="chat-proposals">
            <li :for={proposal <- message.proposals} data-chat="proposal">
              {proposal["summary"]}
            </li>
          </ul>
          <div :if={Map.get(message, :proposals, []) != [] and is_nil(message.settled)} class="chat-decision">
            <button type="button" phx-click="confirm" phx-value-id={message.id}>Confirm</button>
            <button type="button" phx-click="cancel" phx-value-id={message.id}>Cancel</button>
          </div>
          <p :if={Map.get(message, :settled) == :confirmed}>Confirmed.</p>
          <p :if={Map.get(message, :settled) == :cancelled}>Cancelled.</p>
        </li>
        <li :if={@streaming} data-chat="message" data-role="assistant" aria-busy="true">
          <p>{@streaming}</p>
        </li>
        <li :if={@notice} data-chat="message" data-role="notice">
          <p>{@notice}</p>
          <button :if={@retry?} type="button" phx-click="retry">Retry</button>
        </li>
        <li :for={sentence <- @refusals} data-chat="message" data-role="notice">
          <p>{sentence}</p>
        </li>
      </ol>
      <form id="chat-form" phx-submit="send">
        <label for="chat-message">Message</label>
        <textarea id="chat-message" name="message" required></textarea>
        <button type="submit">Send</button>
      </form>
    </main>
    """
  end
end
