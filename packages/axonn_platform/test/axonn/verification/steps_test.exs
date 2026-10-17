defmodule Axonn.Verification.StepsTest do
  use ExUnit.Case, async: true

  defp compile(body) do
    name = "Axonn.Verification.StepsTest.C#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{name} do
      use Axonn.Examples, for: Axonn.Engine.Test.Flows.Parent, register: false
    #{body}
    end
    """)
  end

  test "an example with both steps and on does not compile" do
    error =
      assert_raise CompileError, fn ->
        compile("""
          example :both do
            on :row
            steps start: %{}
            outcome :completed
          end
        """)
      end

    assert Exception.message(error) =~ "steps and on are exclusive"
  end

  test "an example on a flow without steps does not compile" do
    error =
      assert_raise CompileError, fn ->
        compile("""
          example :bare do
            outcome :completed
          end
        """)
      end

    assert Exception.message(error) =~ ":bare on flow Axonn.Engine.Test.Flows.Parent has no steps"
  end
end
