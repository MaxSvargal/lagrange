defmodule LagrangeGen.RestatedDepsTest do
  @moduledoc "A product restates no dependency a Lagrange package declares (`platform/FR-105`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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

  @lagrange_app ~s|{:lagrange_app, path: "deps/lagrange/packages/lagrange_app"}|

  @tag subject: "LagrangeGen.RestatedDeps.Check/fails-the-gate-on-a-pin"
  test "as a gate step, a restated pin fails and a restated hex range only reports", %{
    tmp_dir: tmp
  } do
    pinned =
      product(Path.join(tmp, "pinned"), %{
        "mix.exs" => [@lagrange_app, ~s|{:ash, "~> 3.0", override: true}|]
      })

    hex = product(Path.join(tmp, "hex"), %{"mix.exs" => [@lagrange_app, ~s|{:ash, "~> 3.0"}|]})

    assert {:failed, text} = Gatehouse.Gates.run_check(RestatedDeps.Check, pinned)
    assert text =~ "mix.exs:8: ash is declared by lagrange_app"
    assert {:ok, text} = Gatehouse.Gates.run_check(RestatedDeps.Check, hex)
    assert text =~ "delete this line, and add :ash to extra_applications"
  end

  defp checkout(dir, packages) do
    for {name, deps, snapshot?} <- packages do
      File.mkdir_p!(Path.join([dir, "packages", name]))
      File.write!(Path.join([dir, "packages", name, "mix.exs"]), package(deps))
      if snapshot?, do: File.write!(Path.join([dir, "packages", name, "api.snapshot"]), "")
    end

    git = &System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | &1], cd: dir)

    for args <- [~w(init -b main -q), ~w(add -A), ~w(commit -q -m packages)],
        do: {_out, 0} = git.(args)

    {ref, 0} = git.(~w(rev-parse HEAD))
    String.trim(ref)
  end

  @tag subject: ["platform/FR-131/S1", "platform/FR-131/S2", "platform/FR-131/S3"]
  test "the resolved directories and the ref read one package set, which a comment does not grow",
       %{tmp_dir: tmp} do
    framework = Path.join(tmp, "framework")

    ref =
      checkout(framework, [
        {"lagrange_web_kit", [~s|{:phoenix, "~> 1.7"}|], true},
        {"lagrange_admin_kit", [~s|{:phoenix_live_dashboard, "~> 0.9"}|], true},
        {"live_optimistic", [~s|{:sandbox_kit, github: "a/sandbox_kit", ref: "1"}|], true},
        {"lagrange_fonts", [~s|{:fonts, "~> 1.0"}|], false}
      ])

    root =
      product(Path.join(tmp, "product"), %{
        "mix.exs" => [
          ~s|{:lagrange_web_kit, path: "deps/lagrange/packages/lagrange_web_kit"}|,
          "# Only `lagrange_admin_kit` declares it, and this app does not depend on that kit.",
          ~s|{:phoenix_live_dashboard, "~> 0.9"}|,
          ~s|{:lagrange_fonts, path: "deps/lagrange/packages/lagrange_fonts"}|,
          ~s|{:fonts, "~> 1.0"}|
        ],
        "apps/web/mix.exs" => [
          ~s|{:live_optimistic, path: "../../deps/lagrange/packages/live_optimistic"}|,
          ~s|{:sandbox_kit, github: "a/sandbox_kit", ref: "2"}|
        ]
      })

    paths =
      for name <- ~w(lagrange_web_kit lagrange_admin_kit live_optimistic lagrange_fonts),
          into: %{},
          do: {String.to_atom(name), Path.join([framework, "packages", name])}

    [resolved, at_ref] =
      for read <- [RestatedDeps.resolved(paths), RestatedDeps.at_ref(framework, ref)] do
        packages = RestatedDeps.framework(root, read)
        {Enum.sort(Map.keys(packages)), RestatedDeps.restatements(root, packages)}
      end

    assert resolved == at_ref
    assert {["lagrange_web_kit", "live_optimistic"], [restated]} = resolved
    assert %{dep: :sandbox_kit, file: "apps/web/mix.exs", owners: ["live_optimistic"]} = restated
    assert RestatedDeps.blocking?(restated)
  end
end
