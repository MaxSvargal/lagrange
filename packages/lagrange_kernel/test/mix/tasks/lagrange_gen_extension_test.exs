defmodule Mix.Tasks.Lagrange.Gen.ExtensionTest do
  @moduledoc "`mix lagrange.gen.extension` scaffolds an extension package (`platform/FR-072`)."
  # Sync: compiles_modules -- it compiles the generated extension.
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag subject: "Mix.Tasks.Lagrange.Gen.Extension/scaffolds-a-package-that-compiles"
  test "scaffolds a package whose extension compiles and implements the contract", %{tmp_dir: dir} do
    LagrangeTestKit.Shell.capture()

    Mix.Tasks.Lagrange.Gen.Extension.run([
      "lagrange_gen_probe",
      "--path",
      dir,
      "--packages",
      ".."
    ])

    for file <-
          ~w(mix.exs CHANGELOG.md usage-rules.md README.md lib/lagrange_gen_probe/extension.ex),
        do: assert(File.regular?(Path.join(dir, file)), file)

    assert {:ok, _quoted} = dir |> Path.join("mix.exs") |> File.read!() |> Code.string_to_quoted()

    assert File.read!(Path.join(dir, "mix.exs")) =~
             ~s({:lagrange_resource, path: "../lagrange_resource"})

    assert File.read!(Path.join(dir, "README.md")) =~ "Spec namespace: `gen-probe`"
    assert File.read!(Path.join(dir, "CHANGELOG.md")) =~ "## Unreleased"

    [{module, _binary}] = Code.compile_file(Path.join(dir, "lib/lagrange_gen_probe/extension.ex"))
    assert module == LagrangeGenProbe.Extension
    assert Lagrange.Extension.extension?(module)
  end

  @tag subject: "Mix.Tasks.Lagrange.Gen.Extension/scaffolds-an-install-task-whose-test-passes"
  test "scaffolds an install task, and the package's own installer test passes", %{tmp_dir: dir} do
    LagrangeTestKit.Shell.capture()

    Mix.Tasks.Lagrange.Gen.Extension.run([
      "lagrange_gen_installed",
      "--path",
      dir,
      "--packages",
      ".."
    ])

    mix = File.read!(Path.join(dir, "mix.exs"))
    assert mix =~ ~s({:lagrange_kernel, path: "../lagrange_kernel"})
    assert mix =~ ~s({:igniter, "~> 0.6", optional: true})

    for file <-
          ~w(lib/lagrange_gen_installed/extension.ex lib/mix/tasks/lagrange_gen_installed.install.ex),
        do: Code.compile_file(Path.join(dir, file))

    [{test, _binary}] =
      Code.compile_file(Path.join(dir, "test/mix/tasks/lagrange_gen_installed_install_test.exs"))

    assert File.read!(Path.join(dir, "test/test_helper.exs")) =~ "ExUnit.start()"

    ran =
      for {name, 1} <- test.__info__(:functions),
          String.starts_with?(to_string(name), "test "),
          do: apply(test, name, [%{}])

    assert length(ran) == 1
  end
end
