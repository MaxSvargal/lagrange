defmodule Gatehouse.OpenSpec.WarmCurrentSourceTest do
  # protects: lanes started at once copy one current build, a wait on the sibling build lock ends at its bound naming the holder (testing/FR-9177), and no account's own build root is cloned (testing/FR-9178)
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.OpenSpec.{LaneNew, Warm}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A main checkout whose test build of `app` lost its `compile.elixir_scm`, as
  # `Gatehouse.StaleDependents` leaves a stale dependent, a worktree `wt` of it, and a `mix`
  # stub running `script` and logging "$MIX_ENV $* in $PWD".
  defp repo(dir, script) do
    main = Path.join(dir, "main")

    for {path, text} <- [
          {"mix.lock", "%{}\n"},
          {"mix.exs", ""},
          {"deps/app/lib/app.ex", ""},
          {"_build/test/lib/app/ebin/app.app", "app"},
          {"_build/test/lib/app/.mix/compile.elixir", "manifest"}
        ],
        do: put(Path.join(main, path), text)

    for args <-
          [~w(init -q -b main), ~w(config user.email t@example.com), ~w(config user.name t)] ++
            [~w(config commit.gpgsign false), ~w(add mix.lock mix.exs)] ++
            [~w(commit -q -m init), ["worktree", "add", "-q", "-b", "lane/x", "../wt"]],
        do: {_, 0} = System.cmd("git", ["-C", main | args], stderr_to_stdout: true)

    mix = Path.join(dir, "bin/mix")
    File.mkdir_p!(Path.dirname(mix))
    File.write!(mix, "#!/bin/sh\necho \"$MIX_ENV $* in $PWD\" >>\"#{dir}/mix.log\"\n" <> script)
    File.chmod!(mix, 0o755)
    %{main: main, wt: Path.join(dir, "wt"), mix: mix, log: Path.join(dir, "mix.log")}
  end

  defp put(path, text) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
  end

  @scm "_build/test/lib/app/.mix/compile.elixir_scm"

  @tag scenario: "testing/FR-9177/S1"
  test "a stale sibling build is brought current there once, and the lane copies it current",
       %{tmp_dir: dir} do
    r = repo(dir, "mkdir -p #{Path.dirname(@scm)} && echo scm >#{@scm}\n")
    assert Warm.outdated(r.main) == ["app"]

    assert {:ok, %{copied: true}} = Warm.warm(r.wt, from: r.main, mix: r.mix)

    assert File.read!(r.log) == "test deps.loadpaths in #{r.main}\n"
    assert File.read!(Path.join(r.wt, @scm)) == "scm\n"
    assert Warm.outdated(r.main) == []

    assert {:ok, %{copied: false}} = Warm.warm(r.wt, from: r.main, mix: r.mix)
    assert File.read!(r.log) == "test deps.loadpaths in #{r.main}\n"
  end

  # 178 on 2026-12-15: six lanes made at once each copied a sibling build with 12 of 152 manifests,
  # and each spent 25 minutes or more compiling every dependency again, one behind another.
  @tag scenario: "testing/FR-9177/S2"
  @tag timeout: 30_000
  test "a wait on the sibling build lock ends at the bound, names the holder, and the lane is seeded",
       %{tmp_dir: dir} do
    r =
      repo(dir, """
      echo "Waiting for lock on the build directory (held by process 4242)"
      exec sleep 600
      """)

    {elapsed, stderr} =
      :timer.tc(fn ->
        capture_io(:stderr, fn ->
          assert {:ok, %{copied: true}} =
                   Warm.warm(r.wt, from: r.main, mix: r.mix, hang_ms: 1_000)
        end)
      end)

    assert div(elapsed, 1000) < 20_000
    assert stderr =~ "held by process 4242"
    assert stderr =~ "not brought current"
    assert File.read!(Path.join(r.wt, "_build/test/lib/app/ebin/app.app")) == "app"
  end

  # rs190b on 178 on 2026-12-15: the lane got the runner's `_build/as-dev2bel`, files of the gate
  # account, and every mix call of the coder `dev2bel` failed "not owner".
  @tag scenario: "testing/FR-9178/S1"
  test "a clone of the build leaves out each account's own build root", %{tmp_dir: dir} do
    root = Path.join(dir, "root")
    to = Path.join(dir, "lane")

    for path <-
          ~w(_build/test/lib/app/ebin/app.app _build/as-dev2bel/test/lib/app/ebin/app.app) ++
            ~w(_build/gatehouse_prepared deps/app/mix.exs),
        do: put(Path.join(root, path), "x")

    File.mkdir_p!(to)

    assert LaneNew.clone_in(root, to) == :ok
    assert File.ls!(Path.join(to, "_build")) |> Enum.sort() == ["gatehouse_prepared", "test"]
    assert File.regular?(Path.join(to, "_build/test/lib/app/ebin/app.app"))
    assert File.regular?(Path.join(to, "deps/app/mix.exs"))
  end
end
