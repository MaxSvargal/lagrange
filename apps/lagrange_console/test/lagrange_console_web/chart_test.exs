# protects: monitoring-console/FR-006 every chart reads its range at the storage's resolution and updates live
defmodule LagrangeConsoleWeb.ChartTest do
  use ExUnit.Case, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  @endpoint LagrangeConsoleWeb.Endpoint

  setup do
    on_exit(fn -> :persistent_term.erase({LagrangeConsoleWeb.Test.ChartLive, self()}) end)
    :persistent_term.put({LagrangeConsoleWeb.Test.ChartLive, self()}, [point(-60, 0.2)])

    {:ok, view, _html} =
      live_isolated(build_conn(), LagrangeConsoleWeb.Test.ChartLive, session: %{"test" => self()})

    render(view)
    drain()
    %{view: view}
  end

  defp drain do
    receive do
      {:read, _from, _to} -> drain()
    after
      0 -> :ok
    end
  end

  defp point(offset, value), do: %{at: DateTime.add(DateTime.utc_now(), offset), value: value}

  defp points(list), do: :persistent_term.put({LagrangeConsoleWeb.Test.ChartLive, self()}, list)

  defp plot(view) do
    [json] =
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#cpu")
      |> LazyHTML.attribute("data-plot")

    JSON.decode!(json)
  end

  defp resolution(view),
    do:
      view
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("[data-resolution]")
      |> LazyHTML.attribute("data-resolution")

  @tag scenario: "monitoring-console/FR-006/S1"
  test "a new batch reaches an open chart", %{view: view} do
    [shown] = :persistent_term.get({LagrangeConsoleWeb.Test.ChartLive, self()})
    fresh = point(0, 0.4)
    points([shown, fresh])

    send(view.pid, {:batch, "dev1", 2})
    render(view)

    assert %{"series" => [%{"data" => [_, [at, 0.4]]}]} = plot(view)
    assert at == DateTime.to_unix(fresh.at, :millisecond)
    assert_receive {:read, from, to}
    assert DateTime.diff(to, from) == 3600
    assert resolution(view) == ["raw"]
  end

  @tag scenario: "monitoring-console/FR-006/S2"
  test "a long range names a coarser resolution" do
    {:ok, view, _html} =
      live_isolated(build_conn(), LagrangeConsoleWeb.Test.ChartLive,
        session: %{"test" => self(), "range" => 2_592_000}
      )

    assert_receive {:read, from, to}
    assert DateTime.diff(to, from) == 2_592_000
    assert resolution(view) == ["hour"]
  end

  test "a series is charted at its scale" do
    points([point(-60, 2.8e10)])

    {:ok, view, _html} =
      live_isolated(build_conn(), LagrangeConsoleWeb.Test.ChartLive,
        session: %{"test" => self(), "scale" => 1.0e-9}
      )

    assert %{"series" => [%{"data" => [[_at, shown]]}]} = plot(view)
    assert_in_delta shown, 28.0, 1.0e-9
  end

  test "a chart with no data hands the script its empty word" do
    points([])

    {:ok, view, _html} =
      live_isolated(build_conn(), LagrangeConsoleWeb.Test.ChartLive, session: %{"test" => self()})

    assert %{"series" => [%{"data" => []}], "words" => %{"empty" => "no data in this range"}} =
             plot(view)
  end

  @script Path.expand("../../priv/static/assets/console.js", __DIR__)
  @status_keys ~w(done running approved draft)

  @tag scenario: "monitoring-console/FR-030/S3"
  test "the chart script holds no English word and no browser locale" do
    script = File.read!(@script)

    words =
      Gettext.with_locale(LagrangeConsoleWeb.Gettext, "en", fn ->
        LagrangeConsoleWeb.Chart.words()
      end)

    for {key, word} <- words, key not in @status_keys, not String.starts_with?(key, "view_") do
      refute String.contains?(script, ~s("#{word}")), "the script holds \"#{word}\""

      if String.contains?(word, " "),
        do: refute(String.contains?(script, word), "the script holds #{word}")
    end

    refute script =~ "toLocaleString(undefined"
    assert script =~ "document.documentElement.lang"
  end
end
