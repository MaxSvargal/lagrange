defmodule Lagrange.ModelAccess.Cli.UsageLimitTest do
  # protects: model-access/FR-066 a spent subscription the harness hands back
  # as the answer of a `success` result is a refusal with its reset time, and
  # an answer that only talks about limits stays a success.
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Backend.Refusal
  alias Lagrange.ModelAccess.Cli.Events

  defp classify(text, error? \\ true) do
    {classification, _account} =
      Events.classify_result(%{
        "type" => "result",
        "subtype" => "success",
        "is_error" => error?,
        "result" => text
      })

    classification
  end

  # The time `minutes` from now as the CLI prints it. Moscow is UTC+3 all year.
  defp moscow(minutes) do
    DateTime.utc_now()
    |> DateTime.add(3 * 60 + minutes, :minute)
    |> Calendar.strftime("%-I:%M%P (Europe/Moscow)")
  end

  defp assert_minutes(ms, minutes), do: assert_in_delta(ms, minutes * 60_000, 61_000)

  @tag scenario: "model-access/FR-066/S1"
  test "a usage limit with a reset time is refused for quota until then" do
    for minutes <- [90, 23 * 60] do
      assert {:refused, %Refusal{reason: :quota, retriable?: true} = refusal} =
               classify("You've hit your 5-hour limit · resets #{moscow(minutes)}")

      assert_minutes(refusal.retry_after_ms, minutes)
      assert refusal.detail =~ "You've hit your 5-hour limit"
    end

    epoch = System.os_time(:second) + 7200

    assert {:refused, %Refusal{reason: :quota, retry_after_ms: ms}} =
             classify("Claude AI usage limit reached|#{epoch}")

    assert_minutes(ms, 120)

    at = DateTime.add(DateTime.utc_now(), 3, :day)

    assert {:refused, %Refusal{reason: :quota, retry_after_ms: ms}} =
             classify(
               "You've hit your weekly limit · resets #{Calendar.strftime(at, "%b %-d, %-I:%M%P")} (UTC)"
             )

    assert_minutes(ms, 3 * 24 * 60)
  end

  @tag scenario: "model-access/FR-066/S2"
  test "a usage limit with no reset time is refused for quota, not a success" do
    for text <- ["You've hit your limit", "You’ve hit your Opus limit", "5-hour limit reached"],
        error? <- [true, false] do
      assert {:refused, %Refusal{reason: :quota, retry_after_ms: nil}} = classify(text, error?)
    end
  end

  @tag subject: "model-access/FR-066/rate-limit-reported-as-a-result"
  test "a rate limit reported the same way is refused for rate_limit" do
    for text <- ["You've hit your rate limit", "API Error: Rate limit reached"] do
      assert {:refused, %Refusal{reason: :rate_limit}} = classify(text)
    end
  end

  @tag subject: "model-access/FR-066/answer-about-a-limit"
  test "an answer about a limit is a success" do
    for text <- [
          "The text now says \"You've hit your 5-hour limit\".",
          "Usage limit reached is now an error of the form."
        ] do
      assert classify(text, false) == {:ok, :success}
    end
  end
end
