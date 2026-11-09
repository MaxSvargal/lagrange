defmodule Lagrange.Engine.Prompt.ShippedTest do
  @moduledoc """
  A prompt subject with no shipped template fails the build, naming it
  (`agents/FR-294`).
  """

  use ExUnit.Case, async: true

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Lagrange.Engine.Prompt.Shipped.load!/2#missing"
  test "a subject with no shipped template fails to compile, naming it", %{tmp_dir: tmp} do
    File.write!(Path.join(tmp, "fragment.present.md"), "Said once.\n")

    source = """
    defmodule Lagrange.Engine.Prompt.ShippedTest.Fixture#{System.unique_integer([:positive])} do
      @loaded Lagrange.Engine.Prompt.Shipped.load!(#{inspect(tmp)}, %{
                "fragment.present" => %{"text" => []},
                "fragment.missing" => %{"text" => []}
              })
    end
    """

    error =
      assert_raise CompileError, fn ->
        Code.compile_string(source, Path.join(tmp, "fixture.ex"))
      end

    assert Exception.message(error) =~ "fragment.missing has no shipped template"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Lagrange.Engine.Prompt.Shipped.load!/2#present"
  test "every subject present compiles", %{tmp_dir: tmp} do
    File.write!(Path.join(tmp, "fragment.present.md"), "Said {{ what }}.\n")

    assert {%{"fragment.present" => %{"text" => "Said {{ what }}."}},
            %{{"fragment.present", "text"} => _}} =
             Lagrange.Engine.Prompt.Shipped.load!(tmp, %{
               "fragment.present" => %{"text" => [:what]}
             })
  end
end
