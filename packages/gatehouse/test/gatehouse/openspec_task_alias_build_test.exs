defmodule Gatehouse.OpenspecTaskAliasBuildTest do
  @moduledoc """
  `mix gatehouse.openspec.task`, a text check of `tasks.md`, reads the tree
  on the build in place and compiles nothing (`testing/FR-12193`): 81 of its
  1,200 loop runs in the week to 2026-12-19 failed on a dependency compile.
  """
  # protects: testing/FR-12193
  # guards: a scratch Mix project with its own build; no ladder rung builds and runs a project.
  use ExUnit.Case, async: false

  @moduletag :scratch_project
  @moduletag timeout: 900_000

  @packages Path.expand("../../..", __DIR__)
  @step_alias Path.expand("../../priv/mix/step_alias.exs", __DIR__)
  @env [
    {"MIX_ENV", "test"},
    {"MIX_DEPS_PATH", nil},
    {"MIX_BUILD_PATH", nil},
    {"MIX_BUILD_ROOT", nil},
    {"GATEHOUSE_ACTOR", "agent"}
  ]

  setup_all do
    dir = Path.join(System.tmp_dir!(), "gatehouse-task-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(dir) end)
    File.mkdir_p!(Path.join(dir, "lib"))
    File.mkdir_p!(Path.join(dir, "openspec/changes/demo"))
    File.write!(Path.join(dir, "lib/a.ex"), "defmodule A do\n  def go, do: 1\nend\n")
    File.write!(Path.join(dir, "openspec/changes/demo/tasks.md"), "## 1. A\n\n- [ ] 1.1 Do a\n")

    File.write!(Path.join(dir, "mix.exs"), """
    Code.require_file(#{inspect(@step_alias)})

    defmodule Scratch.MixProject do
      use Mix.Project

      def project do
        [
          app: :scratch,
          version: "0.1.0",
          elixir: "~> 1.18",
          deps: [{:gatehouse_openspec, path: #{inspect(Path.join(@packages, "gatehouse_openspec"))}}],
          aliases: Gatehouse.StepAlias.aliases()
        ]
      end
    end
    """)

    {_, 0} =
      System.cmd("mix", ["deps.get"],
        cd: dir,
        env: Gatehouse.Tests.ChildEnv.env(@env),
        stderr_to_stdout: true
      )

    {_, 0} = System.cmd("git", ["init", "-q", dir], stderr_to_stdout: true)
    {_, _, 0} = task(dir)
    %{dir: dir}
  end

  @tag scenario: "testing/FR-12193/S1"
  test "a task check on a built checkout compiles nothing", %{dir: dir} do
    File.write!(Path.join(dir, "lib/a.ex"), "defmodule A do\n  def go, do: 2\nend\n")
    before = mtimes(dir)

    {stdout, stderr, status} = task(dir)

    assert status == 0, stdout <> stderr
    assert stdout =~ "task 1.1 (open, line 3 of openspec/changes/demo/tasks.md): Do a"
    assert mtimes(dir) == before
    refute stderr =~ "Compiling"
  end

  defp task(dir) do
    err = Path.join(dir, "stderr")

    {stdout, status} =
      System.cmd("sh", ["-c", "mix gatehouse.openspec.task demo 1.1 2>#{err}"],
        cd: dir,
        env: @env
      )

    {stdout, File.read!(err), status}
  end

  defp mtimes(dir) do
    for path <- Path.wildcard(Path.join(dir, "_build/**"), match_dot: true),
        File.regular?(path),
        into: %{},
        do: {path, File.stat!(path).mtime}
  end
end
