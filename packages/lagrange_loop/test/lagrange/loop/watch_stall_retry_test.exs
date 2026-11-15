defmodule Lagrange.Loop.WatchStallRetryTest do
  # protects: coding-loop/FR-476 a stalled change starts again once its base
  # moved, after a cool-down, a bounded number of times; coding-loop/FR-478
  # the same stall after its retries asks a person once; coding-loop/FR-479
  # the wait line names what the stalled change waits for.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Config
  alias Lagrange.Loop.Git

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "2.1 Second"])})}

  defp move_main!(root, file \\ "lib/fix.ex") do
    write!(root, file, "fix #{System.unique_integer([:positive])}")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move main"])
    git!(root, ["rev-parse", "HEAD"])
  end

  @tag scenario: "coding-loop/FR-476/S1"
  test "a stall records the base its branch held and the change's tree there", %{dir: dir} do
    root = repo!(dir, @one)
    test = self()

    # The first turn's branch takes in main that moved after the loop
    # started, so the base it held at the stall is not the loop's commit.
    take_in = fn request ->
      moved = move_main!(root)
      git!(request.cwd, ["merge", "-q", "--no-edit", "main"])
      send(test, {:moved, moved})
    end

    {{:ok, :stalled, loop}, _} =
      run_loop(root, ["c"], [%{run: take_in, write: %{"lib/a.ex" => "RED"}}, %{}])

    assert_received {:moved, moved}
    refute loop.commit == moved
    assert [verdict] = Enum.filter(events(loop, "verdict"), &(&1.data["verdict"] == "stalled"))
    assert verdict.data["task"] == "1.1"
    assert verdict.data["base"] == moved
    assert verdict.data["tree"] == Git.tree(root, moved, "c")
    assert is_binary(verdict.data["tree"])
  end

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
