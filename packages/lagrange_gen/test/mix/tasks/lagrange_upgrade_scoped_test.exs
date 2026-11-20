defmodule Mix.Tasks.Lagrange.UpgradeScopedTest do
  @moduledoc "`testing/FR-1335` S1 to S3: an in-process upgrade reads its product, tools and env from the calling test."
  # protects: two async upgrade tests never move, run in or read each other's product, stub or env
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Env

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)

  setup %{tmp_dir: tmp} do
    framework = Path.join(tmp, "framework")
    package = Path.join(framework, "packages/lagrange_fixture")

    write(package, %{
      "mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|,
      "api.snapshot" => ""
    })

    old = record(framework, "Add the fixture package")
    write(package, %{"CHANGELOG.md" => "- a change\n"})
    first = record(framework, "Change the fixture")
    write(package, %{"CHANGELOG.md" => "- a change\n- another\n"})
    second = record(framework, "Change the fixture again")

    %{framework: framework, old: old, targets: [first, second]}
  end

  # A product pinned at `old`, with a stub `mix` of its own that logs each
  # step's directory, name and LAGRANGE_PATH, and exits 0.
  defp product!(tmp, name, framework, old) do
    dir = Path.join(tmp, name)

    write(dir, %{
      "mix.exs" => """
      defmodule #{Macro.camelize(name)}.MixProject do
        use Mix.Project

        def project, do: [app: :#{name}, version: "0.1.0", deps: deps()]

        defp deps do
          [
            {:lagrange, git: #{inspect(framework)}, ref: "#{old}", manager: :make, app: false, compile: false},
            {:lagrange_fixture, path: "deps/lagrange/packages/lagrange_fixture"}
          ]
        end
      end
      """
    })

    bin = Path.join(tmp, name <> "_bin")
    log = Path.join(tmp, name <> ".log")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    echo "$(pwd -P)|$1|${LAGRANGE_PATH-unset}" >> "#{log}"
    exit 0
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    %{dir: dir, bin: bin, log: log}
  end

  defp clone!(framework, dir) do
    {_out, 0} =
      System.cmd("git", ["clone", "--quiet", framework, Path.join(dir, "deps/lagrange")],
        stderr_to_stdout: true
      )

    :ok
  end

  # Runs the upgrade in a Task of its own, under `env` declared for that
  # Task alone, the way a neighbouring async test would.
  defp upgrade(product, ref, env) do
    Task.async(fn ->
      Env.with_env(
        Map.merge(Map.new(@cleared, &{&1, nil}), %{
          "PATH" => product.bin <> ":" <> System.get_env("PATH")
        })
        |> Map.merge(env)
      )

      Mix.Tasks.Lagrange.Upgrade.run([ref], root: product.dir, shell: Mix.Shell.Process)
    end)
  end

  defp lines(log), do: log |> File.read!() |> String.split("\n", trim: true)

  defp pinned(product), do: File.read!(Path.join(product.dir, "mix.exs"))

  defp write(dir, files) do
    for {path, contents} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), contents)
    end
  end

  defp record(repo, subject) do
    git =
      &System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | &1],
        cd: repo,
        stderr_to_stdout: true
      )

    if !File.dir?(Path.join(repo, ".git")),
      do: {_out, 0} = git.(["init", "-b", "main", "--quiet"])

    {_out, 0} = git.(["add", "-A"])
    {_out, 0} = git.(["commit", "--quiet", "-m", subject])
    {sha, 0} = git.(["rev-parse", "HEAD"])
    String.trim(sha)
  end

  @tag scenario: "testing/FR-1335/S1"
  test "two async upgrades keep to their own products", %{
    tmp_dir: tmp,
    framework: framework,
    old: old,
    targets: [first, second]
  } do
    cwd = File.cwd!()
    a = product!(tmp, "product_a", framework, old)
    b = product!(tmp, "product_b", framework, old)
    checkout = %{"LAGRANGE_PATH" => framework}

    Task.await_many([upgrade(a, first, checkout), upgrade(b, second, checkout)], 60_000)

    assert pinned(a) =~ ~s|ref: "#{first}"|
    assert pinned(b) =~ ~s|ref: "#{second}"|
    refute pinned(a) =~ second
    refute pinned(b) =~ first
    assert File.cwd!() == cwd
  end

  @tag scenario: "testing/FR-1335/S2"
  test "a declared stub runs for its test only", %{
    tmp_dir: tmp,
    framework: framework,
    old: old,
    targets: [first, _second]
  } do
    path = System.get_env("PATH")
    a = product!(tmp, "product_a", framework, old)
    b = product!(tmp, "product_b", framework, old)
    checkout = %{"LAGRANGE_PATH" => framework}

    Task.await_many([upgrade(a, first, checkout), upgrade(b, first, checkout)], 60_000)

    for {product, other} <- [{a, b}, {b, a}] do
      dirs = for line <- lines(product.log), do: line |> String.split("|") |> hd()
      assert "deps.update" in Enum.map(lines(product.log), &Enum.at(String.split(&1, "|"), 1))
      assert Enum.uniq(dirs) == [real(product.dir)]
      refute real(other.dir) in dirs
    end

    assert System.get_env("PATH") == path
  end

  @tag scenario: "testing/FR-1335/S3"
  test "a declared variable reaches only its own test's commands", %{
    tmp_dir: tmp,
    framework: framework,
    old: old,
    targets: [first, _second]
  } do
    declared = product!(tmp, "product_a", framework, old)
    unset = product!(tmp, "product_b", framework, old)
    :ok = clone!(framework, unset.dir)

    Task.await_many(
      [
        upgrade(declared, first, %{"LAGRANGE_PATH" => framework}),
        upgrade(unset, first, %{"LAGRANGE_PATH" => nil})
      ],
      60_000
    )

    assert "#{real(declared.dir)}|precommit|#{framework}" in lines(declared.log)
    assert "#{real(unset.dir)}|precommit|unset" in lines(unset.log)
    assert pinned(unset) =~ ~s|ref: "#{first}"|
  end

  # The stub logs `pwd -P`; a tmp dir under a symlinked /tmp reads resolved.
  defp real(dir) do
    {out, 0} = System.cmd("sh", ["-c", "cd -P \"$1\" && pwd", "sh", dir])
    String.trim(out)
  end
end
