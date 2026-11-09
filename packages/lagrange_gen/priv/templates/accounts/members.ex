defmodule MyAppWeb.Members do
  @moduledoc """
  The pages the plan keeps for members. A signed-out visitor at one is sent
  to `/sign-in`, and back to it once signed in. As a plug it guards the
  router's `:members` pipeline; as an `on_mount` hook, a live members' page.
  """

  import Plug.Conn
  import Phoenix.Controller, only: [current_path: 1, redirect: 2]

  @doc false
  def init(opts), do: opts

  @doc "Sends a signed-out visitor to `/sign-in`, keeping the page they asked for."
  def call(conn, _opts) do
    if conn.assigns.who.user do
      conn
    else
      conn
      |> put_session(:return_to, current_path(conn))
      |> redirect(to: "/sign-in")
      |> halt()
    end
  end

  @doc "The same check when a live members' page mounts."
  def on_mount(:default, _params, session, socket) do
    if MyAppWeb.Who.from_session(session).user,
      do: {:cont, socket},
      else: {:halt, Phoenix.LiveView.redirect(socket, to: "/sign-in")}
  end

  @doc "Redirects a person who just signed in to the page kept for them, else home."
  def back(conn) do
    to = get_session(conn, :return_to)

    conn
    |> delete_session(:return_to)
    |> redirect(to: if(local?(to), do: to, else: "/"))
  end

  defp local?("/" <> rest), do: not String.starts_with?(rest, ["/", "\\"])
  defp local?(_other), do: false
end
