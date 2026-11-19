defmodule LagrangeGen.EncapsulatedDeclaredTest do
  @moduledoc """
  The libraries `LagrangeGen.Encapsulated.Check` holds a product to come from
  each dependency's own `:lagrange_encapsulates` env, under the dependency's
  directory name; a dependency that sets nothing declares nothing.
  """
  # guards: LagrangeGen.Encapsulated.Check
  # Sync: app_env -- the test writes the :ash and :igniter application env.
  use ExUnit.Case, async: false

  alias LagrangeGen.Encapsulated.Check

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Two dependencies of this package: `:ash` is made to declare `SealedLib`,
  # `:igniter` sets nothing. Each env is restored on exit.
  setup do
    for app <- [:ash, :igniter] do
      found = Application.fetch_env(app, :lagrange_encapsulates)

      on_exit(fn ->
        case found do
          {:ok, value} -> Application.put_env(app, :lagrange_encapsulates, value)
          :error -> Application.delete_env(app, :lagrange_encapsulates)
        end
      end)
    end

    Application.put_env(:ash, :lagrange_encapsulates, [SealedLib])
    Application.delete_env(:igniter, :lagrange_encapsulates)
    :ok
  end

  test "a dependency's declared library is reported under its directory, one that sets nothing adds none",
       %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "lib/product"))

    File.write!(Path.join(root, "lib/product/caller.ex"), """
    defmodule Product.Caller do
      def run, do: SealedLib.Engine.start()
    end
    """)

    package = Path.basename(Mix.Project.deps_paths()[:ash])

    assert [finding] = Check.findings(root)
    assert finding.file == "lib/product/caller.ex"
    assert finding.line == 2
    assert finding.blocking

    assert Gatehouse.Finding.describe(finding) =~
             "lib/product/caller.ex:2: SealedLib.Engine is #{package}'s to call"
  end
end
