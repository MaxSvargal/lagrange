defmodule LagrangeHost.ReleaseStarterCommitTest do
  @moduledoc """
  A starter product's release names the commit the host's build checked out
  (`deployment/FR-517/S5`).
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @bin Path.expand("../priv/bin", __DIR__)
  @starter Path.expand("../../lagrange_kernel/priv/templates/starter/mix.exs", __DIR__)
  @steps Path.expand("../../lagrange_kernel/lib/mix/lagrange/release_steps.ex", __DIR__)
  @git_env [{"GIT_DIR", nil}, {"GIT_WORK_TREE", nil}, {"GIT_INDEX_FILE", nil}]

  defp put(path, body, mode \\ 0o644) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    File.chmod!(path, mode)
  end

  defp git(dir, args) do
    {out, 0} =
      System.cmd(
        "git",
        ["-c", "user.name=fixture", "-c", "user.email=fixture@example.com" | args],
        cd: dir,
        env: @git_env,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  defp starter(dir) do
    product = Path.join(dir, "shop")

    mix =
      @starter
      |> File.read!()
      |> String.replace("MyApp", "Shop")
      |> String.replace("my_app", "shop")
      |> String.replace("      MY_APP_DEPS", "")
      |> String.replace("  MY_APP_LAGRANGE\n\n", "")

    put(Path.join(product, "mix.exs"), mix)
    put(Path.join(product, "mise.toml"), "")
    put(Path.join(product, "ops/ansible/site.yml"), "---\n")
    put(Path.join(product, "ops/host/deploy.sh"), "")
    git(product, ["init", "--quiet"])
    git(product, ["add", "."])
    git(product, ["commit", "--quiet", "-m", "starter"])
    {product, git(product, ["rev-parse", "HEAD"])}
  end

  defp stub_mix(dir) do
    runner = Path.join(dir, "release.exs")

    put(runner, """
    [name, path] = System.argv()
    defmodule Boundary, do: defmacro(__using__(_opts), do: nil)
    defmodule Lagrange.Env, do: def(get(name, default), do: System.get_env(name, default))
    Code.require_file(#{inspect(@steps)})
    Mix.start()

    Mix.Project.in_project(String.to_atom(name), ".", fn _module ->
      File.mkdir_p!(Path.join(path, "bin"))
      File.write!(Path.join(path, "bin/" <> name), "#!/bin/sh\\n")
      File.chmod!(Path.join(path, "bin/" <> name), 0o755)
      release = %Mix.Release{name: String.to_atom(name), path: path}
      steps = Mix.Project.config()[:releases][String.to_atom(name)][:steps]
      Enum.reduce(steps -- [:assemble], release, fn step, release -> step.(release) end)
    end)
    """)

    stubs = Path.join(dir, "stubs")

    put(
      Path.join(stubs, "mix"),
      """
      #!/bin/sh
      [ "$1" = release ] || { [ "$1" = help ] && exit 1; exit 0; }
      exec elixir "#{runner}" "$2" "$5"
      """,
      0o755
    )

    stubs
  end

  @tag subject: "deployment/FR-517/S5"
  test "a starter product passes the host's commit check", %{tmp_dir: dir} do
    packages = Path.join(dir, "packages")
    File.mkdir_p!(Path.join(packages, "lagrange_host/priv"))
    File.cp_r!(@bin, Path.join(packages, "lagrange_host/priv/bin"))
    put(Path.join(dir, "none.env"), "")
    {product, sha} = starter(dir)

    {out, status} =
      System.cmd(
        "bash",
        [Path.join(packages, "lagrange_host/priv/bin/release.sh"), "build", sha],
        cd: product,
        stderr_to_stdout: true,
        env:
          @git_env ++
            [
              {"PATH", stub_mix(dir) <> ":" <> System.get_env("PATH")},
              {"LAGRANGE_ROOT", Path.join(dir, "opt")},
              {"LAGRANGE_RELEASE", "shop"},
              {"LAGRANGE_PRODUCT_ENV", Path.join(dir, "none.env")},
              {"LAGRANGE_CGROUP_ROOT", Path.join(dir, "cgroup")}
            ]
      )

    refute out =~ "the release names"
    assert status == 0, out
    assert File.read!(Path.join([dir, "opt/releases", sha, "COMMIT"])) == sha <> "\n"
  end
end
