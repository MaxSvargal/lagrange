defmodule Gatehouse.OpenSpec.EffectTest do
  # protects: a change may name its expected effect and when to check it (coding-loop/FR-1625)
  use ExUnit.Case, async: false

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Effect

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    config(root, [])
    profile = Path.join(root, "loop_host.exs")
    File.write!(profile, inspect(effect_commands: [mem_pressure: ["vm_stat"]]))
    previous = System.get_env("LAGRANGE_LOOP_HOST")
    System.put_env("LAGRANGE_LOOP_HOST", profile)

    on_exit(fn ->
      if previous,
        do: System.put_env("LAGRANGE_LOOP_HOST", previous),
        else: System.delete_env("LAGRANGE_LOOP_HOST")
    end)

    :ok
  end

  defp effect_change(root, id, metric, effect) do
    change(root, id, %{
      ".openspec.yaml" => "status: draft\nmetric: #{metric} lower\neffect: #{effect}\n"
    })
  end

  defp messages(root, id) do
    for finding <- Effect.findings(root),
        String.starts_with?(finding.message, id <> ":"),
        do: finding.message
  end

  @tag scenario: "coding-loop/FR-1625/S1"
  test "a valid effect passes and parses", %{tmp_dir: root} do
    effect_change(
      root,
      "valid",
      "gate_minutes",
      ~s|{metric: gate_minutes, op: "<", value: 30, after: "2h", source: "land_log:train_minutes"}|
    )

    effect_change(
      root,
      "declared",
      "gate_minutes",
      ~s|{metric: gate_minutes, op: "<=", value: 2.5, after: "90m", source: "command:mem_pressure"}|
    )

    change(root, "none", %{".openspec.yaml" => "status: draft\nmetric: gate_minutes lower\n"})

    assert Effect.findings(root) == []

    assert {:ok, effect} =
             Effect.parse(%{
               "metric" => "gate_minutes lower",
               "effect" => %{
                 "metric" => "gate_minutes",
                 "op" => "<",
                 "value" => 30,
                 "after" => "2h",
                 "source" => "land_log:train_minutes"
               }
             })

    assert effect.after_seconds == 7200
    assert effect.source == {:land_log, "train_minutes"}
    assert Effect.met?(effect, 25)
    refute Effect.met?(effect, 41)
    assert Effect.parse(%{"metric" => "gate_minutes lower"}) == nil
  end

  @tag scenario: "coding-loop/FR-1625/S2"
  test "a mismatched metric, an undeclared command and an after over 48h are each reported",
       %{tmp_dir: root} do
    effect_change(
      root,
      "mismatched",
      "y",
      ~s|{metric: x, op: "<", value: 30, after: "2h", source: "land_log:train_minutes"}|
    )

    effect_change(
      root,
      "undeclared",
      "gate_minutes",
      ~s|{metric: gate_minutes, op: "<", value: 30, after: "2h", source: "command:free_mem"}|
    )

    effect_change(
      root,
      "late",
      "gate_minutes",
      ~s|{metric: gate_minutes, op: "<", value: 30, after: "72h", source: "vitals:gate_minutes"}|
    )

    effect_change(
      root,
      "cased",
      "Gate_Minutes",
      ~s|{metric: gate_minutes, op: "<", value: 30, after: "2h", source: "vitals:gate_minutes"}|
    )

    assert [mismatched] = messages(root, "mismatched")
    assert mismatched =~ "metric"
    assert mismatched =~ "x"
    assert mismatched =~ "y"

    assert [undeclared] = messages(root, "undeclared")
    assert undeclared =~ "source"
    assert undeclared =~ "command:free_mem"

    assert [late] = messages(root, "late")
    assert late =~ "after"
    assert late =~ "72h"

    assert [cased] = messages(root, "cased")
    assert cased =~ "metric"

    assert Enum.all?(Effect.findings(root), &(&1.file =~ ".openspec.yaml"))
  end

  test "an op, a value or a figure not of the forms is reported" do
    assert {:error, problems} =
             Effect.parse(
               %{
                 "metric" => "m lower",
                 "effect" => %{
                   "metric" => "m",
                   "op" => "=",
                   "value" => "thirty",
                   "after" => "soon",
                   "source" => "vitals:nothing"
                 }
               },
               []
             )

    assert Enum.any?(problems, &(&1 =~ "`op:"))
    assert Enum.any?(problems, &(&1 =~ "`value:"))
    assert Enum.any?(problems, &(&1 =~ "`after:"))
    assert Enum.any?(problems, &(&1 =~ "vitals:nothing"))
  end

  test "mix gatehouse.openspec.check runs the check" do
    assert Effect in Gatehouse.OpenSpec.checks()
  end
end
