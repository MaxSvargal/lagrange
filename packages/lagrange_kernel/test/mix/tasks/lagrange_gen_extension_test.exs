defmodule Mix.Tasks.Lagrange.Gen.ExtensionTest do
  @moduledoc "`mix lagrange.gen.extension` scaffolds an extension package (`platform/FR-072`)."
  # Sync: compiles_modules -- it compiles the generated extension.
  use ExUnit.Case, async: false

  @moduletag :tmp_dir

  @tag subject: "Mix.Tasks.Lagrange.Gen.Extension/scaffolds-a-package-that-compiles"
  test "scaffolds a package whose extension compiles and implements the contract", %{tmp_dir: dir} do
    LagrangeTestKit.Shell.capture()

    Mix.Tasks.Lagrange.Gen.Extension.run(["lagrange_gen_probe", "--path", dir, "--packages", ".."])

    for file <- ~w(mix.exs CHANGELOG.md usage-rules.md README.md lib/lagrange_gen_probe/extension.ex),
        do: assert(File.regular?(Path.join(dir, file)), file)

    assert {:ok, _quoted} = dir |> Path.join("mix.exs") |> File.read!() |> Code.string_to_quoted()
    assert File.read!(Path.join(dir, "mix.exs")) =~ ~s({:lagrange_resource, path: "../lagrange_resource"})
    assert File.read!(Path.join(dir, "README.md")) =~ "Spec namespace: `gen-probe`"
    assert File.read!(Path.join(dir, "CHANGELOG.md")) =~ "## Unreleased"

    [{module, _binary}] = Code.compile_file(Path.join(dir, "lib/lagrange_gen_probe/extension.ex"))
    assert module == LagrangeGenProbe.Extension
    assert Lagrange.Extension.extension?(module)
  end
end
