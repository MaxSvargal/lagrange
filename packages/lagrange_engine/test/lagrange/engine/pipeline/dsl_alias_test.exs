defmodule Lagrange.Engine.Pipeline.DslAliasTest.Hooks do
  @moduledoc false
  def plan(_run, _stage), do: {:ok, %{}}
end

defmodule Lagrange.Engine.Pipeline.DslAliasTest do
  @moduledoc "`engine/FR-399/S4`: the former entry point declares through `Lagrange.Engine.Flow`."
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Engine.Pipeline.Info

  @body """
  artifacts do
    artifact :plan do
      label "Plan"
      stored :inline
      extract {Lagrange.Engine.Pipeline.DslAliasTest.Hooks, :plan}
    end
  end

  pipeline do
    stage :solo do
      produces [:plan]
      next :complete
    end
  end
  """

  defp compile(entry) do
    name = "Lagrange.Engine.Pipeline.DslAliasTest.Probe#{System.unique_integer([:positive])}"

    stderr =
      capture_io(:stderr, fn ->
        [{module, _}] =
          Code.compile_string("""
          defmodule #{name} do
            use #{entry}

            #{@body}
          end
          """)

        send(self(), {:compiled, module})
      end)

    assert_received {:compiled, module}
    {module, stderr}
  end

  @tag subject: "engine/FR-399/S4"
  test "a declaration through the old name warns once naming Flow and reads the same" do
    {old, warning} = compile("Lagrange.Engine.Pipeline.Dsl")
    {new, silent} = compile("Lagrange.Engine.Flow")

    assert length(Regex.scan(~r/is deprecated; use Lagrange\.Engine\.Flow instead/, warning)) == 1
    refute silent =~ "deprecated"
    assert Info.artifacts(old) == Info.artifacts(new)
    assert [%{name: :plan, stored: :inline}] = Info.artifacts(old)
  end
end
