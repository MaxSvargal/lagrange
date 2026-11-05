defmodule Lagrange.Engine.Flow.SettingsSectionTest do
  @moduledoc "`engine/FR-552`: a flow declares the settings a tenant may set."
  # guards: engine/FR-552 - a choice without a default refuses the build,
  # naming the flow and the choice.
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Flow.Info

  defp compile(settings) do
    name = "Lagrange.Engine.Flow.SettingsSectionTest.Probe#{System.unique_integer([:positive])}"

    [{module, _binary}] =
      Code.compile_string("""
      defmodule #{name} do
        use Lagrange.Engine.Flow

        conversation(false)
        capacity(holds_tenant_slot?: false)

        settings do
          #{settings}
        end

        flow do
          step :mark, run: Lagrange.Engine.Test.Flows.Bodies.Mark
        end
      end
      """)

    module
  end

  @tag subject: "Lagrange.Engine.Flow#settings-choice-without-default-refused"
  test "a choice without a default refuses the build, naming the flow and the choice" do
    error =
      assert_raise Spark.Error.DslError, fn ->
        compile("choice :route, [:single, :two_level]")
      end

    assert Exception.message(error) =~ ~r/SettingsSectionTest\.Probe\d+/
    assert Exception.message(error) =~ "choice :route"
  end

  @tag subject: "Lagrange.Engine.Flow#settings-default-outside-choice-refused"
  test "a choice whose default is none of its values refuses the build" do
    assert_raise Spark.Error.DslError, ~r/choice :route.*:three_level/s, fn ->
      compile("choice :route, [:single, :two_level], default: :three_level")
    end
  end

  @tag subject: "Lagrange.Engine.Flow#settings-read-back-with-defaults"
  test "declared settings and choices read back with their defaults" do
    module =
      compile("""
      setting :threshold, :decimal, default: 0
      choice :route, [:single, :two_level], default: :single
      """)

    assert [%{name: :threshold, type: :decimal, default: 0}] = Info.settings(module)

    assert [%{name: :route, values: [:single, :two_level], default: :single}] =
             Info.choices(module)
  end
end
