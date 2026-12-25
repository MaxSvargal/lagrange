defmodule Gatehouse.TableOpenspecPathsTest do
  @moduledoc "A step of the openspec_check list declares `paths:` or `whole:` (`gates/FR-085`)."
  use ExUnit.Case, async: true

  alias Gatehouse.{Step, Table}

  defp step(name, opts \\ []),
    do: struct!(Step, [name: name, fix: {:edit, "x"}, run: fn _ -> :ok end] ++ opts)

  @tag scenario: "gates/FR-085/S3"
  test "gates/FR-085/S3 a step with neither paths: nor whole: fails the table, naming it" do
    lists = %{
      openspec_check: [
        step("bounded", paths: ["openspec/**"]),
        step("everything", paths: ["**"], whole: "reads every file"),
        step("undeclared")
      ]
    }

    assert {:error, [problem]} = Table.check(lists)
    assert problem =~ "`undeclared`"
    assert problem =~ "paths:"
    assert problem =~ "whole:"
  end

  test "a blank whole: reason, and an empty paths: list, declare nothing" do
    lists = %{openspec_check: [step("blank", whole: "  "), step("empty", paths: [])]}

    assert {:error, problems} = Table.check(lists)
    assert Enum.any?(problems, &(&1 =~ "`blank`"))
    assert Enum.any?(problems, &(&1 =~ "`empty`"))
  end

  test "the commit and push gates are not asked" do
    assert :ok = Table.check(%{precommit: [step("fresh")], prepush: [step("fresh")]})
  end
end
