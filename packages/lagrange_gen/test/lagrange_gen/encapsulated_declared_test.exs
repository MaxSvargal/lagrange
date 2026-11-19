defmodule LagrangeGen.EncapsulatedDeclaredTest do
  @moduledoc """
  The libraries `LagrangeGen.Encapsulated.Check` holds a product to come from
  each dependency's own `:lagrange_encapsulates` env, under the dependency's
  directory name; a dependency that sets nothing declares nothing.
  """
  # guards: LagrangeGen.Encapsulated.Check
  use ExUnit.Case, async: true

  alias LagrangeGen.Encapsulated.Check

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Two dependencies of this package, read through the check's env seam instead of the
  # application env: `:ash` declares `SealedLib`, `:igniter` sets only another key.
  defp env(:ash), do: [other: [Ignored], lagrange_encapsulates: [SealedLib]]
  defp env(:igniter), do: [lagrange_encapsulate: [Misspelt]]
  defp env(_app), do: []

  test "a dependency's declared library is reported under its directory, one that sets nothing adds none",
       %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "lib/product"))

    File.write!(Path.join(root, "lib/product/caller.ex"), """
    defmodule Product.Caller do
      def run, do: SealedLib.Engine.start()
    end
    """)

    package = Path.basename(Mix.Project.deps_paths()[:ash])
    declared = Check.declared(&env/1)

    assert declared == %{package => [SealedLib]}
    assert [finding] = Check.findings(root, declared)
    assert finding.file == "lib/product/caller.ex"
    assert finding.line == 2
    assert finding.blocking

    assert Gatehouse.Finding.describe(finding) =~
             "lib/product/caller.ex:2: SealedLib.Engine is #{package}'s to call"
  end
end
