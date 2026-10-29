defmodule Lagrange.Engine.Pipeline.DslAliasTest do
  @moduledoc "`engine/FR-399/S4`: the former entry point no longer compiles."
  use ExUnit.Case, async: true

  @tag subject: "engine/FR-399/S4"
  test "a declaration through the old name fails naming the missing module" do
    error =
      assert_raise CompileError, fn ->
        ExUnit.CaptureIO.capture_io(:stderr, fn ->
          Code.compile_string("""
          defmodule Lagrange.Engine.Pipeline.DslAliasTest.Probe do
            use Lagrange.Engine.Pipeline.Dsl
          end
          """)
        end)
      end

    assert Exception.message(error) =~ "Lagrange.Engine.Pipeline.Dsl"
  end
end
