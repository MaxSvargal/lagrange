# protects: the reporter sends each change's forecast and recomputes it only on a new base or after an hour (coding-loop/FR-936)
defmodule Lagrange.Loop.ForecastReportTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.StateReporter
  alias Lagrange.Loop.Store.Hold

  @t0 ~U[2026-12-05 10:00:00Z]

  defp figures do
    %{
      streams: %{
        "gates" => %{
          median: 28,
          p20: 14,
          thin: false,
          same_day: 2,
          weekly: [28, 28, 28, 28]
        }
      }
    }
  end

  defp lines(n), do: Enum.map_join(1..n, fn i -> "- [ ] 1.#{i} Do it {tokens: 2000}\n" end)

  defp fixture(dir) do
    changes =
      for {name, n} <- [{"a", 8}, {"b", 4}, {"c", 4}], into: %{} do
        {name, %{tasks: lines(n), meta: "status: approved\nstream: gates\npriority: 2\n"}}
      end

    repo!(dir, changes, config: ~s([forecast: [wip: %{"gates" => 2}]]))
  end

  defp report(root, now) do
    me = self()

    StateReporter.report(root,
      seat: fn -> [] end,
      slots: fn -> 4 end,
      tickets: fn -> [] end,
      host: "h1",
      now: now,
      rates: fn ->
        send(me, :rates)
        figures()
      end,
      holds: {[], nil}
    )
  end

  defp last(root, subject) do
    for(
      %{"kind" => "state", "subject" => ^subject} = row <-
        Gatehouse.Events.read(root, with_test: true),
      do: row["data"]
    )
    |> List.last()
  end

  defp repo_name(root), do: Gatehouse.Events.context(root)["repo"]

  @tag scenario: "coding-loop/FR-936/S1"
  test "the change value carries its forecast", %{dir: dir} do
    root = fixture(dir)
    report(root, @t0)

    value = last(root, "openspec.change/#{repo_name(root)}/c")
    assert value["stream"] == "gates"
    assert value["priority"] == 2
    assert %{"start" => 2.0, "end" => 4.0, "rung" => 0} = value["forecast"]

    repo = last(root, "forecast.repo/#{repo_name(root)}")
    assert repo["base"] == Lagrange.Loop.Git.commit(root, "main")
    assert repo["streams"]["gates"]["end"] == 4.0
  end

  @tag scenario: "coding-loop/FR-936/S2"
  test "no recomputation within the hour", %{dir: dir} do
    root = fixture(dir)
    report(root, @t0)
    assert_received :rates

    report(root, DateTime.add(@t0, 20 * 60))
    refute_received :rates

    write!(root, "lib/more.ex", "defmodule More do\nend\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move the base"])
    report(root, DateTime.add(@t0, 21 * 60))
    assert_received :rates
  end

  @tag scenario: "coding-loop/FR-936/S1"
  test "an all-hold of another repository does not hold the forecast", %{dir: dir} do
    root = fixture(dir)

    place =
      &Ash.create!(
        Hold,
        %{repo_root: &1, target: "all", reason: "pause", by: "person", lifts: "resume"},
        action: :place
      )

    other = place.(Path.join(dir, "elsewhere"))

    holds = fn root ->
      StateReporter.report(root,
        seat: fn -> [] end,
        slots: fn -> 4 end,
        tickets: fn -> [] end,
        host: "h1",
        now: @t0,
        rates: fn -> figures() end
      )
    end

    holds.(root)
    assert last(root, "forecast.repo/#{repo_name(root)}")["held"] == nil

    Ash.update!(other, %{lifted_by: "person"}, action: :lift)
    place.(root)
    File.rm!(Path.join(Path.dirname(Gatehouse.Events.path(root)), "forecast.json"))
    holds.(root)
    assert is_binary(last(root, "forecast.repo/#{repo_name(root)}")["held"])
  end
end
