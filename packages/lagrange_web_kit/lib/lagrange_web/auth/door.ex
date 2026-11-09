defmodule LagrangeWeb.Auth.Door do
  @moduledoc """
  Where a person goes to identify (`web-shell/FR-411`): the form's own page
  when the router mounts one, otherwise the panel the product's home draws
  from `/?identity=`. The route table says which.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Shell.Router"

  import Phoenix.Controller, only: [put_flash: 3, redirect: 2]

  @type form :: String.t()

  @doc "The path to `form` (`sign-in`, `register`, `reset`) for this conn's or socket's router."
  @spec path(Plug.Conn.t() | Phoenix.LiveView.Socket.t(), form()) :: String.t()
  def path(conn_or_socket, form) do
    if page?(conn_or_socket, form), do: "/" <> form, else: "/?identity=" <> form
  end

  @doc "Sends a refusal back to `form`, under the flash key that form's door reads."
  @spec refuse(Plug.Conn.t(), form(), String.t()) :: Plug.Conn.t()
  def refuse(conn, form, message) do
    key = if page?(conn, form), do: :error, else: :identity_error

    conn
    |> put_flash(key, message)
    |> redirect(to: path(conn, form))
  end

  @doc "Whether `form` is a page of its own."
  @spec page?(Plug.Conn.t() | Phoenix.LiveView.Socket.t(), form()) :: boolean()
  def page?(conn_or_socket, form) do
    case router(conn_or_socket) do
      nil -> false
      router -> match?(%{plug: Phoenix.LiveView.Plug}, route(router, form))
    end
  end

  defp route(router, form), do: Phoenix.Router.route_info(router, "GET", "/" <> form, nil)

  defp router(%Plug.Conn{private: private}), do: private[:phoenix_router]
  defp router(%Phoenix.LiveView.Socket{router: router}), do: router
end
