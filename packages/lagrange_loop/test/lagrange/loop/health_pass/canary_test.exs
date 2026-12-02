defmodule Lagrange.Loop.HealthPass.CanaryTest do
  # protects: coding-loop/FR-1913 the hourly canary's stage timers: each stage
  # counts from the stage before it, the first one over its bound is the one
  # finding canary:STAGE, and a round whose stages all came is late only when
  # its start is older than the start bound.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.HealthPass.Canary

  @t0 ~U[2026-11-29 10:00:00Z]

  defp at(minutes), do: DateTime.add(@t0, minutes * 60)

  defp times_until(reached) do
    stages = [started: 0, picked: 5, coded: 20, gated: 40, landed: 70, seen: 80]

    for {stage, minutes} <- stages do
      {stage, if(Keyword.has_key?(reached, stage), do: at(minutes))}
    end
  end

  defp keys(findings), do: Enum.map(findings, & &1.key)

  describe "coding-loop/FR-1913 the stage timers" do
    @tag scenario: "coding-loop/FR-1913/S1"
    test "a round whose every stage came in its bound has no finding" do
      times = times_until(started: 0, picked: 0, coded: 0, gated: 0, landed: 0, seen: 0)
      assert Canary.late(times, at(90)) == []
    end

    @tag scenario: "coding-loop/FR-1913/S1"
    test "a stage still inside its bound is no finding yet" do
      assert Canary.late(times_until(started: 0), at(14)) == []
      assert Canary.late(times_until(started: 0, picked: 0), at(5 + 44)) == []
    end

    @tag scenario: "coding-loop/FR-1913/S2"
    test "each stage over its bound names itself and only itself" do
      cases = [
        {[started: 0], 16, "canary:picked"},
        {[started: 0, picked: 0], 5 + 46, "canary:coded"},
        {[started: 0, picked: 0, coded: 0], 20 + 46, "canary:gated"},
        {[started: 0, picked: 0, coded: 0, gated: 0], 40 + 61, "canary:landed"},
        {[started: 0, picked: 0, coded: 0, gated: 0, landed: 0], 70 + 61, "canary:seen"}
      ]

      for {reached, minutes, key} <- cases do
        assert [finding] = Canary.late(times_until(reached), at(minutes))
        assert finding.key == key
        assert finding.cause =~ "over its bound of"
        assert finding.evidence != nil and finding.act != nil
      end
    end

    @tag scenario: "coding-loop/FR-1913/S2"
    test "a later stage's time does not hide an earlier missing one" do
      times = Keyword.put(times_until(started: 0), :landed, at(70))
      assert keys(Canary.late(times, at(30))) == ["canary:picked"]
    end

    @tag scenario: "coding-loop/FR-1913/S3"
    test "no round at all, or a finished round older than two hours, is canary:started" do
      assert keys(Canary.late(times_until([]), at(0))) == ["canary:started"]
      all = times_until(started: 0, picked: 0, coded: 0, gated: 0, landed: 0, seen: 0)
      assert Canary.late(all, at(119)) == []
      assert keys(Canary.late(all, at(121))) == ["canary:started"]
    end

    @tag scenario: "coding-loop/FR-1913/S4"
    test "the steward sees the canary by its first row after the landing" do
      log =
        Enum.join(
          [
            "date\tsession\trepo\twhat",
            "#{DateTime.to_iso8601(at(60))}\tsteward\tcanary\tresult checkout: ok: moved",
            "#{DateTime.to_iso8601(at(75))}\tsteward\tlagrange\tresult answer: ok: x",
            "#{DateTime.to_iso8601(at(78))}\tsteward\tcanary\tresult checkout: ok: moved"
          ],
          "\n"
        )

      assert Canary.seen_in(log, "canary", at(70)) == at(78)
      assert Canary.seen_in(log, "canary", at(79)) == nil
    end
  end

  describe "coding-loop/FR-1913 the faults of 2026-12-02, each one alert inside the hour" do
    defp event(kind, minutes, data \\ %{}),
      do: %{kind: kind, inserted_at: at(minutes), data: data}

    defp gate(minutes, outcome, place, log \\ nil),
      do:
        event("gate_run", minutes, %{
          "outcome" => outcome,
          "route" => %{"place" => place},
          "log" => log
        })

    defp round_of(runs, events, log \\ ""),
      do: Canary.stage_times(at(0), Enum.map(runs, &at/1), events, log, "canary")

    defp alert(times, onset, minutes) do
      assert minutes - onset < 60
      assert [finding] = Canary.late(times, at(minutes))
      finding.key
    end

    @tag scenario: "coding-loop/FR-1913/S2"
    test "a deps cache that does not match its lock, or is a link, is canary:gated" do
      mismatch = "lock mismatch: the dependency is out of date"

      events = [
        event("turn", 20),
        gate(30, "red", "remote", mismatch),
        gate(40, "red", "remote", mismatch)
      ]

      times = round_of([5], events)

      assert times[:coded] == at(20) and times[:gated] == nil
      assert Canary.late(times, at(20 + 44)) == []
      assert alert(times, 30, 20 + 46) == "canary:gated"
    end

    @tag scenario: "coding-loop/FR-1913/S2"
    test "a stale usage-limit hold while the account answers is canary:coded" do
      times = round_of([5], [event("held", 6, %{"key" => "usage:account"})])

      assert times[:picked] == at(5) and times[:coded] == nil
      assert alert(times, 6, 5 + 46) == "canary:coded"
    end

    @tag scenario: "coding-loop/FR-1913/S2"
    test "a landing check refused under the check host's idle-core floor is canary:landed" do
      refused = "refused: idle cores under the floor"

      events = [
        event("turn", 20),
        gate(40, "green", "remote"),
        gate(45, "red", "remote", refused)
      ]

      times = round_of([5], events)

      assert times[:gated] == at(40) and times[:landed] == nil
      assert alert(times, 45, 40 + 61) == "canary:landed"
    end

    @tag scenario: "coding-loop/FR-1913/S2"
    test "a check that fell back to this host is no gate on the check host" do
      times = round_of([5], [event("turn", 20), gate(30, "green", "local")])
      assert times[:gated] == nil
      assert alert(times, 30, 20 + 46) == "canary:gated"
    end

    @tag scenario: "coding-loop/FR-1913/S2"
    test "a shared build recompiled under the running loop VM is canary:picked" do
      times = round_of([], [])
      assert times[:started] == at(0) and times[:picked] == nil
      assert alert(times, 0, 16) == "canary:picked"
    end

    @tag scenario: "coding-loop/FR-1913/S2"
    test "a record before the stage it follows does not count" do
      times = round_of([-10, 5], [event("turn", 1), event("turn", 20)])
      assert times[:picked] == at(5) and times[:coded] == at(20)
    end
  end
end
