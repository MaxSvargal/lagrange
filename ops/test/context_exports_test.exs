defmodule Axonn.ContextExportsTest do
  @moduledoc """
  `platform/FR-003`: the scan behind the `context_exports` precommit step, on
  fixture trees, and the shape of `ops/contexts.exs`. The measured tree is the
  step's.
  """
  use ExUnit.Case, async: true

  @tag :tmp_dir
  @tag subject: "Ops.ContextExports/export-covers-own-module-not"
  test "an export covers its own module and not the modules nested in it", %{tmp_dir: root} do
    write!(root, "apps/axonn/lib/axonn/x/a.ex", """
    defmodule Axonn.X.A do
      defmodule B, do: nil
    end
    """)

    write!(root, "apps/axonn/lib/axonn/y/caller.ex", """
    defmodule Axonn.Y.Caller do
      def a, do: Axonn.X.A
      def b, do: Axonn.X.A.B
    end
    """)

    declaration = %{
      "X" => [layer: :l1, exports: [Axonn.X.A]],
      "Y" => [layer: :l3, exports: []]
    }

    assert Ops.ContextExports.violations(root, declaration, []) == [
             {"apps/axonn/lib/axonn/y/caller.ex", Axonn.X.A.B}
           ]
  end

  defp write!(root, relative, source) do
    path = Path.join(root, relative)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, source)
  end
end
