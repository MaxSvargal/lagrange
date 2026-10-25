defmodule Axonn.Engine.Pipeline.DslTest.Hooks do
  @moduledoc false
  def preflight(_run, _role, _scope), do: :ok
  def own(_run, _role, _scope), do: :ok
  def effect(_run, _stage), do: :ok
end

defmodule Axonn.Engine.Pipeline.DslTest do
  @moduledoc "`agents/FR-392`: what a pipeline declaration builds, and what refuses the build."
  use ExUnit.Case, async: true

  alias Axonn.Engine.Pipeline.DslTest.Hooks
  alias Axonn.Engine.Pipeline.Info
  alias Axonn.Engine.Pipeline.Stage

  defp compile(body) do
    name = "Axonn.Engine.Pipeline.DslTest.Probe#{System.unique_integer([:positive])}"

    [{module, _binary}] =
      Code.compile_string("""
      defmodule #{name} do
        use Axonn.Engine.Pipeline.Dsl

        #{body}
      end
      """)

    module
  end

  @tag subject: "Axonn.Engine.Pipeline.Info.stages/1"
  test "a two-stage declaration builds the rows it would have written, the shared preflight first" do
    module =
      compile("""
      roles do
        role :writer, label: "Writing", not_implemented: "a probe"
        role :reader, label: "Reading", not_implemented: "a probe"
      end

      pipeline do
        preflight [{Axonn.Engine.Pipeline.DslTest.Hooks, :preflight}]

        stage :writer,
          next: {:role, :reader},
          preflight: [{Axonn.Engine.Pipeline.DslTest.Hooks, :own}],
          effects: [{Axonn.Engine.Pipeline.DslTest.Hooks, :effect}],
          reply: :schema

        stage :reader, next: :complete
      end
      """)

    assert Info.stages(module) == [
             %Stage{
               role: :writer,
               next: {:role, :reader},
               preflight: [{Hooks, :preflight}, {Hooks, :own}],
               effects: [{Hooks, :effect}],
               reply: :schema
             },
             %Stage{role: :reader, next: :complete, preflight: [{Hooks, :preflight}]}
           ]
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#role_module"
  test "a role with neither a module nor a reason refuses the build" do
    assert_raise Spark.Error.DslError, ~r/not_implemented/, fn ->
      compile("""
      roles do
        role :solo, label: "Solo", not_implemented: " "
      end

      pipeline do
        stage :solo, next: :complete
      end
      """)
    end
  end

  @tag scenario: "platform/FR-063/S2"
  test "a stage of an undeclared role names the stage path, the role and the declaration to add" do
    error =
      assert_raise Spark.Error.DslError, fn ->
        compile("""
        roles do
          role :writer, label: "Writing", not_implemented: "a probe"
        end

        pipeline do
          stage :writer, next: {:role, :ghost}
          stage :ghost, next: :complete
        end
        """)
      end

    message = Exception.message(error)
    assert message =~ "pipeline -> stage -> ghost"
    assert message =~ "role :ghost, which is not declared"
    assert message =~ "add `role :ghost, label:"
    assert message =~ "under `roles`"
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#successor"
  test "a successor naming a pass no stage declares refuses the build" do
    assert_raise Spark.Error.DslError, ~r/ghost_pass/, fn ->
      compile("""
      pipeline do
        stage :solo, next: {:role, :solo, :ghost_pass}
      end
      """)
    end
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#precondition_declared"
  test "a stage naming an undeclared precondition refuses the build" do
    assert_raise Spark.Error.DslError, ~r/unheard_of/, fn ->
      compile("""
      pipeline do
        stage :solo, next: :complete, preconditions: [:unheard_of]
      end
      """)
    end
  end

  defmodule JudgeWithoutBehaviour do
    @moduledoc false
    def judge(_artifact, _context), do: {:passed, %{}}
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#check_behaviour"
  test "a check exporting judge/2 without the behaviour refuses the build" do
    assert_raise Spark.Error.DslError, ~r/JudgeWithoutBehaviour/, fn ->
      compile("""
      pipeline do
        stage :solo, next: :complete, after: [:looks]
      end

      checks do
        check :looks,
          judges: :run,
          implementation: Axonn.Engine.Pipeline.DslTest.JudgeWithoutBehaviour
      end
      """)
    end
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#restorable"
  test "a restore module that is not `Axonn.Engine.Restorable` refuses the build" do
    assert_raise Spark.Error.DslError, ~r/Restorable/, fn ->
      compile("""
      lifecycle do
        restore Enum
      end
      """)
    end
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#invariant"
  test "an invariant that is not `Axonn.Engine.Invariant` refuses the build" do
    assert_raise Spark.Error.DslError, ~r/does not implement Axonn.Engine.Invariant/, fn ->
      compile("""
      lifecycle do
        invariants [Enum]
      end
      """)
    end
  end

  defp stored_record(resource) do
    compile("""
    pipeline do
      stage :solo, next: :complete, produces: [:plan]
    end

    artifacts do
      artifact :plan do
        label("Plan")
        stored({:record, #{inspect(resource)}})
        extract({Axonn.Engine.Pipeline.DslTest.Hooks, :effect})
      end
    end
    """)
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#artifact_not_resource"
  test "an artifact recorded in a module that is not an Ash resource refuses the build" do
    assert_raise Spark.Error.DslError, ~r/is not an Ash resource/, fn -> stored_record(Enum) end
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#artifact_resource"
  test "an artifact recorded in an Ash resource builds" do
    assert is_atom(stored_record(Axonn.Engine.Run))
  end

  defmodule Refuses do
    @moduledoc false
    @behaviour Axonn.Engine.Check
    @impl true
    def judge(_artifact, _context), do: {:passed, %{}}
  end

  defp refusing(cause, extra \\ "") do
    compile("""
    pipeline do
      stage :solo, next: :complete, after: [:looks]
    end

    checks do
      check :looks,
        judges: :run,
        implementation: Axonn.Engine.Pipeline.DslTest.Refuses,
        refuses_on: {:security, #{inspect(cause)}}
    end

    #{extra}
    """)
  end

  defp judging(type, placement) do
    compile("""
    artifacts do
      artifact :plan do
        label("Plan")
        stored(:inline)
        extract({Axonn.Engine.Pipeline.DslTest.Hooks, :effect})
      end
    end

    pipeline do
      stage :first, next: {:role, :second}, produces: [:plan]
      stage :second, next: :complete, #{placement}: [:looks]
    end

    checks do
      check :looks,
        judges: #{inspect(type)},
        implementation: Axonn.Engine.Pipeline.DslTest.Refuses
    end
    """)
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#judges_declared"
  test "a check judging a type nobody declares refuses the build" do
    assert_raise Spark.Error.DslError, ~r/judges :ghost, which is neither :run/, fn ->
      judging(:ghost, :preconditions)
    end
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#after_produces"
  test "an after check judging a type its own stage does not produce refuses the build" do
    assert_raise Spark.Error.DslError, ~r/after check :looks judges :plan, which the stage/, fn ->
      judging(:plan, :after)
    end
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#precondition_earlier"
  test "a precondition judging a type an earlier stage produces builds" do
    assert is_atom(judging(:plan, :preconditions))
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#precondition_none_earlier"
  test "a precondition judging a type no earlier stage produces refuses the build" do
    assert_raise Spark.Error.DslError,
                 ~r/preconditions check :looks judges :plan, which no earlier/,
                 fn ->
                   compile("""
                   artifacts do
                     artifact :plan do
                       label("Plan")
                       stored(:inline)
                       extract({Axonn.Engine.Pipeline.DslTest.Hooks, :effect})
                     end
                   end

                   pipeline do
                     stage :first, next: {:role, :second}, preconditions: [:looks]
                     stage :second, next: :complete, produces: [:plan]
                   end

                   checks do
                     check :looks,
                       judges: :plan,
                       implementation: Axonn.Engine.Pipeline.DslTest.Refuses
                   end
                   """)
                 end
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#cause_undeclared"
  test "a check refusing with a cause nobody declares refuses the build" do
    assert_raise Spark.Error.DslError, ~r/which is not a terminal cause/, fn ->
      refusing(:nobody_declares_this)
    end
  end

  @tag subject: "Axonn.Engine.Pipeline.Dsl#cause_declared"
  test "a check may refuse with the engine's causes, its own or a registered pipeline's" do
    assert is_atom(refusing(:unexpected_fault))
    assert is_atom(refusing(:probe_unsigned))

    assert is_atom(
             refusing(:own_cause, """
             causes do
               cause(:own_cause, label: "Own")
             end
             """)
           )
  end
end
