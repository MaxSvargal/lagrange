defmodule Ops.Gates.SourceRulesBriefTest do
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @system Path.join(
            Ops.Gates.root(),
            "packages/lagrange_loop/test/fixtures/loop/prompts/coder_system.txt"
          )

  defp brief do
    for [names, fix] <-
          Regex.scan(~r/^- ((?:`\w+`(?:, )?)+): (\S.*)$/m, File.read!(@system),
            capture: :all_but_first
          ),
        [name] <- Regex.scan(~r/`(\w+)`/, names, capture: :all_but_first),
        into: %{},
        do: {name, fix}
  end

  test "every rule the coder's brief names is a rule of the source_rules step" do
    SourceRules.load()

    rules =
      for module <- SourceRules.modules(), %{name: name} <- module.rules(), do: to_string(name)

    assert map_size(brief()) > 0
    assert Map.keys(brief()) -- rules == []
  end

  test "a test-hygiene rule's brief line names the fix its row names" do
    brief = brief()

    for %{name: name, instead: instead} <- LagrangeGen.TestHygiene.rules(),
        fix = brief[to_string(name)],
        fix != nil,
        do: assert(fix =~ instead, "#{name}: #{fix}")
  end
end
