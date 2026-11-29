defmodule Lagrange.TestKit.ProductBuildTest do
  @moduledoc "`testing/FR-1088`: a product compiles the web kit with only what it uses."
  # protects: a product on the resource layer builds the web kit without the kit's suite-only platform packages or any dependency's test support, and a kit module needing a missing package names it at compile time
  use ExUnit.Case, async: true

  @moduletag slow: "compiles a product Mix project of its own"
  @moduletag timeout: :infinity
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @product Path.expand("../../fixture_product", __DIR__)
  @build Path.expand("../../../_build/fixture_product", __DIR__)

  @builds ~S'''
  defmodule FixtureProduct.BuildTest do
    use ExUnit.Case, async: true

    @absent ~w(lagrange_kernel lagrange_billing lagrange_storage lagrange_web_kit)a

    test "the build holds only what the product uses" do
      deps = Mix.Project.deps_paths()
      assert Enum.filter(@absent, &Map.has_key?(deps, &1)) == []

      assert Enum.filter(@absent, &is_list(:code.lib_dir(&1))) == []

      lib = Path.join(Mix.Project.build_path(), "lib")

      support =
        for app <- Map.keys(deps),
            beam <- Path.wildcard(Path.join([lib, Atom.to_string(app), "ebin", "*.beam"])),
            {:ok, {module, [compile_info: info]}} <-
              [:beam_lib.chunks(String.to_charlist(beam), [:compile_info])],
            source = to_string(info[:source]),
            String.contains?(source, "/test/support/"),
            do: "#{inspect(module)} from #{source}"

      assert support == []
    end

    test "the kit signs in through the product's own sign-in" do
      conn = Lagrange.TestKit.SignIn.sign_in(%Plug.Conn{}, %{id: 1})
      assert conn.assigns.member == %{id: 1}
    end
  end
  '''

  @needs_web_kit ~S'''
  defmodule FixtureProduct.NeedsWebKitTest do
    use ExUnit.Case, async: true
    require Lagrange.TestKit.SignIn

    @endpoint FixtureProduct.Endpoint

    def mount(conn, member),
      do: Lagrange.TestKit.SignIn.live_as(conn, member, "/", sign_in: :platform)
  end
  '''

  defp mix_test(tmp, name, source) do
    file = Path.join(tmp, name)
    File.write!(file, source)

    System.cmd("mix", ["test", "--no-start", file],
      cd: @product,
      stderr_to_stdout: true,
      env: [
        {"MIX_ENV", "test"},
        {"MIX_EXS", nil},
        {"MIX_BUILD_PATH", @build},
        {"MIX_BUILD_ROOT", nil}
      ]
    )
  end

  describe "testing/FR-1088/S1" do
    @describetag scenario: "testing/FR-1088/S1"

    @tag subject: "testing/FR-1088/S1"
    test "a product with the resource layer only compiles and runs its tests", %{tmp_dir: tmp} do
      {output, status} = mix_test(tmp, "build_test.exs", @builds)
      assert status == 0, output
      assert output =~ "2 passed", output
    end
  end

  describe "testing/FR-1088/S2" do
    @describetag scenario: "testing/FR-1088/S2"

    @tag subject: "testing/FR-1088/S2"
    test "a kit module that needs lagrange_web_kit fails the compile naming it", %{tmp_dir: tmp} do
      {output, status} = mix_test(tmp, "needs_web_kit_test.exs", @needs_web_kit)
      assert status != 0, output
      assert output =~ "needs lagrange_web_kit", output
    end
  end
end
