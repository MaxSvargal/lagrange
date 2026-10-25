defmodule Gatehouse.CompileConnectedTest do
  @moduledoc "`platform/FR-064/S1`: a new compile-connected edge is reported, naming both modules."
  use ExUnit.Case, async: true

  alias Gatehouse.CompileConnected

  @moduletag :tmp_dir

  @xref """
  lib/pkg/router.ex
  |-- lib/pkg/plug.ex (compile)
  `-- lib/pkg/macros.ex (compile)
  lib/pkg/plug.ex
  `-- lib/pkg/macros.ex (export)
  """

  @tag scenario: "platform/FR-064/S1"
  test "a new compile-time edge is reported with both modules and the ceiling", %{tmp_dir: tmp} do
    File.mkdir_p!(Path.join(tmp, "packages/pkg/lib/pkg"))

    File.write!(
      Path.join(tmp, "packages/pkg/lib/pkg/router.ex"),
      "defmodule Pkg.Router do\nend\n"
    )

    File.write!(
      Path.join(tmp, "packages/pkg/lib/pkg/macros.ex"),
      "defmodule Pkg.Macros do\nend\n"
    )

    measured = %{"packages/pkg" => CompileConnected.parse(@xref)}

    accepted =
      CompileConnected.read(
        CompileConnected.render(%{"packages/pkg" => [{"lib/pkg/router.ex", "lib/pkg/plug.ex"}]})
      )

    assert [finding] = CompileConnected.findings(tmp, accepted, measured)
    assert finding =~ "packages/pkg has 2 compile-connected edges > 1"

    assert finding =~
             "Pkg.Router (lib/pkg/router.ex) -> Pkg.Macros (lib/pkg/macros.ex)"

    assert CompileConnected.findings(tmp, measured, measured) == []
  end
end
