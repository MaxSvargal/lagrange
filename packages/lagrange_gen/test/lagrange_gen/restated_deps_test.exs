defmodule LagrangeGen.RestatedDepsTest do
  @moduledoc "A product restates no dependency a Lagrange package declares (`platform/FR-105`)."
  use ExUnit.Case, async: true
  @moduletag :tmp_dir

  alias LagrangeGen.RestatedDeps

  defp package(deps) do
    """
    defmodule Package.MixProject do
      use Mix.Project
      def project, do: [app: :package, version: "0.1.0", deps: deps()]

      defp deps do
        [
    #{Enum.map_join(deps, ",\n", &"      #{&1}")}
        ]
      end
    end
    """
  end

  defp product(tmp, files) do
    for {path, deps} <- files do
      File.mkdir_p!(Path.dirname(Path.join(tmp, path)))
      File.write!(Path.join(tmp, path), package(deps))
    end

    tmp
  end

  defp framework do
    %{
      "lagrange_browser" =>
        package([
          ~s|{:ex_sandbox, github: "FoundryStack/ex_sandbox", ref: "85ac91c", override: true}|,
          ~s|{:jason, "~> 1.2"}|,
          ~s|{:lagrange_site, path: "../lagrange_site", env: Mix.env()}|,
          ~s|{:live_optimistic, path: "../live_optimistic", env: Mix.env()}|,
          ~s|{:gatehouse, path: "../../packages/gatehouse", only: :test}|,
          ~s|{:mox, "~> 1.0", only: [:dev, :test]}|,
          ~s|{:igniter, "~> 0.6", optional: true}|
        ]),
      "lagrange_hosting" =>
        package([
          ~s|{:ex_sandbox, github: "FoundryStack/ex_sandbox", ref: "85ac91c", override: true}|,
          ~s|{:muontrap, path: "../vendor/muontrap", override: true}|
        ])
    }
  end

  @tag scenario: "platform/FR-105/S1"
  test "a restated pin names the dep, its owners and the fix, and blocks", %{tmp_dir: tmp} do
    root =
      product(tmp, %{
        "mix.exs" => [],
        "apps/app/mix.exs" => [
          ~s|{:ex_sandbox,\n       github: "FoundryStack/ex_sandbox", ref: "d7776fe", override: true}|
        ]
      })

    assert [restated] = RestatedDeps.restatements(root, framework())

    assert restated == %{
             dep: :ex_sandbox,
             file: "apps/app/mix.exs",
             line: 7,
             owners: ["lagrange_browser", "lagrange_hosting"],
             pinned: true
           }

    assert RestatedDeps.blocking?(restated)

    assert RestatedDeps.describe(restated) ==
             "apps/app/mix.exs:7: ex_sandbox is declared by lagrange_browser and lagrange_hosting: " <>
               "delete this line, and add :ex_sandbox to extra_applications if the product calls it"
  end

  @tag scenario: "platform/FR-105/S2"
  test "a restated hex range is reported and does not block", %{tmp_dir: tmp} do
    root = product(tmp, %{"mix.exs" => [~s|{:jason, "~> 1.4"}|]})

    assert [%{dep: :jason, owners: ["lagrange_browser"], pinned: false} = restated] =
             RestatedDeps.restatements(root, framework())

    refute RestatedDeps.blocking?(restated)
  end

  test "a product's own pin on a dep Lagrange takes from hex is pinned", %{tmp_dir: tmp} do
    root = product(tmp, %{"mix.exs" => [~s|{:jason, "~> 1.4", override: true}|]})

    assert [%{dep: :jason, pinned: true}] = RestatedDeps.restatements(root, framework())
  end

  @tag scenario: "platform/FR-105/S3"
  test "a Lagrange package, a test-only and an optional dep of a package are the product's to name",
       %{tmp_dir: tmp} do
    root =
      product(tmp, %{
        "mix.exs" => [
          ~s|{:lagrange_site, path: "deps/lagrange/packages/lagrange_site"}|,
          ~s|{:live_optimistic, path: "deps/lagrange/packages/live_optimistic"}|,
          ~s|{:gatehouse, path: "deps/lagrange/packages/gatehouse", only: [:dev, :test]}|,
          ~s|{:mox, "~> 1.0", only: :test}|,
          ~s|{:igniter, "~> 0.6"}|,
          ~s|{:req, "~> 0.5"}|
        ]
      })

    assert RestatedDeps.restatements(root, framework()) == []
  end

  @tag subject: "LagrangeGen.RestatedDeps.Check/fails-the-gate-on-a-pin"
  test "as a gate step, a restated pin fails and a restated hex range only reports", %{
    tmp_dir: tmp
  } do
    pinned =
      product(Path.join(tmp, "pinned"), %{"mix.exs" => [~s|{:ash, "~> 3.0", override: true}|]})

    hex = product(Path.join(tmp, "hex"), %{"mix.exs" => [~s|{:ash, "~> 3.0"}|]})

    assert {:failed, text} = Gatehouse.Gates.run_check(RestatedDeps.Check, pinned)
    assert text =~ "mix.exs:7: ash is declared by lagrange_app"
    assert {:ok, text} = Gatehouse.Gates.run_check(RestatedDeps.Check, hex)
    assert text =~ "delete this line, and add :ash to extra_applications"
  end
end
