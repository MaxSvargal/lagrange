defmodule Gatehouse.Bookkeeping.AtBaseTest do
  # protects: deployment/FR-9361 - an account exports a base tree once, whichever checkout or run asks, with no archive file left
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  # Logs each export and holds it a second, so two runs meet in it.
  @git """
  #!/bin/sh
  case " $* " in *" archive "*) echo export >> "$EXPORTS"; sleep 1 ;; esac
  exec "$REAL_GIT" "$@"
  """

  defp git(root, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | args],
        cd: root,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  defp setup_host(dir) do
    for sub <- ~w(repo/app bin tmp), do: File.mkdir_p!(Path.join(dir, sub))
    File.write!(Path.join(dir, "bin/git"), @git)
    File.chmod!(Path.join(dir, "bin/git"), 0o755)

    repo = Path.join(dir, "repo")
    File.write!(Path.join(repo, "app/a.txt"), "base\n")
    for args <- [~w(init -q -b main), ~w(add -A), ~w(commit -q -m base)], do: git(repo, args)
    repo
  end

  defp worktree(dir, name) do
    path = Path.join(dir, name)
    git(Path.join(dir, "repo"), ["worktree", "add", "-q", "-b", name, path, "main"])
    git(path, ["commit", "-q", "--allow-empty", "-m", name])
    path
  end

  # The answer of a run of its own: another VM, as another seat's gate is.
  defp ask(dir, root, extra \\ []) do
    code =
      "{:ok, dir} = Gatehouse.Bookkeeping.AtBase.tree(#{inspect(root)}); IO.puts(\"tree \" <> dir)"

    paths =
      Enum.flat_map(
        Path.wildcard(Path.join(Mix.Project.build_path(), "lib/*/ebin")),
        &["-pa", &1]
      )

    {out, status} =
      System.cmd(
        "elixir",
        paths ++ ["-e", "{:ok, _} = Application.ensure_all_started(:mix); " <> code],
        stderr_to_stdout: true,
        env:
          Gatehouse.Tests.ChildEnv.env(
            extra ++
              [
                {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
                {"REAL_GIT", System.find_executable("git")},
                {"EXPORTS", Path.join(dir, "exports")},
                {"TMPDIR", Path.join(dir, "tmp")},
                {"GATEHOUSE_BASE", "main"}
              ]
          )
      )

    assert status == 0, out
    [_, tree] = Regex.run(~r/^tree (.*)$/m, out)
    tree
  end

  defp exports(dir),
    do: dir |> Path.join("exports") |> File.read!() |> String.split("\n", trim: true)

  @tag scenario: "deployment/FR-9361/S1"
  test "two checkouts at one base export it once and leave no archive", %{tmp_dir: dir} do
    setup_host(dir)
    [a, b] = for name <- ~w(a b), do: worktree(dir, name)

    [one, two] =
      [a, b] |> Enum.map(&Task.async(fn -> ask(dir, &1) end)) |> Task.await_many(60_000)

    assert one == two
    assert ask(dir, a) == one
    assert File.read!(Path.join(one, "app/a.txt")) == "base\n"
    assert exports(dir) == ["export"]
    assert dir |> Path.join("tmp/gatehouse-base-*") |> Path.wildcard() == [one]
  end

  test "a project below the checkout's top gets its own tree at its root", %{tmp_dir: dir} do
    setup_host(dir)
    tree = ask(dir, Path.join(worktree(dir, "a"), "app"))
    assert File.read!(Path.join(tree, "a.txt")) == "base\n"
  end

  test "a base that forks from its upstream is made afresh per run and exported once", %{
    tmp_dir: dir
  } do
    repo = setup_host(dir)
    lane = worktree(dir, "a")
    git(repo, ~w(switch -q -c up main))
    File.write!(Path.join(repo, "app/up.txt"), "up\n")
    git(repo, ~w(add -A))
    git(repo, ~w(commit -q -m up))
    git(repo, ~w(switch -q main))
    File.write!(Path.join(repo, "app/local.txt"), "local\n")
    git(repo, ~w(add -A))
    git(repo, ~w(commit -q -m local))
    git(repo, ~w(branch -q --set-upstream-to=up main))
    git(lane, ~w(merge -q -m both main up))

    [one, two] =
      for day <- 1..2, do: ask(dir, lane, [{"GIT_COMMITTER_DATE", "2026-12-0#{day}T00:00:00Z"}])

    assert one == two
    assert exports(dir) == ["export"]
  end
end
