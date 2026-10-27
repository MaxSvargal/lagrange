defmodule Lagrange.Promoted.DeclareArtifactTypes.Hooks do
  @moduledoc false
  def plan(_run, _stage), do: {:ok, %{}}
  def arity_one(_run), do: {:ok, %{}}
end

defmodule Lagrange.Promoted.DeclareArtifactTypes.ArtifactTypesDslTest do
  @moduledoc """
  `engine/FR-399/S1` -- a well-formed artifact declaration compiles and is readable.
  `engine/FR-399/S2` -- an unrecorded type without a reason is refused.
  `engine/FR-399/S3` -- a hook missing at its arity is refused.
  `agents/FR-400/S1` -- consuming a type no earlier stage produces fails compile.
  `agents/FR-400/S2` -- a type with two producing roles fails compile.
  `agents/FR-400/S3` -- an undeclared type fails compile.
  `agents/FR-400/S4` -- a gate's produced type satisfies a later consumer.

  Promoted out of the archived change declare-artifact-types.
  """
  use ExUnit.Case, async: true

  @hooks "Lagrange.Promoted.DeclareArtifactTypes.Hooks"

  defp compile(body) do
    name = "Axonn.Promoted.DeclareArtifactTypes.Probe#{System.unique_integer([:positive])}"

    [{module, _}] =
      Code.compile_string("""
      defmodule #{name} do
        use Lagrange.Engine.Pipeline.Dsl

        #{body}
      end
      """)

    module
  end

  @tag subject: "Lagrange.Engine.Pipeline.Info/well-formed-declaration-compiles-and"
  test "engine/FR-399/S1 -- a well-formed declaration compiles and is readable" do
    module =
      compile("""
      artifacts do
        artifact :plan do
          label "Plan"
          stored :inline
          extract {#{@hooks}, :plan}
        end
      end

      pipeline do
        stage :solo do
          produces [:plan]
          next :complete
        end
      end
      """)

    assert [artifact] = Lagrange.Engine.Pipeline.Info.artifacts(module)
    assert artifact.name == :plan
    assert artifact.stored == :inline
    assert artifact.extract == {Lagrange.Promoted.DeclareArtifactTypes.Hooks, :plan}
  end

  @tag subject: "Lagrange.Engine.Pipeline.Info/unrecorded-type-without-reason-is"
  test "engine/FR-399/S2 -- an unrecorded type without a reason is refused" do
    for reason <- ["", nil] do
      reason_line = if reason, do: ~s(reason "#{reason}"), else: ""

      assert_raise Spark.Error.DslError, ~r/code/, fn ->
        compile("""
        artifacts do
          artifact :code do
            stored :unrecorded
            #{reason_line}
          end
        end

        pipeline do
          stage :solo do
            produces [:code]
            next :complete
          end
        end
        """)
      end
    end
  end

  @tag subject: "Lagrange.Engine.Pipeline.Info/extract-hook-missing-at-arity"
  test "engine/FR-399/S3 -- an extract hook missing at arity 2 is refused" do
    assert_raise Spark.Error.DslError, ~r/arity_one\/2/, fn ->
      compile("""
      artifacts do
        artifact :plan do
          stored :inline
          extract {#{@hooks}, :arity_one}
        end
      end

      pipeline do
        stage :solo do
          produces [:plan]
          next :complete
        end
      end
      """)
    end
  end

  @tag subject: "Lagrange.Engine.Pipeline.Info/stage-consuming-type-only-later"
  test "agents/FR-400/S1 -- a stage consuming a type only a later stage produces fails compile" do
    error =
      assert_raise Spark.Error.DslError, fn ->
        compile("""
        artifacts do
          artifact :plan do
            stored :inline
            extract {#{@hooks}, :plan}
          end
        end

        pipeline do
          stage :first do
            consumes [:plan]
            next {:role, :second}
          end

          stage :second do
            produces [:plan]
            next :complete
          end
        end
        """)
      end

    assert Exception.message(error) =~ "first"
    assert Exception.message(error) =~ "plan"
  end

  @tag subject: "Lagrange.Engine.Pipeline.Info/type-produced-by-two-roles"
  test "agents/FR-400/S2 -- a type produced by two roles fails compile" do
    error =
      assert_raise Spark.Error.DslError, fn ->
        compile("""
        artifacts do
          artifact :plan do
            stored :inline
            extract {#{@hooks}, :plan}
          end
        end

        pipeline do
          stage :a do
            produces [:plan]
            next {:role, :b}
          end

          stage :b do
            produces [:plan]
            next :complete
          end
        end
        """)
      end

    message = Exception.message(error)
    assert message =~ "plan"
    assert message =~ ":a"
    assert message =~ ":b"
  end

  @tag subject: "Lagrange.Engine.Pipeline.Info/stage-naming-undeclared-type-fails"
  test "agents/FR-400/S3 -- a stage naming an undeclared type fails compile" do
    assert_raise Spark.Error.DslError, ~r/ghost/, fn ->
      compile("""
      pipeline do
        stage :solo do
          consumes [:ghost]
          next :complete
        end
      end
      """)
    end
  end

  @tag subject: "Lagrange.Engine.Pipeline.Info/type-gate-produces-satisfies-later"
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

    assert Enum.map(Lagrange.Engine.Pipeline.Info.artifacts(module), & &1.name) == [:choice]
  end
end
