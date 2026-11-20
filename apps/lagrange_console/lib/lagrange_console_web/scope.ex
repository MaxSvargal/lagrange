defmodule LagrangeConsoleWeb.Scope do
  @moduledoc """
  The project switch (`monitoring-console/FR-010`): the repository an
  operator picked, kept in their session so it holds across pages and
  visits; `nil` is all projects. Each page also gets what the sources'
  records name (`seen`), the switch's repositories among them.
  """
  use LagrangeConsoleWeb, :controller

  @key "project"

  def on_mount(:default, _params, session, socket),
    do:
      {:cont,
       Phoenix.Component.assign(socket,
         project: blank(session[@key]),
         seen: LagrangeConsole.Reads.seen()
       )}

  @doc "Keeps the picked `project` and goes back to the page `to`."
  @spec pick(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def pick(conn, params) do
    conn
    |> put_session(@key, blank(params["project"]))
    |> redirect(to: back(params["to"]))
  end

  defp back("/" <> _ = path),
    do: if(String.starts_with?(path, "//"), do: "/", else: path)

  defp back(_to), do: "/"

  defp blank(value) when value in [nil, "", "all"], do: nil
  defp blank(value), do: value
end
