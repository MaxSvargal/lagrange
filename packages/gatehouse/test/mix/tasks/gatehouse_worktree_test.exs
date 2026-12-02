defmodule Mix.Tasks.Gatehouse.WorktreeTest do
  @moduledoc "A new worktree gets its own deps at its branch's lock (`testing/FR-1024`)."
  # The fake `mix` is found on PATH, which is one per VM.
  use ExUnit.Case, async: false

  alias Gatehouse.{GitFixture, Worktrees}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp lock(version),
    do: ~s(%{"ash_sql": {:hex, :ash_sql, "#{version}", "abc", [:mix], [], "hexpm", "def"}}\n)

  setup %{tmp_dir: tmp} do
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    mkdir -p deps/ash_sql
    sed -n 's/.*:ash_sql, "\\([^"]*\\)".*/\\1/p' mix.lock > deps/ash_sql/version
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    path = System.get_env("PATH")
    System.put_env("PATH", bin <> ":" <> path)
    on_exit(fn -> System.put_env("PATH", path) end)

    main = Path.join(tmp, "main")
    File.mkdir_p!(main)
    GitFixture.repo!(main, %{".gitignore" => "/deps\n/_build\n", "mix.lock" => lock("0.3.0")})
    GitFixture.git!(main, ["checkout", "-q", "-b", "newer"])
    GitFixture.put!(main, "mix.lock", lock("0.3.1"))
    GitFixture.commit!(main, "move ash_sql")
    GitFixture.git!(main, ["checkout", "-q", "main"])

    GitFixture.put!(main, "deps/ash_sql/version", "0.3.0\n")
    GitFixture.put!(main, "_build/test/lib/ash_sql/ebin/ash_sql.app", "{}\n")
    %{main: main, worktree: Path.join(tmp, "wt")}
  end

  @tag subject: "testing/FR-1024/S3"
  test "the new worktree holds the branch's ash_sql and the main checkout keeps its own", %{
    main: main,
    worktree: worktree
  } do
    held = Path.join(main, "deps/ash_sql/version")
    before = File.stat!(held, time: :posix)

    assert :ok = Worktrees.Add.run(main, worktree, "newer", fn _ -> :ok end)

    assert File.read!(Path.join(worktree, "deps/ash_sql/version")) == "0.3.1\n"
    assert File.regular?(Path.join(worktree, "_build/test/lib/ash_sql/ebin/ash_sql.app"))
    assert File.read!(held) == "0.3.0\n"
    assert File.stat!(held, time: :posix).mtime == before.mtime
    refute File.read_link(Path.join(worktree, "deps")) |> elem(0) == :ok

    assert GitFixture.git!(worktree, ["branch", "--show-current"]) |> String.trim() == "newer"
  end

  test "a rerun on the worktree runs deps.get again and keeps the worktree", %{
    main: main,
    worktree: worktree
  } do
    assert :ok = Worktrees.Add.run(main, worktree, "newer", fn _ -> :ok end)
    File.write!(Path.join(worktree, "deps/ash_sql/version"), "stale\n")

    assert :ok = Worktrees.Add.run(main, worktree, "newer", fn _ -> :ok end)
    assert File.read!(Path.join(worktree, "deps/ash_sql/version")) == "0.3.1\n"
  end
end
