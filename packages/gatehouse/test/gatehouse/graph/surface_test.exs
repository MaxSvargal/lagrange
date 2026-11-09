defmodule Gatehouse.Graph.SurfaceTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Graph.Surface
  alias Gatehouse.PackageSurface.Api

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @runner "defmodule Pkg.Runner do\n  @moduledoc \"Runs.\"\n  @moduledoc tier: :public\n  def run(a), do: a\nend\n"
  @case "if Mix.env() == :test do\n  defmodule Pkg.Case do\n    @moduledoc \"A case.\"\n    @moduledoc tier: :public\n    def start, do: :ok\n  end\nend\n"

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp snapshot!(root, listing),
    do: write(root, Api.snapshot(listing), Api.render(root, listing))

  @tag scenario: "testing/FR-928/S2"
  test "the production snapshot drops a kit module to the kit's listing, and the surface still defines it",
       %{tmp_dir: root} do
    pkg = Path.join(root, "packages/pkg")
    write(pkg, "lib/pkg/runner.ex", @runner)
    write(pkg, "lib/pkg/case.ex", @case)
    snapshot!(pkg, :api)
    previous = Api.rows(pkg)

    assert Api.listings(pkg) == [:api]
    assert "module Pkg.Case" in previous

    File.rm!(Path.join(pkg, "lib/pkg/case.ex"))
    write(pkg, "test_kit/pkg/case.ex", @case)

    assert Api.listings(pkg) == [:api, :test_kit]
    assert Api.rows(pkg) == ["fun Pkg.Runner.run/1", "module Pkg.Runner"]
    assert Api.rows(pkg, :test_kit) == ["fun Pkg.Case.start/0", "module Pkg.Case"]
    assert Surface.defined([pkg]) == MapSet.new([Pkg.Case, Pkg.Runner])

    snapshot!(pkg, :api)
    assert [_module, _fun, _module_early, _fun_early] = Api.problems(pkg, previous)

    snapshot!(pkg, :test_kit)
    assert Api.problems(pkg, previous) == []
    assert Api.problems(pkg, :head, :test_kit) == []
  end

  @tag scenario: "testing/FR-928/S2"
  test "a module the kit's listing holds is on the surface", %{tmp_dir: root} do
    pkg = Path.join(root, "packages/pkg")
    write(pkg, "lib/pkg/runner.ex", @runner)
    write(pkg, "test_kit/pkg/case.ex", @case)
    snapshot!(pkg, :api)
    snapshot!(pkg, :test_kit)

    assert Surface.modules([pkg]) == MapSet.new([Pkg.Case, Pkg.Runner])
  end
end
