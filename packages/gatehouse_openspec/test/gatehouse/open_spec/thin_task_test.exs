defmodule Gatehouse.OpenSpec.ThinTaskTest do
  # protects: verification/FR-9146 a task naming no file or no scenario id is a readiness warning, never a refusal
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Ready, Tasks}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp thin(root, text) do
    config(root, [])
    change(root, "c", %{"tasks.md" => text})

    root
    |> Ready.tasks("c", Tasks.parse(text), defined: MapSet.new())
    |> Enum.filter(&(&1.kind == :thin))
  end

  @tag scenario: "verification/FR-9146/S1"
  test "a task without a scenario id is warned", %{tmp_dir: root} do
    text = """
    - [ ] 1.1 {tier: standard} {tokens: 10} Edit `packages/lagrange_loop/lib/lagrange/loop/runner.ex`.
    - [ ] 1.2 {tier: standard} {tokens: 10} Edit `packages/a/lib/a.ex`.
      Write `coding-loop/FR-2157/S1` first.
    - [ ] 1.3 {tier: mechanical} {tokens: 10} Reword the thing.
    - [ ] 1.4 {tier: standard} {tokens: 10} Prove `coding-loop/FR-2157/S2` somewhere.
    """

    assert [%{task: "1.1", level: :warning} = one, %{task: "1.4"} = four] = thin(root, text)
    assert one.change == "c"
    assert one.message =~ "scenario id"
    refute one.message =~ "file path"
    assert four.message =~ "file path"
  end

  @tag scenario: "verification/FR-9146/S2"
  test "a no-behaviour task is not warned", %{tmp_dir: root} do
    text = "- [ ] 1.1 {no-behavior: docs only} {tier: standard} {tokens: 10} Reword the doc.\n"

    assert thin(root, text) == []
  end
end
