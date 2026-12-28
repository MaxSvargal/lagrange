defmodule Gatehouse.StepRunGuardBuildTest do
  @moduledoc "A commit guard reads the tree on the build in place and compiles nothing (`testing/FR-9166`)."
  # protects: testing/FR-9166
  # guards: a scratch Mix project with its own build; no ladder rung builds and runs a project.
  use ExUnit.Case, async: false

  @moduletag :scratch_project
  @moduletag timeout: 600_000

  @package Path.expand("../..", __DIR__)
  @step_alias Path.expand("../../priv/mix/step_alias.exs", __DIR__)
  @env [
    {"MIX_ENV", "test"},
    {"MIX_DEPS_PATH", nil},
    {"MIX_BUILD_PATH", nil},
    {"MIX_BUILD_ROOT", nil},
    {"GATEHOUSE_ACTOR", "agent"}
  ]

  setup_all do
    dir = Path.join(System.tmp_dir!(), "gatehouse-guard-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(dir) end)
    File.mkdir_p!(Path.join(dir, "lib"))
    File.mkdir_p!(Path.join(dir, "test"))
    File.write!(Path.join(dir, "lib/a.ex"), "defmodule A do\n  def go, do: 1\nend\n")
    File.write!(Path.join(dir, "test/a_test.exs"), "defmodule ATest do\n  use ExUnit.Case\nend\n")
    File.write!(Path.join(dir, ".gitignore"), "_build\ndeps\n")
    File.write!(Path.join(dir, ".gatehouse.exs"), ~s([base: "main", readonly: ["locked/**"]]\n))

    File.write!(Path.join(dir, "mix.exs"), """
    Code.require_file(#{inspect(@step_alias)})

    defmodule Scratch.MixProject do
      use Mix.Project

      def project do
        [
          app: :scratch,
          version: "0.1.0",
          elixir: "~> 1.18",
          deps: [{:gatehouse, path: #{inspect(@package)}}],
          aliases: Gatehouse.StepAlias.aliases()
        ]
      end
    end
    """)

    {_output, 0} =
      System.cmd("mix", ["deps.get"],
        cd: dir,
        env: Gatehouse.Tests.ChildEnv.env(@env),
        stderr_to_stdout: true
      )

    git(dir, ["init", "-q", "-b", "main"])
    git(dir, ["add", "-A"])
    git(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "base"])
    git(dir, ["checkout", "-q", "-b", "lane/x"])

    %{dir: dir, cold: guard(dir, "test_integrity")}
  end

  @tag scenario: "testing/FR-9166/S2"
  test "testing/FR-9166/S2 a guard with no built Gatehouse compiles and says so", %{cold: cold} do
    {stdout, stderr} = cold
    assert %{"step" => "test_integrity", "status" => _} = JSON.decode!(stdout)

    assert [_, n] =
             Regex.run(
               ~r/^gatehouse\.step test_integrity: compiled (\d+) files in \d+ s before the guard$/m,
               stderr
             )

    assert String.to_integer(n) > 0
  end

  @tag scenario: "testing/FR-9166/S1"
  test "testing/FR-9166/S1 a guard on a built checkout compiles nothing", %{dir: dir} do
    File.write!(Path.join(dir, "lib/a.ex"), "defmodule A do\n  def go, do: 2\nend\n")
    File.write!(Path.join(dir, "mix.lock"), File.read!(Path.join(dir, "mix.lock")) <> "\n")
    before = mtimes(dir)

    {stdout, stderr} = guard(dir, "readonly")

    assert %{"step" => "readonly", "status" => _} = JSON.decode!(stdout)
    assert mtimes(dir) == before
    refute stderr =~ "compiled"
    refute stderr =~ "Compiling"
  end

  test "testing/FR-9166 a guard compiles a half-written build anew", %{dir: dir} do
    ebin = Path.join(dir, "_build/test/lib/gatehouse/ebin")
    lost = for name <- ~w(Gates Budget), do: Path.join(ebin, "Elixir.Gatehouse.#{name}.beam")
    Enum.each(lost, &File.rm!/1)

    {stdout, stderr} = guard(dir, "readonly")

    assert %{"step" => "readonly", "status" => _} = JSON.decode!(stdout)
    assert Enum.all?(lost, &File.exists?/1)
    assert stderr =~ ~r/^gatehouse\.step readonly: compiled \d+ files/m
  end

  defp guard(dir, name) do
    err = Path.join(dir, "stderr-#{name}")

    {stdout, _status} =
      System.cmd("sh", ["-c", "mix gatehouse.step #{name} --format json 2>#{err}"],
        cd: dir,
        env: @env
      )

    {String.trim(stdout), File.read!(err)}
  end

  defp mtimes(dir) do
    for path <- Path.wildcard(Path.join(dir, "_build/**"), match_dot: true),
        File.regular?(path),
        into: %{},
        do: {path, File.stat!(path).mtime}
  end

  defp git(dir, args) do
    {output, status} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    assert status == 0, output
  end
end
