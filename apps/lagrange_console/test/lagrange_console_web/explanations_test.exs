# protects: monitoring-console/FR-031 each page, figure and empty state says what it means
defmodule LagrangeConsoleWeb.ExplanationsTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  import LagrangeConsoleWeb.Fixtures

  @pages ~w(/ /machines/dev1 /waiting /changes /gates /spend /delivery /metrics)
  @explained [".kpi", ".rm", "tr[data-figure]", ".chart-panel"]

  defp ru(msgid),
    do:
      Gettext.with_locale(LagrangeConsoleWeb.Gettext, "ru", fn ->
        Gettext.gettext(LagrangeConsoleWeb.Gettext, msgid)
      end)

  defp page(conn, path, locale) do
    response = get(conn, path <> "?locale=" <> locale)
    {:ok, _view, html} = response |> recycle() |> live(path)
    html
  end

  defp sentences(text),
    do:
      text |> String.split(~r/[.!?](\s|$)/u, trim: true) |> Enum.reject(&(String.trim(&1) == ""))

  defp hints(html) do
    doc = LazyHTML.from_document(html)

    for selector <- @explained, element <- LazyHTML.query(doc, selector) do
      {selector, element |> LazyHTML.query(".hint") |> Enum.count()}
    end
  end

  @tag scenario: "monitoring-console/FR-031/S1"
  test "every page explains itself", %{conn: conn} do
    everything()

    for path <- @pages do
      [en, ru] = for locale <- ~w(en ru), do: page(conn, path, locale)

      for {html, locale} <- [{en, "en"}, {ru, "ru"}] do
        assert count(html, "p.lead") == 1, "#{path} (#{locale}) has no single lead"
        assert length(sentences(text(html, "p.lead"))) in 2..4, "#{path} (#{locale}) lead length"

        for {selector, n} <- hints(html),
            do: assert(n == 1, "#{path} (#{locale}): a #{selector} holds #{n} hints")
      end

      assert text(en, "p.lead") != text(ru, "p.lead")
      assert text(en, ".hint") != text(ru, ".hint")
    end
  end

  @empty [
    {"/", "#landing",
     "Nothing is queued to join the main version. That is normal between batches of work."},
    {"/", "#timeline",
     "No work ran in this period. Either nothing was planned or work is paused; the Waiting page shows what holds it."},
    {"/", "#wait-summary", "Nothing is waiting for an answer. That is good: no work is held up."},
    {"/machines", ".panel",
     "No server works on this project yet. Choose all projects to see every server."},
    {"/waiting", "#waits", "Nothing is waiting for an answer. That is good: no work is held up."},
    {"/waiting", "#answered",
     "No question has been answered in this period yet, so there is no answer time to show."},
    {"/changes", ".panel",
     "No improvement has been reported yet. The plan appears here once the projects send it."},
    {"/changes", "#estimate-actual",
     "No improvement has used AI work yet, so estimates cannot be compared with actual cost."},
    {"/gates", "#steps",
     "No quality check ran in this period. That is normal when no work was done; if work was done, the checks may not be reporting."},
    {"/gates", "#failed", "No quality check failed in this period. That is good."},
    {"/spend", "#limits",
     "No subscription reports its limit yet, so how much is left is unknown."},
    {"/spend", "#accounts",
     "The AI assistants did no work in this period, so there is nothing to pay for."},
    {"/spend", "#archived", "No finished improvement has its cost recorded yet."},
    {"/delivery", "#reds", "No check failed in this period. That is good."},
    {"/delivery", "#tokens", "The AI assistants did no recorded work in this period."},
    {"/delivery", "#per-change",
     "No task was accepted into the main version in this period. If work was under way, it may be waiting; see the Waiting page."}
  ]

  @tag scenario: "monitoring-console/FR-031/S2"
  test "an empty page says why and whether that is good", %{conn: conn} do
    for {path, selector, msgid} <- @empty,
        {locale, words} <- [{"en", msgid}, {"ru", ru(msgid)}] do
      html = page(conn, path, locale)

      assert text(html, selector) =~ words, "#{path} #{selector} (#{locale})"
      refute html =~ "Nothing queued."
      refute html =~ "No runs in this window."
    end

    assert ru("No quality check failed in this period. That is good.") !=
             "No quality check failed in this period. That is good."
  end
end
