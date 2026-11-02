defmodule MyAppWeb.ChatsHTML do
  use MyAppWeb, :html

  def index(assigns) do
    ~H"""
    <main>
      <h1>Chats</h1>
      <p :if={@conversations == []}>No one has written in the chat yet.</p>
      <article :for={conversation <- @conversations} data-chat="conversation">
        <h2>
          {if conversation.user_id, do: "An account", else: "A visitor"},
          {Calendar.strftime(conversation.inserted_at, "%Y-%m-%d %H:%M UTC")}
        </h2>
        <p :for={message <- conversation.messages} data-role={message.role}>
          {message.content}
        </p>
      </article>
    </main>
    """
  end
end
