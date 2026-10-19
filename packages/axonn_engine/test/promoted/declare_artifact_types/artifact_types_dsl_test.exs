defmodule Axonn.Promoted.DeclareArtifactTypes.Hooks do
  @moduledoc false
  def plan(_run, _stage), do: {:ok, %{}}
  def arity_one(_run), do: {:ok, %{}}
end

defmodule Axonn.Promoted.DeclareArtifactTypes.ArtifactTypesDslTest do
  @moduledoc """
  `agents/FR-399/S1` -- a well-formed artifact declaration compiles and is readable.
  `agents/FR-399/S2` -- an unrecorded type without a reason is refused.
  `agents/FR-399/S3` -- a hook missing at its arity is refused.
  `agents/FR-400/S1` -- consuming a type no earlier stage produces fails compile.
  `agents/FR-400/S2` -- a type with two producing roles fails compile.
  `agents/FR-400/S3` -- an undeclared type fails compile.
  `agents/FR-400/S4` -- a gate's produced type satisfies a later consumer.

  Promoted out of the archived change declare-artifact-types.
  """
  use ExUnit.Case, async: true

  @hooks "Axonn.Promoted.DeclareArtifactTypes.Hooks"

  defp compile(body) do
    name = "Axonn.Promoted.DeclareArtifactTypes.Probe#{System.unique_integer([:positive])}"

    [{module, _}] =
      Code.compile_string("""
      defmodule #{name} do
        use Axonn.Engine.Pipeline.Dsl

        #{body}
      end
      """)

    module
  end

  @tag subject: "Axonn.Engine.Pipeline.Info/type-gate-produces-satisfies-later"
  test "agents/FR-400/S4 -- a type a gate produces satisfies a later consumer" do
    module =
      compile("""
      artifacts do
        artifact :choice do
          stored :inline
          extract {#{@hooks}, :plan}
        end
      end

      gates do
        gate :pick do
          label "Pick one"
          produces [:choice]
          action :approve, label: "Approve", style: :primary
        end
      end

      pipeline do
        stage :chooser do
          gate :pick
          next {:role, :user}
        end

        stage :user do
          consumes [:choice]
          next :complete
        end
      end
      """)

    assert Enum.map(Axonn.Engine.Pipeline.Info.artifacts(module), & &1.name) == [:choice]
  end
end
