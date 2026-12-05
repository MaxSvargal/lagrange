defmodule Mix.Tasks.LagrangeTestKit.FoldTest do
  @moduledoc """
  `mix lagrange_test_kit.fold` lists the helpers of a product's tests that belong in a kit
  (`testing/FR-1622`): a support function two test files call, a body two test files repeat,
  and a helper with the body of a kit function.
  """
  # protects: testing/FR-1622 - the fold rule counts files and compares bodies up to names
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Mix.Tasks.LagrangeTestKit.Fold

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(dir, rel, text) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  defp run(dir) do
    capture_io(fn ->
      Fold.run([
        "--support",
        Path.join(dir, "support/**/*.ex"),
        "--tests",
        Path.join(dir, "**/*_test.exs")
      ])
    end)
  end

  @tag scenario: "testing/FR-1622/S1"
  test "a helper two files call is listed with both files, one called from one file is not",
       %{tmp_dir: dir} do
    write(dir, "support/helpers.ex", """
    defmodule Shop.Helpers do
      def sign_up(name), do: {:ok, name}
      def once, do: :one
    end
    """)

    write(dir, "a_test.exs", """
    defmodule ATest do
      use ExUnit.Case
      test "a", do: Shop.Helpers.sign_up("a")
      test "b", do: Shop.Helpers.once() && Shop.Helpers.once()
    end
    """)

    write(dir, "b_test.exs", """
    defmodule BTest do
      use ExUnit.Case
      import Shop.Helpers
      test "c", do: sign_up("c")
    end
    """)

    output = run(dir)

    assert output =~ "sign_up/1"
    assert output =~ "a_test.exs"
    assert output =~ "b_test.exs"
    refute output =~ "once/0"
  end

  @tag scenario: "testing/FR-1622/S2"
  test "a helper with the body of a kit function names the function, up to names",
       %{tmp_dir: dir} do
    write(dir, "support/errors.ex", """
    defmodule Shop.Errors do
      def messages(cs) do
        Ecto.Changeset.traverse_errors(cs, fn {msg, o} ->
          Regex.replace(~r"%{(\\w+)}", msg, fn _, k ->
            o |> Keyword.get(String.to_existing_atom(k), k) |> to_string()
          end)
        end)
      end
    end
    """)

    write(dir, "a_test.exs", "defmodule ATest do\n  use ExUnit.Case\nend\n")

    assert run(dir) =~ "LagrangeTestKit.DataCase.errors_on/1"
  end
end
