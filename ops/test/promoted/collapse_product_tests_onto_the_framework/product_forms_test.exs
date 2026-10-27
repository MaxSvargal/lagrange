# Promoted from openspec/changes/collapse-product-tests-onto-the-framework/contract/product_forms_test.exs.
# Promoted out of the change at archive; the original stops running with it.

defmodule Axonn.Promoted.CollapseProductTestsOntoTheFramework.ProductFormsTest do
  @moduledoc """
  `testing/FR-011`, `FR-012`, `FR-013/S1`, `FR-015/S1` -- what form a product
  test takes and what it may duplicate, read by `Ops.ProductTests`.
  """
  use ExUnit.Case, async: true
  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "test"))
    %{dir: dir}
  end

  defp put(dir, name, body), do: File.write!(Path.join([dir, "test", name]), body)

  defp ceiling(dir, rows), do: File.write!(Path.join(dir, "test.ceiling"), rows)

  @tag subject: "Ops.ProductTests/product-forms-a-hand-written-file-over-the-app"
  test "a hand-written file over the app's ceiling is reported", %{dir: dir} do
    ceiling(dir, "hand_written 0\nunkeyed 0\nslow 0\nsync 0\n")
    put(dir, "plain_test.exs", "defmodule PlainTest do\n  use ExUnit.Case, async: true\nend\n")

    assert {:over, findings} = Ops.ProductTests.check(dir)

    assert Enum.any?(
             findings,
             &(&1.file == "test/plain_test.exs" and &1.detail =~ "hand_written 1 > 0")
           )
  end

  @tag subject: "Ops.ProductTests/product-forms-each-framework-form-is-recognised"
  test "each framework form is recognised", %{dir: dir} do
    put(dir, "a_test.exs", "defmodule ATest do\n  use Lagrange.Examples, for: Some.Resource\nend\n")
    put(dir, "b_test.exs", "defmodule BTest do\n  use LagrangeWeb.Journey\nend\n")
    put(dir, "c_test.exs", "defmodule CTest do\n  use Lagrange.Engine.Test.Case, async: true\nend\n")

    assert %{
             "test/a_test.exs" => :companion,
             "test/b_test.exs" => :journey,
             "test/c_test.exs" => :engine_kit
           } = Map.new(Ops.ProductTests.forms(dir), &{&1.file, &1.form})
  end

  @tag subject: "Ops.ProductTests/product-forms-an-unkeyed-test-over-the-app-s"
  test "an unkeyed test over the app's ceiling is reported by name", %{dir: dir} do
    ceiling(dir, "hand_written 1\nunkeyed 0\nslow 0\nsync 0\n")

    put(dir, "d_test.exs", """
    defmodule DTest do
      use ExUnit.Case, async: true
      test "an unkeyed case", do: :ok
    end
    """)

    assert {:over, findings} = Ops.ProductTests.check(dir)
    assert Enum.any?(findings, &(&1.detail =~ "an unkeyed case"))
  end

  @tag subject: "Ops.ProductTests/product-forms-a-product-test-keyed-to-a-framework"
  test "a product test keyed to a framework module is reported", %{dir: dir} do
    put(dir, "e_test.exs", """
    defmodule ETest do
      use ExUnit.Case, async: true
      @tag subject: "Lagrange.Engine.Pipeline.run"
      test "runs", do: :ok
    end
    """)

    assert [%{file: "test/e_test.exs", detail: detail}] =
             Ops.ProductTests.findings(dir, :framework_subject)

    assert detail =~ "Lagrange.Engine.Pipeline.run"
  end

  @tag subject: "Ops.ProductTests/product-forms-a-browser-test-outside-a-smoke-journey"
  test "a browser test outside a smoke journey is reported", %{dir: dir} do
    put(
      dir,
      "f_test.exs",
      "defmodule FTest do\n  use ExUnit.Case\n  @moduletag :playwright\nend\n"
    )

    put(
      dir,
      "g_test.exs",
      "defmodule GTest do\n  use LagrangeWeb.Journey, smoke: true\n  @moduletag :playwright\nend\n"
    )

    assert [%{file: "test/f_test.exs"}] = Ops.ProductTests.findings(dir, :browser)
  end

  @tag subject: "Ops.ProductTests/product-forms-a-sleeping-product-test-is-reported-and"
  test "a sleeping product test is reported, and no app test sleeps", %{dir: dir} do
    put(
      dir,
      "h_test.exs",
      "defmodule HTest do\n  test \"x\" do\n    :timer.sleep(5)\n  end\nend\n"
    )

    assert [%{file: "test/h_test.exs", line: 3}] = Ops.PackageTests.findings(dir, :sleep)
  end
end
