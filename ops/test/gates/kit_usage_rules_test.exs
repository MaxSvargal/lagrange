defmodule Ops.Gates.KitUsageRulesTest do
  @moduledoc """
  `testing/FR-1567`: every public function of a kit is named in its own
  package's usage rules; a function of an internal module is not read.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1567

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp probe(dir, rules) do
    put(dir, "packages/probe_kit/test_kit.snapshot", """
    # The test kit of this package (testing/FR-928): `mix gatehouse.api --write` rewrites it.
    fun Kit.Probe.check/1
    module Kit.Probe
    """)

    put(dir, "packages/probe_kit/usage-rules.md", rules)
  end

  @tag scenario: "testing/FR-1567/S1"
  test "testing/FR-1567/S1 a new public function with no rule is named", %{tmp_dir: dir} do
    probe(dir, """
    # probe_kit usage rules

    - `Kit.Probe` builds one row per test.
    - Always check the rows by hand before a merge.
    """)

    assert [%{file: "packages/probe_kit/test_kit.snapshot", line: 2, message: message}] =
             SourceRules.findings(dir, "kit_usage_rules")

    assert message =~ "packages/probe_kit"
    assert message =~ "Kit.Probe.check/1"
    assert message =~ "packages/probe_kit/usage-rules.md"
  end

  @tag scenario: "testing/FR-1567/S2"
  test "testing/FR-1567/S2 a function named by its last segment passes", %{tmp_dir: dir} do
    probe(dir, "# probe_kit usage rules\n\n- `Probe.check/1` checks one row.\n")

    assert Enum.any?(Ops.Gates.SourceRules.UsageRules.rules(), &(&1.name == "kit_usage_rules"))
    assert SourceRules.findings(dir, "kit_usage_rules") == []
  end

  test "a function named beside its module in one rule line, or in usage-rules/, passes",
       %{tmp_dir: dir} do
    put(dir, "packages/probe_kit/test_kit.snapshot", """
    # The test kit of this package (testing/FR-928): `mix gatehouse.api --write` rewrites it.
    fun Kit.Probe.check/1
    fun Kit.Probe.reset!/0
    macro Kit.Probe.within/2
    """)

    put(dir, "packages/probe_kit/usage-rules.md", "- `Kit.Probe`: `check/1` and `reset!/0`.\n")
    put(dir, "packages/probe_kit/usage-rules/waits.md", "- `Kit.Probe.within/2` waits.\n")

    assert SourceRules.findings(dir, "kit_usage_rules") == []
  end

  @tag scenario: "testing/FR-1567/S3"
  test "testing/FR-1567/S3 an internal module is not read", %{tmp_dir: dir} do
    kit = "packages/lagrange_test_kit"

    put(dir, "#{kit}/lib/lagrange_test_kit.ex", """
    defmodule LagrangeTestKit do
      @moduledoc "The kit."
      @moduledoc tier: :public

      @surface [
        %{entry: {:use, LagrangeTestKit.Case}, practice: "p", replaces: [], example: "e"},
        %{entry: {:tag, :quarantine}, practice: "p", replaces: [], example: "e"}
      ]

      def surface, do: @surface
    end
    """)

    put(dir, "#{kit}/lib/case.ex", """
    defmodule LagrangeTestKit.Case do
      @moduledoc "A case."
      @moduledoc tier: :extension
      def prepare(context), do: context
    end
    """)

    put(dir, "#{kit}/lib/open.ex", """
    defmodule LagrangeTestKit.Open do
      @moduledoc "Waits."
      @moduledoc tier: :public
      def wait(fun), do: fun.()
    end
    """)

    put(dir, "#{kit}/lib/hidden.ex", """
    defmodule LagrangeTestKit.Hidden do
      @moduledoc "Bookkeeping of the kit."
      @moduledoc tier: :internal
      def go(x), do: x
    end
    """)

    put(dir, "#{kit}/lib/plain.ex", """
    defmodule LagrangeTestKit.Plain do
      @moduledoc "Plumbing."
      @moduledoc tier: :extension
      def pipe(x), do: x
    end
    """)

    put(dir, "#{kit}/api.snapshot", """
    # The API of this package (platform/FR-061): `mix gatehouse.api --write` rewrites it.
    fun LagrangeTestKit.Case.prepare/1
    fun LagrangeTestKit.Hidden.go/1
    fun LagrangeTestKit.Open.wait/1
    fun LagrangeTestKit.Plain.pipe/1
    """)

    put(dir, "#{kit}/usage-rules.md", "# lagrange_test_kit usage rules\n")

    findings = SourceRules.findings(dir, "kit_usage_rules")

    assert Enum.map(findings, &{&1.file, &1.line}) == [
             {"#{kit}/api.snapshot", 2},
             {"#{kit}/api.snapshot", 4}
           ]

    assert Enum.map(findings, & &1.message) |> Enum.join("\n") =~ "LagrangeTestKit.Open.wait/1"
    refute Enum.any?(findings, &(&1.message =~ "Hidden"))
  end
end
