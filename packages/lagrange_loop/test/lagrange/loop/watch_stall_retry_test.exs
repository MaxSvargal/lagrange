defmodule Lagrange.Loop.WatchStallRetryTest do
  # protects: coding-loop/FR-476 a stalled change starts again once its base
  # moved, after a cool-down, a bounded number of times; coding-loop/FR-478
  # the same stall after its retries asks a person once; coding-loop/FR-479
  # the wait line names what the stalled change waits for.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Config

  @tag scenario: "coding-loop/FR-476/S5"
  test "the retry settings are whole numbers of 0 or more" do
    health = Config.validate([])[:health]
    assert health[:stall_retries] == 2
    assert health[:stall_cooldown_minutes] == 30
    assert Config.validate(health: [stall_retries: 0])[:health][:stall_retries] == 0

    for key <- [:stall_retries, :stall_cooldown_minutes], value <- [-1, nil, 1.5, "2"] do
      assert_raise ArgumentError, ~r/#{key}/, fn -> Config.validate(health: [{key, value}]) end
    end
  end
end
