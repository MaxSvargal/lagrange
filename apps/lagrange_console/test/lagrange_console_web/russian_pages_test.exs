# protects: monitoring-console/FR-029 every page renders in Russian with nothing left untranslated
defmodule LagrangeConsoleWeb.RussianPagesTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  @po Path.expand("../../priv/gettext/ru/LC_MESSAGES/default.po", __DIR__)
  @pages ~w(/ /machines /machines/dev1 /machines/mac-new /waiting /changes /gates /spend /delivery /metrics)
  @empty_pages ~w(/ /machines /waiting /changes /gates /spend /delivery /metrics)
  @skip ~w(code script style)

  setup do
    me = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:lagrange_console, :gettext, :missing],
      fn _event, _measure, meta, _config -> send(me, {:missing, meta.msgctxt, meta.msgid}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
  end

  defp english do
    for %Expo.Message.Singular{} = m <- Expo.PO.parse_file!(@po).messages,
        msgid = IO.iodata_to_binary(m.msgid),
        not String.contains?(msgid, "%{"),
        msgid != IO.iodata_to_binary(m.msgstr),
        into: MapSet.new(),
        do: msgid
  end

  defp nodes({tag, _attrs, _children}) when tag in @skip, do: []
  defp nodes({_tag, _attrs, children}), do: Enum.flat_map(children, &nodes/1)
  defp nodes(text) when is_binary(text), do: [String.trim(text)]
  defp nodes(_comment), do: []

  defp texts(html),
    do: html |> LazyHTML.from_document() |> LazyHTML.to_tree() |> Enum.flat_map(&nodes/1)

  defp cyrillic?(text), do: Regex.match?(~r/\p{Cyrillic}/u, text)

  defp plots(html) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query("[data-plot]")
    |> LazyHTML.attribute("data-plot")
    |> Enum.map(&JSON.decode!/1)
  end

  defp render_both(conn, path) do
    response = get(conn, path <> "?locale=ru")
    first = html_response(response, 200)
    {:ok, view, connected} = response |> recycle() |> live(path)
    {first, view, connected}
  end

  defp check(html, english, path) do
    left = Enum.filter(texts(html), &MapSet.member?(english, &1))
    assert left == [], "English left on #{path}: #{inspect(left)}"

    for plot <- plots(html), {_key, word} <- plot["words"], Regex.match?(~r/\p{L}{2}/u, word) do
      assert cyrillic?(word), "chart word #{inspect(word)} on #{path}"
    end
  end

  defp missing do
    receive do
      {:missing, msgctxt, msgid} -> [{msgctxt, msgid} | missing()]
    after
      0 -> []
    end
  end

  @tag scenario: "monitoring-console/FR-029/S2"
  test "every page renders in Russian with nothing left untranslated", %{conn: conn} do
    everything()
    english = english()

    for path <- @pages do
      {first, view, connected} = render_both(conn, path)
      check(first, english, path)
      check(connected, english, path)
      render(view)
    end

    {first, _view, connected} = render_both(conn, "/machines/dev1")
    check(first, english, "/machines/dev1")
    check(connected, english, "/machines/dev1")

    lost = conn |> get("/no-such-page?locale=ru") |> html_response(404)
    check(lost, english, "a missing page")
    assert lost =~ ~s(lang="ru")

    assert missing() == []
  end

  @tag scenario: "monitoring-console/FR-029/S2"
  test "every page with no records renders in Russian", %{conn: conn} do
    english = english()

    for path <- @empty_pages do
      {first, _view, connected} = render_both(conn, path)
      check(first, english, path)
      check(connected, english, path)
    end

    assert missing() == []
  end
end
