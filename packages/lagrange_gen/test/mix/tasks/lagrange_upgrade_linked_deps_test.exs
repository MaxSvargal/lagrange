defmodule Mix.Tasks.Lagrange.UpgradeLinkedDepsTest do
  @moduledoc """
  A pin bump in a worktree whose `deps` and `_build` link to the main
  checkout's writes only the worktree (`platform/FR-272/S4`). The fixture
  product is a git repository fetched at the framework's first commit, with
  a linked worktree whose `deps` and `_build` are links to the main
  checkout's.
  """
  # protects: platform/FR-272
  # Sync: node_cwd -- the task reads the product from the working directory and the Mix env, which the test changes
  use ExUnit.Case, async: false
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)

  setup %{tmp_dir: tmp} do
    LagrangeTestKit.Env.with_env(Map.new(@cleared, &{&1, nil}))
    previous_shell = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous_shell) end)

    framework = Path.join(tmp, "framework")
    package = Path.join(framework, "packages/lagrange_fixture")

    write(package, %{
      "mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|,
      "CHANGELOG.md" => "# Changelog\n\n## Unreleased\n",
      "lib/lagrange_fixture.ex" => "defmodule LagrangeFixture do\n  def a, do: :a\nend\n"
    })

    old = record(framework, "Add the fixture package")
    write(package, %{"lib/lagrange_fixture/b.ex" => "defmodule LagrangeFixture.B do\nend\n"})
    new = record(framework, "Add LagrangeFixture.B")

    main = Path.join(tmp, "main")

    write(main, %{
      ".gitignore" => "deps/\n_build/\n/tmp/\n",
      "mix.exs" => """
      defmodule Product.MixProject do
        use Mix.Project

        def project,
          do: [app: :product, version: "0.1.0", deps: deps(), aliases: [precommit: ["compile"]]]

        defp deps do
          [
            {:lagrange, git: #{inspect(framework)}, ref: "#{old}", manager: :make, app: false, compile: false},
            {:lagrange_fixture, path: "deps/lagrange/packages/lagrange_fixture"}
          ]
        end
      end
      """,
      "lib/product.ex" => "defmodule Product do\n  def a, do: LagrangeFixture.a()\nend\n"
    })

    {_out, 0} = mix(main, ["deps.get"])
    {_out, 0} = mix(main, ["compile"])
    record(main, "Product at the old pin")

    worktree = Path.join(tmp, "wt")
    {_out, 0} = System.cmd("git", ["-C", main, "worktree", "add", "-q", worktree])
    for name <- ~w(deps _build), do: File.ln_s!(Path.join(main, name), Path.join(worktree, name))

    %{main: main, worktree: worktree, old: old, new: new}
  end

  defp mix(dir, args),
    do:
      System.cmd("mix", args,
        cd: dir,
        env: Enum.map(@cleared, &{&1, nil}),
        stderr_to_stdout: true
      )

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

    if !File.dir?(Path.join(repo, ".git")), do: {_out, 0} = git.(["init", "--quiet"])
    {_out, 0} = git.(["add", "-A"])
    {_out, 0} = git.(["commit", "--quiet", "-m", subject])
    {sha, 0} = git.(["rev-parse", "HEAD"])
    String.trim(sha)
  end

  defp output do
    receive do
      {:mix_shell, _kind, [text]} -> text <> "\n" <> output()
    after
      0 -> ""
    end
  end

  # Every file and link under the main checkout's deps and _build, and its lock.
  defp main_bytes(main) do
    for path <- [
          Path.join(main, "mix.lock")
          | Path.wildcard(Path.join(main, "{deps,_build}/**"), match_dot: true)
        ],
        into: %{} do
      case File.lstat!(path) do
        %File.Stat{type: :regular} -> {path, :crypto.hash(:sha256, File.read!(path))}
        %File.Stat{type: :symlink} -> {path, {:link, File.read_link!(path)}}
        %File.Stat{type: type} -> {path, type}
      end
    end
  end

  @tag scenario: "platform/FR-272/S4"
  test "platform/FR-272/S4 a linked deps is copied before the fetch", ctx do
    before = main_bytes(ctx.main)

    File.cd!(ctx.worktree, fn -> Mix.Tasks.Lagrange.Upgrade.run([ctx.new]) end)

    printed = output()

    assert main_bytes(ctx.main) == before

    for name <- ~w(deps _build) do
      assert {:ok, %File.Stat{type: :directory}} = File.lstat(Path.join(ctx.worktree, name))
      assert printed =~ "#{name} linked to #{Path.join(ctx.main, name)}"
    end

    assert File.read!(Path.join(ctx.worktree, "mix.lock")) =~ ctx.new
    refute File.read!(Path.join(ctx.main, "mix.lock")) =~ ctx.new
    assert printed =~ "precommit: ok"
  end

  test "a dry run reports the copy and makes none", ctx do
    File.cd!(ctx.worktree, fn -> Mix.Tasks.Lagrange.Upgrade.run([ctx.new, "--dry-run"]) end)

    printed = output()

    for name <- ~w(deps _build) do
      assert {:ok, %File.Stat{type: :symlink}} = File.lstat(Path.join(ctx.worktree, name))
      assert printed =~ "#{name} linked to #{Path.join(ctx.main, name)}"
    end
  end
end
