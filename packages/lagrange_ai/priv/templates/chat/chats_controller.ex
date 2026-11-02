defmodule MyAppWeb.ChatsController do
  use MyAppWeb, :controller

  def index(conn, _params), do: render(conn, :index, conversations: MyApp.Chat.conversations())
end
