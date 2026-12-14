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

  # A product built in test whose path dependency `hooks` holds the `gatehouse.githooks`
  # the session hook runs, as a product's gatehouse dependency does.
  defp checkout(dir) do
    main = Path.join(dir, "repo")
    config(main, [])
    put(main, "mix.lock", "%{}\n")
    put(main, ".gitignore", "/_build/\n/deps/\n")

    project(
      main,
      :prod,
      "defmodule Prod do\n  def hi, do: Hooks.hi()\nend\n",
      ~s|[{:hooks, path: "packages/hooks"}]|
    )

    project(Path.join(main, "packages/hooks"), :hooks, """
    defmodule Hooks do
      def hi, do: :hi
    end

    defmodule Mix.Tasks.Gatehouse.Githooks do
      use Mix.Task
      def run(_args), do: :ok
    end
    """)

    git_init(main)
    commit(main, "init")
    File.mkdir_p!(Path.join(main, "deps"))
    assert {out, 0} = mix(main, ["compile"])
    assert out =~ "Compiling"
    hour_ago = System.os_time(:second) - 3600
    for beam <- Map.keys(beams(main)), do: File.touch!(Path.join(main, beam), hour_ago)
    main
  end

  defp mix(cd, args), do: System.cmd("mix", args, cd: cd, env: @mix_env, stderr_to_stdout: true)

  defp beams(dir) do
    for path <- Path.wildcard(Path.join(dir, "_build/test/lib/*/ebin/*.beam")),
        into: %{},
        do: {Path.relative_to(path, dir), File.stat!(path).mtime}
  end

  @tag scenario: "testing/FR-9176/S1"
  test "the hook's githooks step and a compile in the new lane compile nothing", %{tmp_dir: dir} do
    main = checkout(dir)
    wt = Path.join(dir, "wt/one")

    assert {:ok, ^wt} = LaneNew.create(main, "one", base: "local", dir: wt, no_ready: true)
    assert beams(wt) == beams(main)
    assert {out, 0} = mix(wt, ["compile"])
    refute out =~ "Compiling"
  end
end
