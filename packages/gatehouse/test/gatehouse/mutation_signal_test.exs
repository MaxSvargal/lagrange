defmodule Gatehouse.Mutation.SignalTest do
  @moduledoc """
  A mutant that outlives its time budget is ended by signalling the process
  group its wrapper wrote to a pid file. `kill -1` reaches every process the
  user owns, so a file that names group 0 or 1 ends nothing.
  """
  # protects: the runner never signals pid 1, 0 or a negative one, which is the whole user session
  use ExUnit.Case, async: true

  alias Gatehouse.Mutation.Runner

  test "a pid file naming a real group yields its negative" do
    assert Runner.group_target("4242\n") == {:ok, "-4242"}
    assert Runner.group_target("2") == {:ok, "-2"}
  end

  test "a pid file naming no group, or one that reaches every process, ends nothing" do
    for body <- ["", "\n", "0", "1", "-1", "-5", "12x", "abc", "1 2"] do
      assert Runner.group_target(body) == :refuse, inspect(body)
    end
  end
end
