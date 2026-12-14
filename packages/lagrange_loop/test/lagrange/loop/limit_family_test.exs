defmodule Lagrange.Loop.LimitFamilyTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Agent.Stream

  defp rejected(type) do
    [
      %{
        "type" => "rate_limit_event",
        "rate_limit_info" => %{
          "status" => "rejected",
          "rateLimitType" => type,
          "resetsAt" => 1_700_000_000
        }
      }
    ]
  end

  # coding-loop/FR-2184/S3
  @tag subject: "coding-loop/FR-2184/S3"
  test "a family's weekly refusal names its family" do
    assert %{kind: :quota, family: "sonnet"} = Stream.limit(rejected("seven_day_sonnet"))
    assert %{kind: :quota, family: nil} = Stream.limit(rejected("seven_day"))
  end

  @tag subject:
         "Lagrange.Loop.Agent.Stream/a-type-the-table-does-not-know-is-classified-as-before"
  test "a type the table does not know is classified as before" do
    assert %{kind: :quota, family: nil} = Stream.limit(rejected("seven_day_mythic"))
    assert %{kind: :rate_limit, family: nil} = Stream.limit(rejected("five_hour"))
  end

  @tag subject: "Lagrange.Loop.Agent.Stream/a-refusal-read-from-text-alone-names-no-family"
  test "a refusal read from text alone names no family" do
    events = [
      %{
        "type" => "result",
        "is_error" => true,
        "result" => "weekly limit reached",
        "session_id" => "s"
      }
    ]

    assert %{kind: :quota, family: nil, source: :text} = Stream.limit(events)
  end
end
