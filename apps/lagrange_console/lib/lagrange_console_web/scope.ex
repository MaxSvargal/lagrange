defmodule LagrangeConsoleWeb.Scope do
  @moduledoc """
  The project switch (`monitoring-console/FR-010`): the repository an
  operator picked, kept in their session so it holds across pages and
  visits; `nil` is all projects. The time range of the charts is kept the
  same way (`monitoring-console/FR-006`). Each page also gets what the
  sources' records name (`seen`), the switch's repositories among them.
  """
  use LagrangeConsoleWeb, :controller

  @key "project"
  @ranges [{"1h", 3_600}, {"6h", 21_600}, {"1d", 86_400}, {"7d", 604_800}, {"30d", 2_592_000}]

  def on_mount(:default, _params, session, socket),
    do:
      {:cont,
       Phoenix.Component.assign(socket,
         project: blank(session[@key]),
         range: range(session["range"]),
         seen: LagrangeConsole.Reads.seen()
       )}

  @doc "Keeps the picked `project` and goes back to the page `to`."
  @spec pick(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def pick(conn, params) do
    conn
    |> put_session(@key, blank(params["project"]))
    |> redirect(to: back(params["to"]))
  end

  @doc "Keeps the picked chart `range` and goes back to the page `to`."
  @spec pick_range(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def pick_range(conn, params) do
    conn
    |> put_session("range", range(params["range"]))
    |> redirect(to: back(params["to"]))
  end

  @doc "The chart ranges, as name and seconds."
  @spec ranges() :: [{String.t(), pos_integer()}]
  def ranges, do: @ranges

  defp range(seconds) when is_integer(seconds), do: range(Integer.to_string(seconds))

  defp range(value) do
    Enum.find_value(@ranges, 86_400, fn {name, seconds} ->
      if value in [name, Integer.to_string(seconds)], do: seconds
    end)
  end

  defp back("/" <> _ = path),
    do: if(String.starts_with?(path, "//"), do: "/", else: path)

  defp back(_to), do: "/"

  defp blank(value) when value in [nil, "", "all"], do: nil
  defp blank(value), do: if(value in LagrangeConsole.Projects.hidden(), do: nil, else: value)
end
