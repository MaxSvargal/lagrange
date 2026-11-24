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

  @tag scenario: "monitoring-console/FR-006/S1"
  test "a new batch reaches an open chart", %{view: view} do
    [shown] = :persistent_term.get({LagrangeConsoleWeb.Test.ChartLive, self()})
    fresh = point(0, 0.4)
    points([shown, fresh])

    send(view.pid, {:batch, "dev1", 2})

    assert_push_event(view, "chart-append", %{id: "cpu", points: [[at, 0.4]]}, 5_000)
    assert at == DateTime.to_unix(fresh.at, :millisecond)
    assert_receive {:read, from, _to}
    assert DateTime.compare(from, shown.at) == :eq
    refute_receive {:read, _, _}
    assert view |> element(".resolution") |> render() =~ "raw"
  end

  @tag scenario: "monitoring-console/FR-006/S2"
  test "a long range names a coarser resolution", %{view: view} do
    view |> element(~s(button[phx-value-range="30d"])) |> render_click()

    assert_receive {:read, from, to}
    assert DateTime.diff(to, from) == 2_592_000
    assert view |> element(".resolution") |> render() =~ "hour"
    assert_push_event(view, "chart-load", %{id: "cpu", resolution: :hour})
  end

  test "a share is charted in percent and bytes in GB" do
    for {unit, value, shown} <- [{"%", 0.25, 25.0}, {"GB", 2.8e10, 28.0}, {nil, 3, 3}] do
      shown_first = point(-60, value)
      points([shown_first])

      {:ok, view, _html} =
        live_isolated(build_conn(), LagrangeConsoleWeb.Test.ChartLive,
          session: %{"test" => self(), "unit" => unit}
        )

      assert_push_event(view, "chart-load", %{unit: ^unit, points: [[_at, ^shown]]})

      points([shown_first, point(0, value)])
      send(view.pid, {:batch, "dev1", 2})
      assert_push_event(view, "chart-append", %{points: appended}, 5_000)
      assert [_at, ^shown] = List.last(appended)
    end
  end

  test "a chart with no data says so" do
    points([])

    {:ok, view, _html} =
      live_isolated(build_conn(), LagrangeConsoleWeb.Test.ChartLive, session: %{"test" => self()})

    assert has_element?(view, ".empty")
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

    for {key, word} <- words, key not in @status_keys do
      refute String.contains?(script, ~s("#{word}")), "the script holds \"#{word}\""

      if String.contains?(word, " "),
        do: refute(String.contains?(script, word), "the script holds #{word}")
    end

    refute script =~ "toLocaleString(undefined"
    assert script =~ "document.documentElement.lang"
  end
end
