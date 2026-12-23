defmodule Lagrange.Loop.TokensTest do
  # protects: coding-loop/FR-2107 the token rows per day, account, role and model;
  # coding-loop/FR-2108 limit hits, held minutes, the forecast learned with no plan
  # and its replayed error; coding-loop/FR-2109 cache affinity and prefix breaks.
  # Pure over turn and hold maps, as `Tokens.load/2` reads them.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Tokens

  @day ~U[2026-12-05 00:00:00Z]

  defp at(hour, minute \\ 0, day \\ 0),
    do: DateTime.add(@day, day * 86_400 + hour * 3600 + minute * 60)

  defp turn(at, account, fields \\ %{}) do
    Map.merge(
      %{
        at: at,
        account: account,
        role: "coder",
        model: "opus",
        repo: "r",
        change: "c",
        task: "1.1",
        new_session: false,
        usage_reported: true,
        calls: 1,
        input: 0,
        cache_creation: 0,
        cache_write_5m: 0,
        cache_write_1h: 0,
        cache_read: 0,
        output: 0,
        weighted: 0,
        peak: 0,
        first_read: nil,
        readings: []
      },
      fields
    )
  end

  defp hold(account, at, until, kind \\ "rate_limit"),
    do: %{account: account, reason: "#{kind} refused on #{account}", at: at, until: until}

  defp data(turns, holds \\ [], closed \\ [], landed \\ []),
    do: %{turns: turns, holds: holds, closed: closed, landed: landed}

  defp report(data), do: Tokens.report(data, @day, at(0, 0, 1))

  describe "coding-loop/FR-2107 the rows" do
    @tag scenario: "coding-loop/FR-2107/S1"
    test "one row per account, role and model, the day's line and the top turns" do
      turns = [
        turn(at(1), "A", %{
          calls: 3,
          input: 10,
          cache_creation: 1000,
          cache_write_1h: 1000,
          cache_read: 9000,
          output: 100,
          weighted: 2000,
          peak: 10_010
        }),
        turn(at(2), "A", %{calls: 2, cache_read: 10_000, output: 50, weighted: 1250}),
        turn(at(3), "A", %{calls: nil, cache_read: 5000, output: 10, weighted: 550}),
        turn(at(4), "B", %{
          role: "reviewer",
          model: "sonnet",
          input: 100,
          cache_creation: 200,
          cache_write_5m: 200,
          cache_read: 700,
          output: 20,
          weighted: 500
        }),
        turn(at(5), "B", %{role: "reviewer", model: "sonnet", calls: 0, usage_reported: false}),
        turn(at(23, 0, -1), "A", %{weighted: 999_999})
      ]

      r = report(data(turns, [], [at(6), at(7)], [at(8)]))

      assert [a, b] = r["rows"]

      assert Map.take(
               a,
               ~w(day account role model turns calls input cache_write cache_write_1h
                             cache_write_5m cache_read output weighted read_share context_per_call)
             ) ==
               %{
                 "day" => "2026-12-05",
                 "account" => "A",
                 "role" => "coder",
                 "model" => "opus",
                 "turns" => 3,
                 "calls" => 5,
                 "input" => 10,
                 "cache_write" => 1000,
                 "cache_write_1h" => 1000,
                 "cache_write_5m" => 0,
                 "cache_read" => 24_000,
                 "output" => 160,
                 "weighted" => 3800,
                 "read_share" => 0.9596,
                 "context_per_call" => 4002
               }

      assert {b["account"], b["role"], b["turns"], b["read_share"], b["context_per_call"]} ==
               {"B", "reviewer", 2, 0.7, 1000}

      assert [day] = r["days"]

      assert Map.take(day, ~w(day turns no_usage weighted closed landed per_closed per_landed)) ==
               %{
                 "day" => "2026-12-05",
                 "turns" => 5,
                 "no_usage" => 1,
                 "weighted" => 4300,
                 "closed" => 2,
                 "landed" => 1,
                 "per_closed" => 2150,
                 "per_landed" => 4300
               }

      assert Enum.map(r["top"], & &1["weighted"]) == [2000, 1250, 550, 500, 0]
      assert Enum.any?(Tokens.lines(r), &(&1 =~ "no usage 1"))
    end
  end

  describe "coding-loop/FR-2108 the limit windows" do
    @tag scenario: "coding-loop/FR-2108/S1"
    test "hits and held minutes; a sign-in hold counts neither" do
      holds = [
        hold("A", at(10), at(11)),
        hold("A", at(10, 30), at(11, 30)),
        %{account: "A", reason: "not signed in on A", at: at(12), until: at(13)}
      ]

      r = report(data([], holds))
      w = Enum.find(r["windows"], &(&1["account"] == "A" and &1["window"] == "five_hour"))

      assert w["days"] == [%{"day" => "2026-12-05", "hits" => 2, "held_minutes" => 90}]
      assert {w["hits"], w["held_minutes"]} == {2, 90}

      weekly = Enum.find(r["windows"], &(&1["account"] == "A" and &1["window"] == "seven_day"))
      assert {weekly["hits"], weekly["held_minutes"]} == {0, 0}
    end

    @tag scenario: "coding-loop/FR-2168/S4"
    test "a family hold counts under its family window, not the account-wide one or a new account" do
      r = report(data([], [hold("A@opus", at(10), at(12), "quota")]))

      assert Enum.all?(r["windows"], &(&1["account"] == "A"))
      by = Map.new(r["windows"], &{&1["window"], {&1["hits"], &1["held_minutes"]}})
      assert by["seven_day_opus"] == {1, 120}
      assert by["seven_day"] == {0, 0}
      assert Enum.any?(Tokens.lines(r), &(&1 =~ "window A seven_day_opus  hits 1  held 120 min"))
    end

    @tag scenario: "coding-loop/FR-2108/S2"
    test "the capacity is learned from a hit and the run-out read with no plan" do
      reading = %{
        "window" => "five_hour",
        "status" => "allowed",
        "utilization" => 0.05,
        "resets_at" => DateTime.to_unix(at(15, 30))
      }

      turns =
        for(h <- 1..4, do: turn(at(h, 30), "A", %{weighted: 250_000})) ++
          [
            turn(at(10, 45), "A", %{weighted: 200_000}),
            turn(at(11, 30), "A", %{weighted: 200_000, readings: [reading]})
          ]

      f = Tokens.forecast(data(turns, [hold("A", at(5), at(6))]), "A", "five_hour", at(12))

      assert f == %{
               "account" => "A",
               "window" => "five_hour",
               "capacity" => 1_000_000,
               "used" => 400_000,
               "rate_per_hour" => 200_000,
               "exhausts_at" => "2026-12-05T15:00:00Z",
               "resets_at" => "2026-12-05T15:30:00Z",
               "short" => true
             }

      none = Tokens.forecast(data([]), "A", "five_hour", at(12))
      assert {none["capacity"], none["exhausts_at"], none["short"]} == {nil, nil, false}
    end

    @tag scenario: "coding-loop/FR-2108/S3"
    test "the forecast is replayed hourly against the hit" do
      reading = %{
        "window" => "five_hour",
        "status" => "allowed",
        "utilization" => 0.02,
        "resets_at" => DateTime.to_unix(at(15))
      }

      before = for h <- 1..4, do: turn(at(h, 30, -1), "A", %{weighted: 250_000})

      window =
        [turn(at(10, 30), "A", %{weighted: 250_000, readings: [reading]})] ++
          for h <- 11..13, do: turn(at(h, 30), "A", %{weighted: 250_000})

      holds = [
        hold("A", at(5, 0, -1), at(6, 0, -1)),
        hold("A", at(13, 45), at(15)),
        hold("B", at(13), at(14))
      ]

      r = report(data(before ++ window, holds))
      a = Enum.find(r["windows"], &(&1["account"] == "A" and &1["window"] == "five_hour"))
      b = Enum.find(r["windows"], &(&1["account"] == "B" and &1["window"] == "five_hour"))

      assert {a["hits"], a["forecasts"], a["error_minutes"], a["unforecast"]} == {1, 3, 15, 0}
      assert {b["hits"], b["forecasts"], b["error_minutes"], b["unforecast"]} == {1, 0, nil, 1}
    end
  end

  describe "coding-loop/FR-2109 cache affinity and prefix breaks" do
    @tag scenario: "coding-loop/FR-2109/S1"
    test "a warm turn is affine on its change's previous account" do
      turns = [
        turn(at(10), "A"),
        turn(at(10, 10), "A"),
        turn(at(10, 20), "B"),
        turn(at(12, 20), "A")
      ]

      assert report(data(turns))["affinity"] == [
               %{"day" => "2026-12-05", "warm" => 2, "affine" => 1, "share" => 0.5}
             ]
    end

    @tag scenario: "coding-loop/FR-2109/S2"
    test "a warm new session that reads under 0.9 of the prefix is a break" do
      turns =
        for {minute, read} <- [{0, 0}, {5, 30_000}, {10, 30_000}, {15, 30_000}, {20, 8000}] do
          turn(at(10, minute), "A", %{new_session: true, first_read: read, task: "#{minute}"})
        end

      assert [break] = report(data(turns))["breaks"]

      assert Map.take(break, ~w(repo account task first_read prefix)) ==
               %{
                 "repo" => "r",
                 "account" => "A",
                 "task" => "20",
                 "first_read" => 8000,
                 "prefix" => 30_000
               }
    end
  end

  describe "coding-loop/FR-2159 the tier lines" do
    @tag scenario: "coding-loop/FR-2159/S1"
    test "one line per start tier, coder turns only, the escalated task under mechanical" do
      tier = fn tier, start -> %{tier: tier, start_tier: start} end

      turns = [
        turn(
          at(1),
          "A",
          Map.merge(tier.("mechanical", "mechanical"), %{task: "1.1", weighted: 100, cost: 0.5})
        ),
        turn(
          at(2),
          "A",
          Map.merge(tier.("standard", "mechanical"), %{task: "1.1", weighted: 300, cost: 1.5})
        ),
        turn(
          at(3),
          "A",
          Map.merge(tier.("mechanical", "mechanical"), %{task: "1.2", weighted: 50})
        ),
        turn(at(4), "A", Map.merge(tier.("standard", "standard"), %{task: "2.1", weighted: 200})),
        turn(at(5), "A", %{
          role: "reviewer",
          task: nil,
          weighted: 1000,
          tier: nil,
          start_tier: nil
        })
      ]

      tasks = [
        %{key: {"r", "c", "1.1"}, at: at(2, 30), failed: 2},
        %{key: {"r", "c", "1.2"}, at: at(3, 30), failed: 0},
        %{key: {"r", "c", "2.1"}, at: at(4, 30), failed: 0}
      ]

      report = report(Map.put(data(turns), :tasks, tasks))

      assert report["tiers"] == [
               %{
                 "tier" => "mechanical",
                 "closed" => 2,
                 "per_closed" => 225,
                 "cost_per_closed" => 1.0,
                 "first_pass" => 0.5,
                 "escalations" => 1
               },
               %{
                 "tier" => "standard",
                 "closed" => 1,
                 "per_closed" => 200,
                 "cost_per_closed" => nil,
                 "first_pass" => 1.0,
                 "escalations" => 0
               }
             ]

      assert Enum.any?(report["rows"], &(&1["role"] == "reviewer" and &1["tier"] == nil))

      assert "tier mechanical  closed 2  per closed task 225  cost per closed task 1.0  first pass 50.0%  escalations 1" in Tokens.lines(
               report
             )
    end
  end

  describe "coding-loop/FR-2164 brief tokens in the tier lines" do
    test "a briefed task is shown apart under brief, its brief and coder tokens counted, its standard coder no escalation" do
      turns = [
        turn(at(1), "A", %{
          role: "brief",
          tier: "brief",
          start_tier: "deep",
          task: "1.1",
          weighted: 40
        }),
        turn(at(2), "A", %{tier: "standard", start_tier: "standard", task: "1.1", weighted: 60}),
        turn(at(3), "A", %{tier: "deep", start_tier: "deep", task: "1.2", weighted: 500})
      ]

      tasks = [
        %{key: {"r", "c", "1.1"}, at: at(2, 30), failed: 0},
        %{key: {"r", "c", "1.2"}, at: at(3, 30), failed: 0}
      ]

      assert [%{"tier" => "brief"} = brief, %{"tier" => "deep", "per_closed" => 500}] =
               report(Map.put(data(turns), :tasks, tasks))["tiers"]

      assert {brief["closed"], brief["per_closed"], brief["escalations"]} == {1, 100, 0}
    end
  end

  describe "coding-loop/FR-2166 cost per closed task, coding-loop/FR-2167 the gap list" do
    test "the day's cost over its closed tasks, not over all turns" do
      turns = [
        turn(at(1), "A", %{cost: 0.6, cost_unpriced: 5}),
        turn(at(2), "A", %{cost: 0.4, cost_gap: %{"computed" => 0.4, "cli" => 0.5}}),
        turn(at(3), "A", %{cost: nil})
      ]

      [day] = report(data(turns, [], [at(2, 30), at(3, 30)]))["days"]
      assert day["cost"] == 1.0
      assert day["cost_per_closed"] == 0.5
      assert day["unpriced_tokens"] == 5

      assert Enum.any?(
               Tokens.lines(report(data(turns, [], [at(2, 30)]))),
               &String.contains?(&1, "cost 1.0 (1.0 per closed task")
             )
    end

    test "the week's gaps are listed with their share of turns" do
      turns = [
        turn(at(1), "A", %{cost: 0.4, cost_gap: %{"computed" => 0.4, "cli" => 0.5}}),
        turn(at(2), "A", %{cost: 0.4})
      ]

      report = report(data(turns))
      assert %{"turns" => [%{"computed" => 0.4, "cli" => 0.5}], "share" => 0.5} = report["gaps"]
      lines = Tokens.lines(report, gaps: true)
      assert Enum.any?(lines, &String.contains?(&1, "computed 0.4  cli 0.5"))
      assert Enum.any?(lines, &String.starts_with?(&1, "cost gaps 1, 50.0% of turns; "))
    end

    @tag scenario: "coding-loop/FR-12245/S1"
    test "eighty gaps are one line with the three largest, the list behind --gaps" do
      turns =
        for n <- 1..80 do
          cli = if n in [7, 30, 61], do: 100.0 + n, else: 0.5

          turn(at(1), "A", %{
            task: "1.#{n}",
            cost: 0.4,
            cost_gap: %{"computed" => 0.4, "cli" => cli}
          })
        end

      report = report(data(turns))
      lines = Tokens.lines(report)
      assert [line] = Enum.filter(lines, &String.contains?(&1, "cost gap"))

      assert line =~
               ~r/^cost gaps 80, 100\.0% of turns; largest: \S+ 1\.61 computed 0\.4 cli 161\.0; \S+ 1\.30 .*; \S+ 1\.7 [^;]*; all: mix lagrange\.loop metrics --tokens --gaps$/

      full = Tokens.lines(report, gaps: true)
      assert length(Enum.filter(full, &String.starts_with?(&1, "cost gap "))) == 80
      assert line in full
      assert length(report["gaps"]["turns"]) == 80
    end
  end

  describe "coding-loop/FR-2161 the scout rows" do
    test "a turn's scout figures become a row of role scout" do
      d = %{
        "scout_calls" => 3,
        "scout_input" => 6,
        "scout_cache_creation" => 100,
        "scout_cache_read" => 200,
        "scout_output" => 28,
        "scout_weighted" => 77,
        "scout_over_100k" => 1
      }

      turns = [
        turn(at(1), "A", %{calls: 2, input: 4, weighted: 500}) |> Map.put(:scout, scout_of(d))
      ]

      rows = report(data(turns))["rows"]
      assert [coder, scout] = Enum.sort_by(rows, & &1["role"])
      assert coder["role"] == "coder" and coder["weighted"] == 500
      assert %{"calls" => 3, "weighted" => 77, "input" => 6, "scout_over_100k" => 1} = scout

      assert Enum.any?(
               Tokens.lines(report(data(turns))),
               &String.contains?(&1, "calls over 100K 1")
             )
    end

    defp scout_of(d) do
      %{
        calls: d["scout_calls"],
        input: d["scout_input"],
        cache_creation: d["scout_cache_creation"],
        cache_write_5m: 0,
        cache_write_1h: 0,
        cache_read: d["scout_cache_read"],
        output: d["scout_output"],
        weighted: d["scout_weighted"],
        over_100k: d["scout_over_100k"]
      }
    end
  end
end
