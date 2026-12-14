defmodule Gatehouse.OpenSpec.LaneNewReuseBuildTest do
  # protects: a lane made from a built checkout compiles nothing again, in the session hook's githooks step or after it (testing/FR-9176)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.LaneNew

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mix_env Enum.map(
             ~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS),
             &{&1, nil}
           ) ++ [{"MIX_ENV", "test"}]

  defp project(root, app, body, deps \\ "[]") do
    module = app |> to_string() |> Macro.camelize()

    put(root, "mix.exs", """
    defmodule #{module}.MixProject do
      use Mix.Project
      def project, do: [app: :#{app}, version: "0.1.0", deps: #{deps}]
    end
    """)

    put(root, "lib/#{app}.ex", body)
  end

  # A product built in test whose dependency `hooks`, a path under `deps/` as a kit's packages
  # are, holds the `gatehouse.githooks` the session hook runs.
  defp checkout(dir) do
    main = Path.join(dir, "repo")
    config(main, [])
    put(main, "mix.lock", "%{}\n")
    put(main, ".gitignore", "/_build/\n/deps/\n")

    project(
      main,
      :prod,
      "defmodule Prod do\n  def hi, do: Hooks.hi()\nend\n",
      ~s|[{:hooks, path: "deps/hooks"}]|
    )

    git_init(main)
    commit(main, "init")

    project(Path.join(main, "deps/hooks"), :hooks, """
    defmodule Hooks do
      def hi, do: :hi
    end

    defmodule Mix.Tasks.Gatehouse.Githooks do
      use Mix.Task
      def run(_args), do: :ok
    end
    """)

    assert {out, 0} = mix(main, ["compile"])
    assert out =~ "Compiling"
    hour_ago = System.os_time(:second) - 3600
    for beam <- Map.keys(beams(main)), do: File.touch!(Path.join(main, beam), hour_ago)
    main
  end

  defp mix(cd, args) do
    System.cmd("mix", args,
      cd: cd,
      env: Gatehouse.Tests.ChildEnv.env(@mix_env),
      stderr_to_stdout: true
    )
  end

  defp beams(dir, app \\ "*") do
    for path <- Path.wildcard(Path.join(dir, "_build/test/lib/#{app}/ebin/*.beam")),
        into: %{},
        do: {Path.relative_to(path, dir), File.stat!(path).mtime}
  end

  @tag scenario: "testing/FR-9176/S1"
  test "the lane reuses the build of deps/ and compiles the checkout's own code", %{tmp_dir: dir} do
    main = checkout(dir)
    wt = Path.join(dir, "wt/one")

    assert {:ok, ^wt} = LaneNew.create(main, "one", base: "local", dir: wt, no_ready: true)
    assert beams(wt) == beams(main)
    assert {_out, 0} = mix(wt, ["compile"])
    assert beams(wt, "hooks") == beams(main, "hooks")
    assert beams(wt, "prod") != beams(main, "prod")
  end
end
