defmodule Ops.Gates.PackageTestsVerdictTest do
  @moduledoc "The `package_tests` step gives a package's tests the verdict the suite gives them (`testing/FR-1021`)."
  # The Mix shell is one per VM.
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @package "packages/lagrange_resource"

  setup %{tmp_dir: root} do
    File.mkdir_p!(Path.join([root, @package, "test"]))
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    %{root: root}
  end

  defp put(root, name, body), do: File.write!(Path.join([root, @package, "test", name]), body)

  @tag subject: "testing/FR-1021/S1"
  test "a subject key three tests hold fails the step naming the key and each test", %{
    root: root
  } do
    put(root, "held_test.exs", """
    defmodule HeldTest do
      use ExUnit.Case, async: true
      @tag subject: "deployment/FR-202/S2"
      test "first holder", do: :ok
      @tag subject: "deployment/FR-202/S2"
      test "second holder", do: :ok
      @tag subject: "deployment/FR-202/S2"
      test "third holder", do: :ok
    end
    """)

    error = assert_raise Mix.Error, fn -> Ops.Gates.Runs.package_tests([], root) end

    assert error.message =~ "deployment/FR-202/S2"

    for name <- ["first holder", "second holder", "third holder"],
        do: assert(error.message =~ name)
  end

  @tag subject: "testing/FR-1021/S2"
  test "a builder word fails the step naming the file, the line and the word", %{root: root} do
    put(root, "word_test.exs", """
    defmodule WordTest do
      use ExUnit.Case, async: true
      @tag subject: "Kernel.word"
      test "a lane finishes", do: :ok
    end
    """)

    error = assert_raise Mix.Error, fn -> Ops.Gates.Runs.package_tests([], root) end

    assert error.message =~ "#{@package}/test/word_test.exs:4 vocabulary: lane 1"
  end

  @tag subject: "testing/FR-1021/S4"
  test "a ceiling overflow is reported and the step passes", %{root: root} do
    put(root, "long_test.exs", """
    defmodule LongTest do
      use ExUnit.Case, async: true
      @tag subject: "Kernel.long"
      test "long", do: :ok
    end
    """)

    File.write!(Path.join([root, @package, "test.ceiling"]), "lines 1\nsync 0\n")

    assert {:warned, _} = Ops.Gates.Runs.package_tests([], root)
    assert_received {:mix_shell, :info, [line]}
    assert IO.iodata_to_binary(line) =~ "reported: #{@package} ceiling: lagrange_resource: lines"
  end
end
