# protects: landing/FR-009 - a batch of lane branches reaches main through one command, and main is formatted and fresh after it.
# Plain ExUnit: each case lands real branches of a bare remote; `mix format` is the real one, the other steps' `mix` is a stub.
defmodule Gatehouse.HotfixLandBatchTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture, HotfixLand}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)

    GitFixture.repo!(seed, %{
      "mix.exs" => """
      defmodule BatchFixture.MixProject do
        use Mix.Project
        def project, do: [app: :batch_fixture, version: "0.1.0"]
      end
      """,
      ".formatter.exs" => "[inputs: [\"lib/**/*.ex\"]]\n",
      ".gitattributes" => "gen.txt merge=regenerate\n",
      ".gatehouse.exs" =>
        ~s([merge_writers: [{"gen.txt", ["write_gen"]}], land: [prove: ["mix", "prepush"]]]\n),
      "gen.txt" => "0\n",
      "lib/a.ex" => "defmodule A do\n  def n, do: 0\nend\n"
    })

    remote = Path.join(dir, "remote.git")
    GitFixture.git!(dir, ["clone", "-q", "--bare", seed, remote])

    # Every call is logged; `format` runs, `write_gen` writes what the merged tree holds.
    mix = Path.join(dir, "mix")

    File.write!(mix, """
    #!/bin/sh
    echo "$*" >> #{dir}/calls
    case "$1" in
      format) exec #{System.find_executable("mix")} format ;;
      write_gen) ls lib > gen.txt ;;
      compile) [ -x #{dir}/on_compile ] && #{dir}/on_compile; exit 0 ;;
      gatehouse.heavy) echo run-7 ;;
    esac
    """)

    File.chmod!(mix, 0o755)
    {:ok, remote: remote, mix: mix, clone: clone!(dir, remote, "clone")}
  end

  @tag scenario: "landing/FR-009/S1"
  test "two of three branches land formatted and fresh, the conflicting one is named", ctx do
    lane!(ctx, "lane/one", %{
      "lib/a.ex" => "defmodule A do\n  def n, do: 1\nend\n",
      "gen.txt" => "1\n"
    })

    lane!(ctx, "lane/two", %{"lib/a.ex" => "defmodule A do\n  def n, do: 2\nend\n"})

    three =
      lane!(ctx, "lane/three", %{"lib/b.ex" => "defmodule   B do\nend\n", "gen.txt" => "3\n"})

    assert {{:error, 9}, lines} = land(ctx, ~w(lane/one lane/two lane/three))

    assert "MERGED lane/one" in lines
    assert "CONFLICT lane/two: lib/a.ex" in lines
    assert "MERGED lane/three" in lines
    assert Enum.any?(lines, &(&1 =~ ~r/^landed \w+\.\.\w+ lane\/one lane\/three$/))
    assert "prove: queued mix prepush, not waited on: run-7" in lines

    assert show(ctx, "lib/a.ex") =~ "def n, do: 1"
    assert show(ctx, "lib/b.ex") == "defmodule B do\nend\n"
    assert show(ctx, "gen.txt") == "a.ex\nb.ex\n"
    # A lane's own commit stays in main, so its lane counts as landed.
    assert GitFixture.git!(ctx.remote, ["branch", "--contains", three]) =~ "main"

    head = GitFixture.git!(ctx.remote, ["rev-parse", "main"]) |> String.trim()
    assert calls(ctx) |> List.last() =~ "gatehouse.heavy enqueue --branch main --sha #{head}"

    assert {:ok, lines} = land(ctx, ~w(lane/one lane/three))
    assert ["HELD lane/one", "HELD lane/three", "batch: nothing to land"] = Enum.take(lines, -3)
  end

  @tag scenario: "landing/FR-009/S2"
  test "a main that moves while the batch is proved is merged and proved again", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    # The lane's tip is a merge of its own that left a stale generated file.
    lane = Path.join(ctx.tmp_dir, "one")
    GitFixture.git!(lane, ["checkout", "-q", "-b", "side", "HEAD~1"])
    GitFixture.put!(lane, "gen.txt", "1\n")
    GitFixture.commit!(lane, "side")
    GitFixture.git!(lane, ["checkout", "-q", "lane/one"])
    GitFixture.git!(lane, ["merge", "-q", "--no-ff", "--no-edit", "side"])
    GitFixture.git!(lane, ["push", "-q", "origin", "lane/one"])
    tip = GitFixture.git!(lane, ["rev-parse", "HEAD"]) |> String.trim()

    other = clone!(ctx.tmp_dir, ctx.remote, "other")
    GitFixture.put!(other, "moved.txt", "moved\n")
    GitFixture.commit!(other, "move main")

    hook = Path.join(ctx.tmp_dir, "on_compile")
    File.write!(hook, "#!/bin/sh\nrm #{hook}\ngit -C #{other} push -q origin HEAD:main\n")
    File.chmod!(hook, 0o755)

    assert {:ok, lines} = land(ctx, ~w(lane/one))

    assert Enum.any?(lines, &(&1 =~ ~r/^NOT-FF: origin\/main moved to \w+.*; merging it$/))
    assert show(ctx, "moved.txt") == "moved\n"
    assert show(ctx, "lib/b.ex") =~ "defmodule B"
    assert show(ctx, "gen.txt") == "a.ex\nb.ex\n"
    assert GitFixture.git!(ctx.remote, ["branch", "--contains", tip]) =~ "main"
    assert Enum.count(calls(ctx), &(&1 =~ "compile")) == 2
  end

  @tag scenario: "landing/FR-009/S3"
  test "a red pushes nothing, and so does an unknown branch or a second batch", ctx do
    lane!(ctx, "lane/one", %{"lib/b.ex" => "defmodule B do\nend\n"})
    before = GitFixture.git!(ctx.remote, ["rev-parse", "main"])

    assert {{:error, 9}, lines} = land(ctx, ~w(lane/one lane/gone))
    assert "batch: no such branch: lane/gone" in lines

    lock = Path.join(ctx.clone, ".git/gatehouse/landing.lock")
    File.mkdir_p!(Path.dirname(lock))
    File.write!(lock, System.pid())
    assert {{:error, 4}, [line]} = land(ctx, ~w(lane/one))
    assert line =~ "another landing holds"
    File.rm!(lock)

    File.write!(Path.join(ctx.tmp_dir, "on_compile"), "#!/bin/sh\necho boom; exit 1\n")
    File.chmod!(Path.join(ctx.tmp_dir, "on_compile"), 0o755)
    File.write!(ctx.mix, String.replace(File.read!(ctx.mix), "; exit 0 ;;", "; exit $? ;;"))
    assert {{:error, 10}, lines} = land(ctx, ~w(lane/one))
    assert ["compile: red", "boom"] = Enum.take(lines, -2)

    assert GitFixture.git!(ctx.remote, ["rev-parse", "main"]) == before
    refute Enum.any?(calls(ctx), &(&1 =~ "gatehouse.heavy"))
  end

  defp lane!(ctx, branch, files) do
    name = Path.basename(branch)
    lane = clone!(ctx.tmp_dir, ctx.remote, name)
    GitFixture.git!(lane, ["checkout", "-q", "-b", branch])
    for {rel, body} <- files, do: GitFixture.put!(lane, rel, body)
    GitFixture.commit!(lane, name)
    GitFixture.git!(lane, ["push", "-q", "origin", branch])
    GitFixture.git!(lane, ["rev-parse", "HEAD"]) |> String.trim()
  end

  defp clone!(dir, remote, name) do
    path = Path.join(dir, name)
    GitFixture.git!(dir, ["clone", "-q", remote, path])
    GitFixture.git!(path, ["config", "user.name", "t"])
    GitFixture.git!(path, ["config", "user.email", "t@t"])
    path
  end

  defp show(ctx, path), do: GitFixture.git!(ctx.remote, ["show", "main:" <> path])

  defp calls(ctx),
    do: ctx.tmp_dir |> Path.join("calls") |> File.read!() |> String.split("\n", trim: true)

  defp land(ctx, argv) do
    {:ok, opts} = HotfixLand.parse(argv)
    result = Config.with_scoped(:mix, ctx.mix, fn -> HotfixLand.run(ctx.clone, opts) end)
    {result, Gatehouse.LockFixture.lines() |> Enum.flat_map(&String.split(&1, "\n"))}
  end
end
