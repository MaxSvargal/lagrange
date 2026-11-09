defmodule Gatehouse.StaleRowsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Bookkeeping, PackageSurface}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp project(tmp, baseline, app) do
    write(
      tmp,
      ".gatehouse.exs",
      ~s([package_surface: [packages: "packages/*", consumers: ["packages/*"]]]\n)
    )

    write(tmp, "packages/pkg/mix.exs", "defmodule Pkg.MixProject do\nend\n")

    write(
      tmp,
      "packages/pkg/lib/pkg.ex",
      "defmodule Pkg do\n  def used, do: :ok\n  def spare, do: :ok\nend\n"
    )

    write(tmp, "packages/pkg/surface.baseline", baseline)
    write(tmp, "packages/pkg/options.ceiling", "options 0\n")
    write(tmp, "packages/app/mix.exs", "defmodule App.MixProject do\nend\n")
    write(tmp, "packages/app/lib/app.ex", app)
    Path.join(tmp, "packages/pkg")
  end

  @app "defmodule App do\n  def go, do: Pkg.used()\nend\n"

  @tag subject: "testing/FR-303/S1/a-deleted-functions-row-fails"
  test "a row for a function no module defines fails the step, naming it", %{tmp_dir: tmp} do
    project(tmp, "dead Lagrange.Billing.account_for/1\ndead Pkg.spare/0\n", @app)

    error = assert_raise Mix.Error, fn -> PackageSurface.main([], tmp) end
    assert error.message =~ "dead Lagrange.Billing.account_for/1 no longer holds"
    refute error.message =~ "Pkg.spare/0"
  end

  @tag subject: "testing/FR-303/S2/a-fixed-violations-row-fails"
  test "a row for a function another package now calls fails, naming the caller",
       %{tmp_dir: tmp} do
    project(
      tmp,
      "dead Pkg.spare/0\n",
      "defmodule App do\n  def go, do: {Pkg.used(), Pkg.spare()}\nend\n"
    )

    error = assert_raise Mix.Error, fn -> PackageSurface.main([], tmp) end
    assert error.message =~ "dead Pkg.spare/0 no longer holds: App calls it"

    PackageSurface.main(["--write"], tmp)
    assert PackageSurface.main([], tmp) == :ok
  end

  @tag subject: "testing/FR-303/S4/rewriting-drops-stale-rows-only"
  test "dropping stale rows keeps every other line byte for byte" do
    text =
      "# Surface rows\nunused Pkg.gone/0\n# kept on purpose\nunused Pkg.kept/1  # change: x\nenv lib/a.ex 2\n"

    {rows, kept} =
      Bookkeeping.stale(:package_surface, text, ["unused Pkg.kept/1", "env lib/a.ex"])

    assert Enum.map(rows, & &1.key) == ["unused Pkg.gone/0"]

    assert kept ==
             "# Surface rows\n# kept on purpose\nunused Pkg.kept/1  # change: x\nenv lib/a.ex 2\n"
  end

  test "a history file has no stale row" do
    assert Bookkeeping.stale(:register, "a\nb\n", []) == {[], "a\nb\n"}
  end
end
