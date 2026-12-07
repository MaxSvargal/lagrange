defmodule Gatehouse.CompileConnectedTest do
  @moduledoc "`platform/FR-064/S1`: a new compile-connected edge is reported, naming both modules."
  use ExUnit.Case, async: true

  alias Gatehouse.CompileConnected

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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

  test "an edge with a file compiled from outside the project is left out" do
    xref = """
    /deps/lib/fixtures/flows.ex
    `-- /deps/lib/fixtures/macros.ex (compile)
    lib/pkg/router.ex
    |-- /deps/lib/fixtures/macros.ex (compile)
    `-- lib/pkg/plug.ex (compile)
    """

    assert CompileConnected.parse(xref) == [{"lib/pkg/router.ex", "lib/pkg/plug.ex"}]
  end

  @tag scenario: "testing/FR-930/S1"
  test "an accepted edge no longer measured is stale, and dropping it keeps the other rows' notes" do
    text =
      "# edges\n" <>
        "packages/pkg\tlib/pkg/router.ex\tlib/pkg/plug.ex  # owner: @ana until: 2027-01-01\n" <>
        "packages/pkg\tlib/pkg/router.ex\tlib/pkg/gone.ex\n" <>
        "packages/gone\tlib/a.ex\tlib/b.ex\n"

    assert CompileConnected.read(text)["packages/pkg"] == [
             {"lib/pkg/router.ex", "lib/pkg/plug.ex"},
             {"lib/pkg/router.ex", "lib/pkg/gone.ex"}
           ]

    measured = %{"packages/pkg" => CompileConnected.parse(@xref)}

    assert {[gone, project], kept} = CompileConnected.stale(text, measured)
    assert gone =~ "packages/pkg lib/pkg/router.ex -> lib/pkg/gone.ex"
    assert project =~ "packages/gone lib/a.ex -> lib/b.ex"

    assert kept ==
             "# edges\npackages/pkg\tlib/pkg/router.ex\tlib/pkg/plug.ex  # owner: @ana until: 2027-01-01\n"
  end
end
