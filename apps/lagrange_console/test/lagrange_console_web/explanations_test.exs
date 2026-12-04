# protects: monitoring-console/FR-031 each page, figure and empty state says what it means
defmodule LagrangeConsoleWeb.ExplanationsTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  @pages ~w(/ /machines/dev1 /waiting /changes /gates /spend /delivery /metrics)
  @explained [".kpi", ".rm", "tr[data-figure]", ".ph", ".sub2"]

  defp page(conn, path, locale) do
    response = get(conn, path <> "?locale=" <> locale)
    {:ok, _view, html} = response |> recycle() |> live(path)
    html
  end

  defp explained(html) do
    doc = LazyHTML.from_document(html)

    for selector <- @explained,
        element <- LazyHTML.query(doc, selector),
        selector not in [".ph", ".sub2"] or
          Enum.count(LazyHTML.query(element, "[data-switch]")) > 0 do
      {selector, LazyHTML.query(element, ".tip")}
    end
  end

  defp tips(html),
    do:
      html |> LazyHTML.from_document() |> LazyHTML.query(".tip") |> LazyHTML.attribute("data-tip")

  @tag scenario: "monitoring-console/FR-031/S1"
  test "every figure explains itself on hover", %{conn: conn} do
    everything()

    for path <- @pages do
      [en, ru] = for locale <- ~w(en ru), do: page(conn, path, locale)

      for {html, locale} <- [{en, "en"}, {ru, "ru"}] do
        assert count(html, "p.lead") == 0, "#{path} (#{locale}) holds a lead"
        assert count(html, ".hint") == 0, "#{path} (#{locale}) holds a hint"

        for {selector, tips} <- explained(html) do
          assert Enum.count(tips) == 1,
                 "#{path} (#{locale}): a #{selector} holds #{Enum.count(tips)} tips"

          assert [text] = LazyHTML.attribute(tips, "data-tip")
          assert String.length(text) > 20
          assert LazyHTML.attribute(tips, "tabindex") == ["0"]
        end
      end

      assert tips(en) != [] and tips(en) != tips(ru), "#{path} tips are not translated"
    end
  end

  @empty_pages ~w(/ /machines /waiting /changes /gates /delivery)
  @empty_texts ["p.idle", "li.muted", ".empty"]

  defp empties(html) do
    doc = LazyHTML.from_document(html)

    for selector <- @empty_texts,
        element <- LazyHTML.query(doc, selector),
        do: LazyHTML.text(element) |> String.trim()
  end

  @tag scenario: "monitoring-console/FR-031/S2"
  test "an empty page says so in a few words", %{conn: conn} do
    for path <- @empty_pages do
      en = empties(page(conn, path, "en"))
      ru = empties(page(conn, path, "ru"))
      assert en != [], "#{path} shows no empty text"
      assert length(en) == length(ru)

      for {e, r} <- Enum.zip(en, ru) do
        assert length(String.split(e)) <= 8, "#{path}: #{inspect(e)} is long"
        assert Regex.match?(~r/\p{Cyrillic}/u, r), "#{path}: #{inspect(r)} is not Russian"
      end
    end
  end
end
