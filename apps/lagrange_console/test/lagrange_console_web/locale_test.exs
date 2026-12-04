# protects: monitoring-console/FR-028 every page reads in English or Russian, chosen by a switch in the header
defmodule LagrangeConsoleWeb.LocaleTest do
  use LagrangeConsoleWeb.ConnCase, async: true

  import LagrangeConsoleWeb.Fixtures, only: [text: 2]

  defp ru(msgid),
    do:
      Gettext.with_locale(LagrangeConsoleWeb.Gettext, "ru", fn ->
        Gettext.gettext(LagrangeConsoleWeb.Gettext, msgid)
      end)

  defp lang(html),
    do: html |> LazyHTML.from_document() |> LazyHTML.query("html") |> LazyHTML.attribute("lang")

  defp link(html, label),
    do:
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query(~s(nav.lang a[lang="#{label}"]))

  defp next(response), do: recycle(response)

  @tag scenario: "monitoring-console/FR-028/S1"
  test "the switch keeps the choice across pages", %{conn: conn} do
    first = get(conn, "/gates?range=7d")
    [href] = first |> html_response(200) |> link("ru") |> LazyHTML.attribute("href")
    uri = URI.parse(href)

    assert uri.path == "/gates"
    assert URI.decode_query(uri.query) == %{"locale" => "ru", "range" => "7d"}

    chosen = get(conn, href)
    assert lang(html_response(chosen, 200)) == ["ru"]
    assert ru("Waiting") != "Waiting"

    for path <- ["/waiting", "/machines"] do
      html = chosen |> next() |> get(path) |> html_response(200)

      assert lang(html) == ["ru"]
      assert text(html, ~s(header nav a[href="/waiting"])) =~ ru("Waiting")
      assert link(html, "ru") |> LazyHTML.attribute("aria-current") == ["true"]
      assert link(html, "en") |> LazyHTML.attribute("aria-current") == []
    end

    first_render = chosen |> next() |> get("/waiting") |> html_response(200)
    {:ok, _view, connected} = chosen |> next() |> live("/waiting")

    assert text(connected, ~s(header nav a[aria-current="page"])) ==
             text(first_render, ~s(header nav a[aria-current="page"]))

    assert text(connected, ~s(header nav a[aria-current="page"])) =~ ru("Waiting")
  end

  @tag scenario: "monitoring-console/FR-028/S2"
  test "the cookie outlives the session", %{conn: conn} do
    response = get(conn, "/?locale=ru")
    %{value: value} = response.resp_cookies["console_locale"]

    html =
      build_conn()
      |> put_req_cookie("console_locale", value)
      |> get("/spend")
      |> html_response(200)

    assert lang(html) == ["ru"]
  end

  @tag scenario: "monitoring-console/FR-028/S3"
  test "an unknown language is English", %{conn: conn} do
    responses =
      Enum.map(["/?locale=fr", "/?locale=", "/?locale=ru%00"], &get(conn, &1)) ++
        [build_conn() |> put_req_cookie("console_locale", "xx") |> get("/")]

    for response <- responses do
      html = html_response(response, 200)

      assert lang(html) == ["en"]
      assert text(html, ~s(header nav a[href="/waiting"])) =~ "Waiting"
      refute Map.has_key?(response.resp_cookies, "console_locale")
    end
  end
end
