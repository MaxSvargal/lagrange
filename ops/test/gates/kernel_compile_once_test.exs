# protects: testing/FR-1363 - the boundary step compiles each kernel package
# with warnings as errors, so no other step compiles it again.
defmodule Ops.Gates.KernelCompileOnceTest do
  use ExUnit.Case, async: true

  alias Ops.Gates.Runs

  # A compile takes a lane slot, which a loaded machine hands out late.
  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Prints one warning per package and records each call, failing on it only
  # under `--warnings-as-errors`, as `mix compile` does.
  @fake_mix """
  #!/bin/sh
  echo "$(basename "$PWD") $*" >> ../../mix.log
  cat <<OUTPUT
      warning: variable "unused_on_purpose" is unused (if the variable is not meant to be used, prefix it with an underscore)
      │
    3 │     unused_on_purpose = 1
      │     ~~~~~~~~~~~~~~~~~
      │
      └─ lib/$(basename "$PWD").ex:3:5
  OUTPUT
  case " $* " in
    *" --warnings-as-errors "*)
      echo "Compilation failed due to warnings while using the --warnings-as-errors option"
      exit 1
      ;;
  esac
  """

  defp package(root, name) do
    dir = Path.join(root, "packages/#{name}")
    File.mkdir_p!(Path.join(dir, "lib"))

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project

      def project,
        do: [app: :#{name}, version: "0.0.0", compilers: [:boundary | Mix.compilers()], deps: []]
    end
    """)
  end

  defp fake_mix(root) do
    path = Path.join(root, "mix")
    File.write!(path, @fake_mix)
    File.chmod!(path, 0o755)
    path
  end

  defp compiled(root) do
    for line <- root |> Path.join("mix.log") |> File.read!() |> String.split("\n", trim: true),
        do: line |> String.split(" ") |> hd()
  end

  @tag scenario: "testing/FR-1363/S2"
  test "S2 a kernel warning fails the boundary step by name and another package passes", %{
    tmp_dir: root
  } do
    {_, 0} = System.cmd("git", ["init", "-q"], cd: root)
    package(root, "lagrange_resource")
    package(root, "scratch")

    error =
      assert_raise Mix.Error, fn -> Runs.boundary_packages([], root, mix: fake_mix(root)) end

    assert error.message =~ "packages/lagrange_resource: does not compile alone"
    assert error.message =~ ~s(variable "unused_on_purpose" is unused)
    assert error.message =~ "lib/lagrange_resource.ex:3"
    refute error.message =~ "its boundaries were not checked"
    refute error.message =~ "packages/scratch"

    Runs.starter(root, check: fn _root -> :ok end)
    assert Enum.sort(compiled(root)) == ["lagrange_resource", "scratch"]
  end
end
