defmodule LagrangeHost.ReleaseSbomTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @release Path.expand("../priv/bin/release.sh", __DIR__)
  @workspace Path.expand("../../..", __DIR__)
  @mix_env ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_LOCKFILE MIX_TARGET MIX_EXS)

  defp run(cmd, args, dir) do
    env =
      [{"LAGRANGE_ROOT", dir}, {"LAGRANGE_RELEASE", "demo"}, {"LAGRANGE_PRODUCT_ENV", "none.env"}] ++
        Enum.map(@mix_env, &{&1, nil})

    {out, status} = System.cmd(cmd, args, cd: dir, env: env, stderr_to_stdout: true)
    assert status == 0, out
    out
  end

  @tag timeout: 300_000
  test "the release's bom.json lists every locked package", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Demo.MixProject do
      use Mix.Project

      def project do
        [app: :demo, version: "0.1.0", deps_path: #{inspect(Path.join(@workspace, "deps"))},
         deps: [{:sbom, "~> 0.12", runtime: false},
               {:hex_core, "~> 0.22", runtime: false, override: true}]]
      end
    end
    """)

    File.cp!(Path.join(@workspace, "mix.lock"), Path.join(dir, "mix.lock"))
    File.write!(Path.join(dir, "none.env"), "")
    run("mix", ["deps.unlock", "--unused"], dir)
    run("mix", ["compile"], dir)
    locked = dir |> Path.join("mix.lock") |> Mix.Dep.Lock.read()
    rel = Path.join(dir, "rel")
    File.mkdir_p!(rel)

    run("bash", [@release, "sbom", rel], dir)

    components =
      rel |> Path.join("bom.json") |> File.read!() |> JSON.decode!() |> Map.fetch!("components")

    names = MapSet.new(components, & &1["name"])

    assert MapSet.size(names) > 1
    assert MapSet.subset?(MapSet.new(Map.keys(locked), &to_string/1), names)
  end

  @tag timeout: 300_000
  test "an umbrella's bom.json is written although its root has dependencies of its own",
       %{tmp_dir: dir} do
    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Umbrella.MixProject do
      use Mix.Project

      def project do
        [apps_path: "apps", deps_path: #{inspect(Path.join(@workspace, "deps"))},
         deps: [{:jason, "~> 1.0"}]]
      end
    end
    """)

    app = Path.join([dir, "apps", "demo"])
    File.mkdir_p!(app)

    File.write!(Path.join(app, "mix.exs"), """
    defmodule Demo.MixProject do
      use Mix.Project

      def project do
        [app: :demo, version: "0.1.0", build_path: "../../_build", lockfile: "../../mix.lock",
         deps_path: #{inspect(Path.join(@workspace, "deps"))},
         deps: [{:sbom, "~> 0.12", runtime: false},
               {:hex_core, "~> 0.22", runtime: false, override: true}]]
      end
    end
    """)

    File.cp!(Path.join(@workspace, "mix.lock"), Path.join(dir, "mix.lock"))
    File.write!(Path.join(dir, "none.env"), "")
    run("mix", ["deps.unlock", "--unused"], dir)
    run("mix", ["compile"], dir)
    rel = Path.join(dir, "rel")
    File.mkdir_p!(rel)

    out = run("bash", [@release, "sbom", rel], dir)

    refute out =~ "could not be written"
    assert rel |> Path.join("bom.json") |> File.exists?()
  end
end
