defmodule LagrangeConsoleWeb.ErrorHTML do
  @moduledoc "Error pages: the status text and one sentence of help, in the visitor's language (`monitoring-console/FR-029`)."
  use LagrangeConsoleWeb, :html

  alias LagrangeConsoleWeb.Locale

  def render(template, assigns) do
    locale = locale(assigns[:conn])

    Gettext.with_locale(LagrangeConsoleWeb.Gettext, locale, fn ->
      {title, help} = words(template)
      page(%{locale: locale, title: title, help: help})
    end)
  end

  defp page(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang={@locale}>
      <head>
        <meta charset="utf-8" />
        <title>{@title}</title>
      </head>
      <body>
        <h1>{@title}</h1>
        <p>{@help}</p>
      </body>
    </html>
    """
  end

  defp locale(%Plug.Conn{} = conn) do
    conn = Plug.Conn.fetch_query_params(conn)
    Locale.valid(conn.query_params["locale"]) || Locale.from_cookie(conn)
  end

  defp locale(_conn), do: "en"

  defp words("404" <> _),
    do:
      {gettext("Not Found"),
       gettext("There is no page at this address. Check the address, or open the overview.")}

  defp words("500" <> _),
    do:
      {gettext("Internal Server Error"),
       gettext(
         "Something went wrong on the console's side. Try again in a minute; if it repeats, tell the team."
       )}

  defp words(template), do: {Phoenix.Controller.status_message_from_template(template), ""}
end
