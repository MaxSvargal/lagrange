defmodule Gatehouse.HotfixLandTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture, HotfixLand}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @defaults %{remote: nil, tests: [], skip_tests: true, dry_run: false}

  describe "parse/1" do
    @tag scenario: "landing/FR-008/S2"
    test "no flags lands with the default remote and runs no test" do
      assert HotfixLand.parse([]) == {:ok, @defaults}
    end

    @tag scenario: "landing/FR-008/S2"
    test "--run-tests runs the tests the diff reaches" do
      assert HotfixLand.parse(~w(--run-tests)) == {:ok, %{@defaults | skip_tests: false}}
    end

    test "flags name the remote, the added tests and the dry run" do
      argv = ~w(--remote server --tests test/a_test.exs,test/b_test.exs --dry-run)

      assert HotfixLand.parse(argv) ==
               {:ok,
                %{
                  @defaults
                  | remote: "server",
                    tests: ["test/a_test.exs", "test/b_test.exs"],
                    skip_tests: false,
                    dry_run: true
                }}
    end

    test "--skip-tests with --tests, an unknown flag or an argument is a usage error" do
      for argv <- [
            ~w(--skip-tests --tests test/a_test.exs),
            ~w(--skip-tests --run-tests),
            ~w(--force),
            ~w(main)
          ] do
        assert {:error, "usage: " <> _} = usage(HotfixLand.parse(argv)), inspect(argv)
      end
    end
  end

  describe "plan/1" do
    @tag scenario: "landing/FR-008/S2"
    test "a landing that runs tests runs every step in order, the tree check before the push" do
      assert HotfixLand.plan(%{@defaults | skip_tests: false}) ==
               ~w(clean fetch merge guards regenerate compile ash_sections static tests rehearse refetch tree_check push)a
    end

    test "skipped tests drop the tests step and --dry-run the push" do
      assert HotfixLand.plan(%{@defaults | dry_run: true}) ==
               ~w(clean fetch merge guards regenerate compile ash_sections static rehearse refetch tree_check)a
    end
  end

  describe "default_remote/1" do
    test "ops/host.exs's deploy_remote, else the remote main tracks, else origin", %{
      tmp_dir: dir
    } do
      GitFixture.repo!(dir, %{"a.txt" => "a\n"})
      assert HotfixLand.default_remote(dir) == "origin"

      GitFixture.git!(dir, ["config", "branch.main.remote", "ci"])
      assert HotfixLand.default_remote(dir) == "ci"

      GitFixture.put!(dir, "ops/host.exs", ~s(%{release: "shop", deploy_remote: "server"}\n))
      assert HotfixLand.default_remote(dir) == "server"
    end
  end

  describe "landing" do
    setup %{tmp_dir: dir} do
      seed = Path.join(dir, "seed")
      File.mkdir_p!(seed)
      GitFixture.repo!(seed, %{"a.txt" => "a\n", "b.txt" => "b\n", "packages/p/mix.exs" => "p\n"})

      remote = Path.join(dir, "remote.git")
      GitFixture.git!(dir, ["clone", "-q", "--bare", seed, remote])
      work = clone!(dir, remote, "work")
      other = clone!(dir, remote, "other")
      GitFixture.git!(work, ["checkout", "-q", "-b", "hotfix/x"])

      {:ok, remote: remote, work: work, other: other}
    end

    test "a hotfix merges the moved main, pushes fast-forward and names the range", ctx do
      fix!(ctx.work, "a.txt", "a, fixed\n")
      old = move!(ctx.other, "b.txt", "b, theirs\n")

      assert {:ok, lines} = land(ctx.work)

      new = GitFixture.git!(ctx.remote, ["rev-parse", "main"]) |> String.trim()
      assert new == GitFixture.git!(ctx.work, ["rev-parse", "HEAD"]) |> String.trim()
      assert HotfixLand.fast_forward?(ctx.work, old)
      assert List.last(lines) == "landed #{String.slice(old, 0, 10)}..#{String.slice(new, 0, 10)}"
      assert Enum.any?(lines, &(&1 =~ "merge: origin/main merged"))
      assert Enum.any?(lines, &(&1 =~ "rehearse: no lagrange.loop task"))
    end

    test "a conflict aborts the merge, names the files and pushes nothing", ctx do
      fix!(ctx.work, "a.txt", "a, mine\n")
      head = GitFixture.git!(ctx.work, ["rev-parse", "HEAD"])
      landed = move!(ctx.other, "a.txt", "a, theirs\n")

      assert {{:error, 9}, lines} = land(ctx.work)

      assert "merge: origin/main conflicts in a.txt; merge aborted" in lines
      assert GitFixture.git!(ctx.work, ["rev-parse", "HEAD"]) == head
      assert GitFixture.git!(ctx.work, ["status", "--porcelain"]) == ""
      assert GitFixture.git!(ctx.remote, ["rev-parse", "main"]) |> String.trim() == landed
    end

    @tag scenario: "landing/FR-005/S1"
    test "a conflict that only appends on both sides lands as their union", ctx do
      fix!(ctx.work, "b.txt", "b\nmine\n")
      move!(ctx.other, "b.txt", "b\ntheirs\n")

      assert {:ok, lines} = land(ctx.work)

      assert Enum.any?(lines, &(&1 =~ "merge: origin/main merged, b.txt by union"))
      assert GitFixture.git!(ctx.remote, ["show", "main:b.txt"]) == "b\nmine\ntheirs\n"
    end

    test "a dirty tree or main lands nothing; untracked build dirs do not count", ctx do
      fix!(ctx.work, "a.txt", "a, fixed\n")
      GitFixture.put!(ctx.work, "packages/p/_build/x", "")
      GitFixture.put!(ctx.work, "b.txt", "b, unsaved\n")
      assert {{:error, 3}, [line, " M b.txt"]} = land(ctx.work)
      assert line =~ "uncommitted work"

      GitFixture.git!(ctx.work, ["checkout", "-q", "--", "b.txt"])
      GitFixture.git!(ctx.work, ["checkout", "-q", "main"])
      assert {{:error, 3}, ["clean: HEAD is main; check out the hotfix branch"]} = land(ctx.work)
    end

    test "a dry run checks the fast-forward and pushes nothing", ctx do
      fix!(ctx.work, "a.txt", "a, fixed\n")
      before = GitFixture.git!(ctx.remote, ["rev-parse", "main"])

      assert {:ok, lines} = land(ctx.work, ["--dry-run"])

      assert Enum.any?(lines, &(&1 =~ "fast-forward: HEAD holds origin/main"))
      assert List.last(lines) =~ "would land on origin/main; nothing pushed"
      assert GitFixture.git!(ctx.remote, ["rev-parse", "main"]) == before
    end

    @tag scenario: "gates/FR-1992/S1"
    test "a merged tree that does not parse lands nothing, --skip-tests too", ctx do
      fix!(ctx.work, "test/fixture.exs", "for x <- [1], do: %{}, x\n)\n")
      before = GitFixture.git!(ctx.remote, ["rev-parse", "main"])

      assert {{:error, 16}, lines} = land(ctx.work)

      assert "static: red on the merged tree" in lines
      assert Enum.any?(lines, &(&1 =~ "test/fixture.exs: line "))
      assert GitFixture.git!(ctx.remote, ["rev-parse", "main"]) == before
    end

    test "HEAD that lacks the remote main is no fast-forward", ctx do
      fix!(ctx.work, "a.txt", "a, fixed\n")
      moved = move!(ctx.other, "b.txt", "b, theirs\n")
      GitFixture.git!(ctx.work, ["fetch", "-q", "origin"])

      refute HotfixLand.fast_forward?(ctx.work, moved)
      assert HotfixLand.fast_forward?(ctx.work, "HEAD~1")
    end
  end

  defp usage({:error, message}), do: {:error, message |> String.split("\n") |> List.last()}
  defp usage(other), do: other

  defp clone!(dir, remote, name) do
    path = Path.join(dir, name)
    GitFixture.git!(dir, ["clone", "-q", remote, path])
    GitFixture.git!(path, ["config", "user.name", "t"])
    GitFixture.git!(path, ["config", "user.email", "t@t"])
    path
  end

  defp fix!(work, file, body) do
    GitFixture.put!(work, file, body)
    GitFixture.commit!(work, "fix #{file}")
  end

  defp move!(other, file, body) do
    fix!(other, file, body)
    GitFixture.git!(other, ["push", "-q", "origin", "HEAD:main"])
    GitFixture.git!(other, ["rev-parse", "HEAD"]) |> String.trim()
  end

  defp land(work, argv \\ []) do
    {:ok, opts} = HotfixLand.parse(["--skip-tests" | argv])
    result = Config.with_scoped(:mix, "true", fn -> HotfixLand.run(work, opts) end)
    {result, lines()}
  end

  defp lines do
    receive do
      {:mix_shell, :info, [line]} -> String.split(line, "\n") ++ lines()
    after
      0 -> []
    end
  end
end
