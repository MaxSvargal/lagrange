defmodule Ops.LandDerivedTest do
  @moduledoc """
  `coding-loop/FR-440`: after the merge and before the prepush is enqueued, a
  batch landing runs the checks a product declares in `derived:`.
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  # protects: coding-loop/FR-440

  alias Ops.Land.Batch

  @moduletag :tmp_dir

  @check ["sh", "check.sh"]
  @fix ["sh", "fix.sh"]
  @section [name: "section", check: @check, fix: @fix, kind: :regenerable, cap_seconds: 20]
  @codegen [name: "codegen", check: @check, fix: @fix, kind: :reviewed, cap_seconds: 20]

  setup %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    root = Path.join(dir, "repo")
    git(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git(dir, ["clone", "-q", origin, root])
    git(root, ["config", "core.hooksPath", dir])
    {:ok, agent} = Agent.start_link(fn -> [] end)
    {:ok, dir: dir, root: root, agent: agent, log: Path.join(dir, "derived.log")}
  end

  # A product whose `gen.txt` is `src.txt` in upper case, and `lane/a`, which
  # changes `src.txt` alone, so the merged tree's `gen.txt` is stale.
  defp product(ctx, config, scripts \\ []) do
    check = ~s(echo check >> "#{ctx.log}"\ntr a-z A-Z < src.txt | cmp -s - gen.txt\n)
    fix = ~s(echo fix >> "#{ctx.log}"\ntr a-z A-Z < src.txt > gen.txt\n)

    commit(ctx.root, "init", %{
      ".gatehouse.exs" => inspect(config, limit: :infinity),
      ".gitignore" => "deps/\n_build/\n",
      "check.sh" => scripts[:check] || check,
      "fix.sh" => scripts[:fix] || fix,
      "src.txt" => "one\n",
      "gen.txt" => "ONE\n"
    })

    git(ctx.root, ["push", "-q", "origin", "main", "main:green"])
    git(ctx.root, ["switch", "-q", "-c", "lane/a"])
    commit(ctx.root, "lane a", %{"src.txt" => "two\n"})
    git(ctx.root, ["switch", "-q", "main"])
  end

  defp land(ctx) do
    enqueue = fn dir, _command, _env ->
      Agent.update(ctx.agent, &[rev(dir, "HEAD") | &1])
      {:ok, "run-1"}
    end

    wait = fn dir, _id, _env ->
      row = "prepush\t#{rev(dir, "HEAD")}\t#{rev(dir, "HEAD^{tree}")}\n"
      File.mkdir_p!(Path.join(dir, "_build"))
      File.write!(Path.join(dir, "_build/prepush.passed"), row, [:append])
      {:ok, 0, "green"}
    end

    opts = [
      batch: "b1",
      env: identity(),
      dir: Path.join(ctx.dir, "land-tree"),
      enqueue: enqueue,
      wait: wait
    ]

    with_io(fn -> Batch.run(ctx.root, ["lane/a"], opts) end)
  end

  defp enqueued(ctx), do: Agent.get(ctx.agent, & &1)
  defp ran(ctx), do: if(File.exists?(ctx.log), do: File.read!(ctx.log), else: "")

  @tag scenario: "coding-loop/FR-440/S1"
  test "a stale regenerable section is fixed in a commit of its own before the enqueue", ctx do
    product(ctx, derived: [@section])

    assert {{:ok, outcome}, _} = land(ctx)

    assert outcome.landed == ["lane/a"]
    assert ran(ctx) == "check\nfix\ncheck\n"
    assert enqueued(ctx) == [outcome.head]
    assert rev(ctx.root, "batch/b1") == outcome.head
    assert git(ctx.root, ["log", "-1", "--format=%s", outcome.head]) == "Regenerate section\n"

    assert git(ctx.root, ["diff", "--name-only", outcome.head <> "^", outcome.head]) ==
             "gen.txt\n"

    assert git(ctx.root, ["show", outcome.head <> ":gen.txt"]) == "TWO\n"
    assert rev(ctx.root, outcome.head <> "^") == rev(ctx.root, "lane/a")
  end

  @tag scenario: "coding-loop/FR-440/S1"
  test "a regenerable check still red after its fix stops the landing", ctx do
    product(ctx, [derived: [@section]], fix: ~s(echo fix >> "#{ctx.log}"\n))

    assert {{:error, message}, _} = land(ctx)

    assert message =~ "section"
    assert message =~ "sh fix.sh"
    assert ran(ctx) == "check\nfix\ncheck\n"
    assert enqueued(ctx) == []
  end

  @tag scenario: "coding-loop/FR-440/S2"
  test "a red reviewed check stops the landing with its fix and lane, fixing nothing", ctx do
    product(ctx, derived: [@codegen])

    assert {{:error, message}, _} = land(ctx)

    assert message =~ "codegen"
    assert message =~ "sh fix.sh"
    assert message =~ "lane/a"
    assert ran(ctx) == "check\n"
    assert enqueued(ctx) == []
    assert rev(Path.join(ctx.dir, "land-tree"), "HEAD") == rev(ctx.root, "lane/a")
  end

  @tag scenario: "coding-loop/FR-440/S3"
  test "a check past its cap is reported unchecked and the prepush is enqueued", ctx do
    slow = Keyword.merge(@codegen, name: "slow", cap_seconds: 1)
    product(ctx, [derived: [slow]], check: "sleep 60\n")

    assert {{:ok, outcome}, _} = land(ctx)

    assert_received {:mix_shell, :info, ["slow: unchecked" <> _]}
    assert outcome.landed == ["lane/a"]
    assert enqueued(ctx) == [outcome.head]
  end

  test "the checks run from the lowest cap up", ctx do
    named = fn name, cap ->
      [
        name: name,
        check: ["sh", "-c", ~s(echo #{name} >> "#{ctx.log}")],
        fix: @fix,
        kind: :reviewed,
        cap_seconds: cap
      ]
    end

    product(ctx, derived: [named.("late", 30), named.("early", 10)])

    assert {{:ok, _outcome}, _} = land(ctx)
    assert ran(ctx) == "early\nlate\n"
  end

  @tag scenario: "coding-loop/FR-440/S4"
  test "a product with no derived: starts no check and lands as before", ctx do
    product(ctx, [])

    assert {{:ok, outcome}, _} = land(ctx)

    assert ran(ctx) == ""
    assert outcome.head == rev(ctx.root, "lane/a")
    assert enqueued(ctx) == [outcome.head]
  end

  defp rev(dir, ref), do: String.trim(git(dir, ["rev-parse", ref]))

  defp commit(root, message, files) do
    for {name, text} <- files, do: File.write!(Path.join(root, name), text)
    git(root, ["add", "-A"])
    git(root, ["commit", "-q", "-m", message])
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], env: identity(), stderr_to_stdout: true)
    out
  end

  defp identity do
    [
      {"GIT_AUTHOR_NAME", "t"},
      {"GIT_AUTHOR_EMAIL", "t@example.com"},
      {"GIT_COMMITTER_NAME", "t"},
      {"GIT_COMMITTER_EMAIL", "t@example.com"},
      {"GIT_CONFIG_GLOBAL", "/dev/null"}
    ]
  end
end
