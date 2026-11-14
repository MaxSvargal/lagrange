defmodule Gatehouse.Planner.DiffTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Planner.Diff

  @read &__MODULE__.read/1
  def read("gone.sh"), do: {:error, :enoent}
  def read("bin/tool"), do: {:ok, "#!/usr/bin/env bash\nset -e\n"}
  def read("bin/probe"), do: {:ok, "#!/bin/sh -eu\n"}
  def read("bin/script"), do: {:ok, "#!/usr/bin/env python3\n"}
  def read(_path), do: {:ok, ""}

  @tag scenario: "testing/FR-1134/S1"
  test "a change to one source file skips shellcheck and formats only that file" do
    changed = ["lib/my_app/notes.ex"]

    assert Diff.plan("shellcheck", changed, @read) == :skip
    assert Diff.plan("format", changed, @read) == {:run, ["lib/my_app/notes.ex"]}
    assert Diff.plan("test_put_env", changed, @read) == :skip

    assert Gatehouse.Planner.Whole.plan("shellcheck", changed) == {:run, []}
    assert Gatehouse.Planner.function(gates: [preset: :product]) |> is_function(2)
  end

  @tag scenario: "testing/FR-1259/S1"
  test "shellcheck takes an extension-less file with a shell shebang and no other" do
    assert Diff.plan("shellcheck", ["bin/tool", "bin/probe", "bin/script", "bin/none.py"], @read) ==
             {:run, ["bin/tool", "bin/probe"]}
  end

  test "each row narrows to its files and runs whole on its trigger" do
    assert Diff.plan("shellcheck", ["a.sh", "gone.sh", "b.ex"], @read) == {:run, ["a.sh"]}
    assert Diff.plan("shellcheck", [".shellcheckrc"], @read) == {:run, []}
    assert Diff.plan("format", [".formatter.exs"], @read) == {:run, []}

    assert Diff.plan(
             "format",
             ["deps/x/lib/a.ex", "priv/static/a.ex", "priv/repo/seeds.exs"],
             @read
           ) ==
             {:run, ["priv/repo/seeds.exs"]}

    assert Diff.plan(
             "test_put_env",
             ["test/a_test.exs", "test/support/case.ex", "lib/a.ex"],
             @read
           ) ==
             {:run, ["test/a_test.exs", "test/support/case.ex"]}

    assert Diff.plan("test_put_env", [".gatehouse.exs"], @read) == {:run, []}
    assert Diff.plan("sobelow", ["README.md"], @read) == {:run, []}
  end

  test "a preset without a planner plans with Diff; without a preset the whole runs" do
    assert Gatehouse.Planner.function(gates: [preset: :product]).("shellcheck", ["lib/a.ex"]) ==
             :skip

    assert Gatehouse.Planner.function(gates: [precommit: [:format]]).("shellcheck", ["lib/a.ex"]) ==
             {:run, []}
  end
end
