defmodule Lagrange.Loop.HealthPass.SloTest do
  # protects: coding-loop/FR-1914 each host SLO is one number read from an
  # existing record with one bound, and a number over its bound is the one
  # finding slo:NAME: green to landed, the oldest train entry, the check host
  # idle while this host's start floor holds turns, each repository's steward
  # answers in 24 h and the sessions with no record for an hour.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.HealthPass.Slo

  @now ~U[2026-11-29 12:00:00Z]

  defp ago(s), do: DateTime.add(@now, -s)
  defp iso(s), do: DateTime.to_iso8601(ago(s))
  defp keys(values), do: values |> Slo.breaches() |> Enum.map(& &1.key)

  describe "coding-loop/FR-1914 the host SLOs" do
    @tag scenario: "coding-loop/FR-1914/S1"
    test "green to landed is the longest lead of the last 24 h" do
      outcomes = [
        %{"outcome" => "landed", "lead_s" => 600, "time" => iso(3600)},
        %{"outcome" => "landed", "lead_s" => 9000, "time" => iso(7200)},
        %{"outcome" => "landed", "lead_s" => 99_999, "time" => iso(90_000)},
        %{"outcome" => "failed", "lead_s" => 50_000, "time" => iso(60)}
      ]

      assert Slo.green_to_landed(outcomes, @now) == 9000
      assert Slo.green_to_landed([], @now) == nil
      assert keys(green_to_landed_s: 9000) == ["slo:green_to_landed"]
      assert keys(green_to_landed_s: 7200) == []
    end

    @tag scenario: "coding-loop/FR-1914/S2"
    test "the queue age is the oldest entry's" do
      entries = [%{"queued" => iso(100)}, %{"queued" => iso(8000)}, %{"queued" => nil}]
      assert Slo.oldest_queued(entries, @now) == 8000
      assert Slo.oldest_queued([], @now) == nil
      assert keys(oldest_queued_s: 8000) == ["slo:oldest_queued"]
      assert keys(oldest_queued_s: nil) == []
    end

    @tag scenario: "coding-loop/FR-1914/S3"
    test "the check host counts idle from the later of the load hold and its newest gate" do
      assert Slo.check_host_idle([], [ago(9000)], @now) == nil
      assert Slo.check_host_idle([ago(3600)], [], @now) == 3600
      assert Slo.check_host_idle([ago(3600)], [ago(600), ago(5000)], @now) == 600
      assert keys(check_host_idle_s: 1801) == ["slo:check_host_idle"]
      assert keys(check_host_idle_s: 1800) == []
    end

    @tag scenario: "coding-loop/FR-1914/S4"
    test "a repository the steward log names with no ok answer in 24 h is one finding" do
      row = fn s, repo, what -> Enum.join([iso(s), "steward", repo, what], "\t") end

      text =
        Enum.join(
          [
            "date\tsession\trepo\twhat",
            row.(600, "lagrange", "result answer: ok: answered"),
            row.(600, "resher", "result checkout: ok: moved"),
            row.(700, "resher", "result answer: failed: no runner"),
            row.(90_000, "resher", "result answer: ok: answered")
          ],
          "\n"
        )

      answers = Slo.steward_answers(text, @now)
      assert answers == %{"lagrange" => 1, "resher" => 0}
      assert keys(steward_answers: answers) == ["slo:steward_answers:resher"]
    end

    @tag scenario: "coding-loop/FR-1914/S5"
    test "a running session with no record for over an hour is stuck" do
      runs = [{"a", ago(3601)}, {"b", ago(60)}, {"c", ago(7200)}]
      assert Slo.stuck(runs, @now) == 2
      assert keys(stuck_sessions: 2) == ["slo:stuck_sessions"]
      assert keys(stuck_sessions: 0) == []
    end

    @tag scenario: "coding-loop/FR-1914/S5"
    test "every breach carries a cause, its evidence and an act" do
      values = [
        green_to_landed_s: 9000,
        oldest_queued_s: 9000,
        check_host_idle_s: 9000,
        steward_answers: %{"canary" => 0},
        stuck_sessions: 1
      ]

      findings = Slo.breaches(values)
      assert length(findings) == 5

      for f <- findings do
        assert f.cause =~ "bound"
        assert is_binary(f.evidence) and is_binary(f.act)
      end
    end
  end
end
