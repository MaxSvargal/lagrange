defmodule Ops.Gates.IdentityOptionsTest do
  @moduledoc "`engine/FR-573/S2`: only `Lagrange.Engine.Pipeline.Info` reads the identity options."
  # guards: a read of conversation or capacity that bypasses Pipeline.Info fails the gate
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @rule "identity_options_read_through_info"

  defp findings(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    SourceRules.load()
    SourceRules.findings(dir, @rule)
  end

  @tag subject: "engine/FR-573/S2"
  test "engine/FR-573/S2 a read of holds_tenant_slot? with get_opt/4 fails naming file and line",
       %{tmp_dir: dir} do
    rel = "packages/lagrange_engine/lib/lagrange/engine/slots.ex"

    body = """
    defmodule Lagrange.Engine.Slots do
      @moduledoc "Counts a run's slot."

      def holds?(flow),
        do: Spark.Dsl.Extension.get_opt(flow, [:identity], :holds_tenant_slot?, true)
    end
    """

    assert [%{file: ^rel, line: 5}] = findings(dir, rel, body)
  end

  test "every bypassing call form is reported, in any package", %{tmp_dir: dir} do
    for {rel, body} <- [
          {"packages/lagrange_engine/lib/a.ex",
           "defmodule A do\n  def c(d), do: Extension.get_opt(d, [:identity], :conversation, true)\nend\n"},
          {"packages/lagrange_engine/lib/b.ex",
           "defmodule B do\n  import Spark.Dsl.Extension\n  def c(d), do: get_opt(d, [:identity], :capacity)\nend\n"},
          {"packages/lagrange_admin_kit/lib/c.ex",
           "defmodule C do\n  def c(d), do: Spark.Dsl.Extension.get_entities(d, [:identity, :capacity])\nend\n"}
        ] do
      assert Enum.any?(findings(dir, rel, body), &(&1.file == rel)), rel
      File.rm!(Path.join(dir, rel))
    end
  end

  test "Info itself, other options and prose naming the options pass", %{tmp_dir: dir} do
    for {rel, body} <- [
          {"packages/lagrange_engine/lib/lagrange/engine/pipeline/info.ex",
           """
           defmodule Lagrange.Engine.Pipeline.Info do
             def conversation?(dsl),
               do: Spark.Dsl.Extension.get_opt(dsl, [:identity], :conversation, true) != false
           end
           """},
          {"packages/lagrange_engine/lib/d.ex",
           "defmodule D do\n  def n(d), do: Spark.Dsl.Extension.get_opt(d, [:identity], :pipeline_name)\nend\n"},
          {"packages/lagrange_engine/lib/e.ex",
           """
           defmodule E do
             @moduledoc "Never call `get_opt(dsl, [:identity], :conversation)`; use Info."
             # get_opt(dsl, [:identity], :capacity) is Info's job.
             def c(dsl), do: Lagrange.Engine.Pipeline.Info.conversation?(dsl)
           end
           """}
        ] do
      assert findings(dir, rel, body) == [], rel
      File.rm!(Path.join(dir, rel))
    end
  end
end
