defmodule Lagrange.Loop.StandingConfigTest do
  # guards: `loop: [standing:]` reads as `:ask` unset, fills its defaults,
  # refuses what it does not know by name, and shows in status.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, Status}

  test "unset, every decision is :ask with the default reserve and depth" do
    assert Config.validate([])[:standing] ==
             [overflow: :ask, base_moved: :ask, reserve: [:critical], split_depth: 2]
  end

  test "a partial setting keeps the defaults it does not name" do
    standing = Config.validate(standing: [overflow: :split])[:standing]

    assert standing[:overflow] == :split
    assert standing[:base_moved] == :ask
    assert standing[:reserve] == [:critical]
    assert standing[:split_depth] == 2

    assert Config.validate(standing: [base_moved: :merge, reserve: [], split_depth: 1])[:standing] ==
             [overflow: :ask, base_moved: :merge, reserve: [], split_depth: 1]
  end

  test "an unknown key or value is refused naming it" do
    for {standing, named} <- [
          {[sometimes: :split], "sometimes"},
          {[overflow: :rewrite], ":rewrite"},
          {[base_moved: :split], ":split"},
          {[reserve: [:huge]], ":huge"},
          {[reserve: :critical], ":critical"},
          {[split_depth: 0], "0"},
          {[split_depth: "2"], ~s("2")}
        ] do
      error = assert_raise ArgumentError, fn -> Config.validate(standing: standing) end
      assert Exception.message(error) =~ named
    end
  end

  test "status prints the setting", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[standing: [overflow: :split, base_moved: :merge]]"
      )

    assert Status.report(root) =~
             "Standing: overflow: :split, base_moved: :merge, reserve: [:critical], split_depth: 2"

    assert Status.report(repo!(Path.join(dir, "two"), %{"c" => %{tasks: tasks(["1.1 One"])}})) =~
             "Standing: overflow: :ask, base_moved: :ask"
  end
end
