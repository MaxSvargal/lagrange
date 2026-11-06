defmodule Lagrange.Engine.Prompt.LiquidMethodTest do
  @moduledoc """
  A method template that uses a variable its call does not declare fails
  the build, naming it, and every call places its slots once
  (`agents/FR-279`).
  """

  use ExUnit.Case, async: true

  alias Lagrange.Engine.Roles.Method

  describe "agents/FR-279/S2: an undeclared variable never reaches a model" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Engine.Roles.Method.__using__/1#undeclared"
    test "a template using {{ budget }} with no `budget` declared fails to compile, naming it",
         %{tmp_dir: tmp} do
      write_fixture!(tmp, """
      <!-- prompt: plan -->
      Objective: {{ objective }}
      Budget: {{ budget }}
      """)

      source = """
      defmodule Lagrange.Engine.Prompt.LiquidMethodTest.Fixture#{System.unique_integer([:positive])} do
        use Lagrange.Engine.Roles.Method, dir: "fixture", variables: [plan: [:objective]]
        def sent(assigns), do: plan_prompt(%{prompt: nil}, assigns)
      end
      """

      error =
        assert_raise CompileError, fn ->
          Code.compile_string(source, Path.join(tmp, "fixture.ex"))
        end

      assert Exception.message(error) =~ "`budget`"
      assert Exception.message(error) =~ "`plan`"
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Engine.Roles.Method.__using__/1#declared"
    test "the same template compiles once `budget` is declared, and renders strictly",
         %{tmp_dir: tmp} do
      write_fixture!(tmp, """
      <!-- prompt: plan -->
      Objective: {{ objective }}
      Budget: {{ budget }}
      """)

      name =
        :"Elixir.Lagrange.Engine.Prompt.LiquidMethodTest.Declared#{System.unique_integer([:positive])}"

      Code.compile_string(
        """
        defmodule #{inspect(name)} do
          use Lagrange.Engine.Roles.Method,
            dir: "fixture",
            variables: [plan: [:objective, :budget]],
            slots: [plan: []]
          def sent(assigns), do: plan_prompt(%{prompt: nil}, assigns)
        end
        """,
        Path.join(tmp, "fixture.ex")
      )

      assert name.sent(objective: "a shop", budget: "small") ==
               "Objective: a shop\nBudget: small\n"

      assert_raise ArgumentError, ~r/`budget`/, fn -> name.sent(objective: "a shop") end
    end
  end

  describe "agents/FR-279: every call places its slots exactly once" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Engine.Roles.Method.compile!/3#no_slot"
    test "a method with no `{{ contract }}` slot fails to compile, naming the call and slot",
         %{tmp_dir: tmp} do
      path =
        write_fixture!(tmp, """
        <!-- prompt: execute -->
        {% task %}Objective: {{ objective }}{% endtask %}{{ runtime }}
        """)

      error =
        assert_raise CompileError, fn -> Method.compile!(path, execute: [:objective]) end

      assert Exception.message(error) =~ "the call `execute` has no `{{ contract }}` slot"
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Engine.Roles.Method.compile!/3#twice"
    test "a task block placed twice fails to compile", %{tmp_dir: tmp} do
      path =
        write_fixture!(tmp, """
        <!-- prompt: plan -->
        {% task %}{{ objective }}{% endtask %}{% task %}again{% endtask %}{{ runtime }}

        {{ contract }}
        """)

      error =
        assert_raise CompileError, fn -> Method.compile!(path, plan: [:objective, :contract]) end

      assert Exception.message(error) =~ "places the `{% task %}` block 2 times"
    end
  end

  defp write_fixture!(tmp, method) do
    File.mkdir_p!(Path.join(tmp, "fixture"))
    File.write!(Path.join([tmp, "fixture", "identity.md"]), "You are the Fixture.\n")
    path = Path.join([tmp, "fixture", "method.md"])
    File.write!(path, method)
    path
  end
end
