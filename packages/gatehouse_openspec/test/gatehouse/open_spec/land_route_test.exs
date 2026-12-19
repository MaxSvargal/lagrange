# protects: coding-loop/FR-10391 the land queue runs the landing checks under its own env, coding-loop/FR-10392 a red the base has refuses nothing, coding-loop/FR-10394 a failed entry stops no entry behind it, coding-loop/FR-10395 one lander takes a stale lock and a crash between swap and log lands nothing twice
defmodule Gatehouse.OpenSpec.LandRouteTest do
  use ExUnit.Case, async: false

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land
  alias Gatehouse.OpenSpec.Land.{Lock, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @project """
  defmodule P.MixProject do
    use Mix.Project
    def project, do: [app: :p, version: "0.1.0"]
  end
  """

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "mix.exs", @project)
    put(main, ".formatter.exs", "[inputs: [\"lib/*.ex\"]]\n")
    put(main, "lib/old.ex", "defmodule Old do\n  # RED\nend\n")
    git_init(main)
    commit(main, "Start with a red the base has")

    env = Path.join(dir, "env.log")
    mix = Path.join(dir, "bin/mix")
    File.mkdir_p!(Path.dirname(mix))

    File.write!(mix, """
    #!/usr/bin/env bash
    printf '%s|%s\\n' "${MIX_BUILD_ROOT:-}" "${MIX_ENV:-}" >> "#{env}"
    red=$(git grep -l RED -- 'lib/*.ex')
    [ -z "$red" ] && exit 0
    for f in $red; do echo "[W] a red line"; echo "  $f:2:3 #(Mod)"; done
    exit 1
    """)

    File.chmod!(mix, 0o755)
    previous = System.get_env("MIX_BUILD_ROOT")
    System.put_env("MIX_BUILD_ROOT", Path.join(dir, "service/_build"))

    on_exit(fn ->
      if previous,
        do: System.put_env("MIX_BUILD_ROOT", previous),
        else: System.delete_env("MIX_BUILD_ROOT")
    end)

    {:ok, main: main, dir: dir, mix: mix, env: env}
  end

  defp lane(ctx, name, file, body) do
    path = Path.join([ctx.dir, "wt", name])
    git(ctx.main, ["worktree", "add", "-q", "-b", "lane/" <> name, path, "main"])
    put(path, file, body)
    commit(path, "Add " <> file)
    {:ok, _} = Land.enqueue(path, "lane/" <> name, change: name)
    path
  end

  defp run(ctx) do
    Gatehouse.Config.with_scoped(:mix, ctx.mix, fn ->
      Land.run(ctx.main, steps: fn _, _, _ -> :ok end, prune: fn _, _ -> %{freed: 0} end)
    end)
  end

  defp sh(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir)
    String.trim(out)
  end

  @tag scenario: "coding-loop/FR-10392/S1"
  test "a red outside the diff that the base has lands the entry, under the landing's own env",
       ctx do
    lane(ctx, "a", "lib/a.ex", "defmodule A, do: nil\n")

    assert {:ok, [%{"outcome" => "landed", "merge" => m}]} = run(ctx)
    assert sh(ctx.main, ["rev-parse", "main"]) == m

    for line <- ctx.env |> File.read!() |> String.split("\n", trim: true),
        do: assert(line == "|test")
  end

  @tag scenario: "coding-loop/FR-10394/S1"
  test "a red inside the diff fails its entry, the entry behind it lands, and no run retries it",
       ctx do
    lane(ctx, "a", "lib/a.ex", "defmodule A do\n  # RED\nend\n")
    lane(ctx, "b", "b.txt", "b\n")

    assert {:error, [failed, landed]} = run(ctx)
    assert %{"branch" => "lane/a", "outcome" => "failed", "step" => "static"} = failed
    assert failed["finding"] =~ "lib/a.ex"
    refute failed["finding"] =~ "lib/old.ex"
    assert %{"branch" => "lane/b", "outcome" => "landed"} = landed
    assert [%{"branch" => "lane/a"}] = Land.queue(ctx.main)

    assert {:ok, []} = run(ctx)
  end

  @tag scenario: "coding-loop/FR-10395/S2"
  test "an entry re-queued by a crash after its swap is superseded, and main gains no merge",
       ctx do
    a = lane(ctx, "a", "a.txt", "a\n")
    [entry] = Land.queue(ctx.main)
    put(ctx.main, "moved.txt", "moved\n")
    commit(ctx.main, "Move main")

    assert {:ok, [%{"outcome" => "landed", "merge" => m}]} = run(ctx)
    refute sh(a, ["rev-parse", "HEAD"]) == entry["head"]

    Store.put(
      Store.dir(ctx.main),
      Map.take(entry, ["branch", "change", "head", "lane", "queued"])
    )

    assert {:ok, []} = run(ctx)
    assert sh(ctx.main, ["rev-parse", "main"]) == m
    assert Land.queue(ctx.main) == []

    assert %{"outcome" => "superseded", "reason" => "merged"} =
             ctx.main |> Land.status() |> Map.fetch!(:outcomes) |> List.last()
  end

  @tag scenario: "coding-loop/FR-10395/S1"
  test "of many OS processes taking a stale lock at one instant, one holds it", ctx do
    dir = Path.join(ctx.dir, "land")
    File.mkdir_p!(dir)
    File.write!(Lock.path(dir), JSON.encode!(%{"pid" => "999999999", "started" => "never"}))
    ebin = Path.dirname(:code.which(Lock))
    at = System.os_time(:millisecond) + 4_000

    script = """
    [dir, at] = System.argv()
    Process.sleep(max(String.to_integer(at) - System.os_time(:millisecond), 0))

    case Gatehouse.OpenSpec.Land.Lock.take(dir) do
      {:ok, _} -> IO.puts("ok"); Process.sleep(2_000)
      {:busy, _} -> IO.puts("busy")
    end
    """

    results =
      1..12
      |> Task.async_stream(
        fn _ ->
          System.cmd("elixir", ["-pa", ebin, "-e", script, dir, to_string(at)],
            env: Gatehouse.Tests.ChildEnv.env()
          )
        end,
        max_concurrency: 12,
        timeout: 60_000
      )
      |> Enum.map(fn {:ok, {out, 0}} -> String.trim(out) end)

    assert Enum.count(results, &(&1 == "ok")) == 1
  end
end
