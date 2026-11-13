defmodule Ops.LandRehearsalOnceTest do
  @moduledoc """
  `coding-loop/FR-351`: the land rehearses its pending changes through one
  `mix lagrange.loop rehearse` run and commits their records in one commit.
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  # protects: coding-loop/FR-351 the land rehearses every pending change in one turn and one commit

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    stub = Path.join(dir, "bin/mix")
    File.mkdir_p!(Path.dirname(stub))

    # The fake agent: each `lagrange.loop rehearse` run is one start, and a
    # converged turn writes the same record into each named change.
    File.write!(stub, """
    #!/usr/bin/env bash
    printf '%s\\n' "$*" >> "#{dir}/mix.log"
    if [ "$1" = lagrange.loop ] && [ "$2" = rehearse ]; then
      shift 2
      for name in "$@"; do
        mkdir -p "openspec/changes/$name" && echo "tree: fresh" > "openspec/changes/$name/rehearsal.txt"
      done
    fi
    exit 0
    """)

    File.chmod!(stub, 0o755)

    origin = Path.join(dir, "origin.git")
    main = Path.join(dir, "repo")
    git(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git(dir, ["clone", "-q", origin, main])
    put(main, ".gatehouse.exs", "[]\n")
    put(main, "mix.exs", "")
    put(main, ".gitignore", "deps/\n_build/\n")
    commit(main, "init")
    git(main, ["push", "-q", "origin", "main", "main:green"])

    git(main, ["switch", "-q", "-c", "lane/loop", "main"])
    put(main, "packages/lagrange_loop/lib/a.ex", "a")

    for name <- ["x", "y"],
        do: put(main, "openspec/changes/#{name}/rehearsal.txt", "tree: stale\n")

    commit(main, "loop")
    git(main, ["switch", "-q", "main"])

    env = [{"PATH", Path.dirname(stub) <> ":" <> System.get_env("PATH")} | identity()]
    {:ok, main: main, log: Path.join(dir, "mix.log"), opts: [mix: stub, env: env]}
  end

  @tag scenario: "coding-loop/FR-351/S3"
  test "two pending rehearsals take one rehearse run and one commit", ctx do
    assert {{:ok, _push}, _} =
             with_io(fn -> Ops.Land.run(ctx.main, ["lane/loop"], ctx.opts) end)

    wt = Path.join(Path.dirname(ctx.main), "repo-wt/land-loop")

    starts =
      ctx.log
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.filter(&String.starts_with?(&1, "lagrange.loop rehearse"))

    assert starts == ["lagrange.loop rehearse x y"]
    assert String.trim(git(wt, ["status", "--porcelain"])) == ""

    rehearsals =
      wt
      |> git(["log", "--format=%H %s"])
      |> String.split("\n", trim: true)
      |> Enum.filter(&(&1 =~ " Rehearse "))

    assert [line] = rehearsals
    [sha, subject] = String.split(line, " ", parts: 2)
    assert subject == "Rehearse 2 open changes"
    assert git(wt, ["log", "-1", "--format=%b", sha]) =~ ~r/^- x$.*^- y$/ms

    assert git(wt, ["show", "--name-only", "--format=", sha]) ==
             "openspec/changes/x/rehearsal.txt\nopenspec/changes/y/rehearsal.txt\n"

    assert File.read!(Path.join(wt, "openspec/changes/y/rehearsal.txt")) == "tree: fresh\n"
  end

  defp identity do
    for {name, value} <- [
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@example.com"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@example.com"},
          {"GIT_CONFIG_GLOBAL", "/dev/null"}
        ],
        do: {name, value}
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit(root, message) do
    git(root, ["add", "-A"])
    git(root, ["commit", "-q", "-m", message])
  end

  defp git(dir, args) do
    explicit =
      if File.regular?(Path.join(dir, "HEAD")) and File.dir?(Path.join(dir, "objects")),
        do: ["--git-dir=."],
        else: []

    {out, 0} =
      System.cmd("git", ["-C", dir | explicit ++ args], env: identity(), stderr_to_stdout: true)

    out
  end
end
