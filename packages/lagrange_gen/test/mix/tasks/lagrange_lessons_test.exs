defmodule Mix.Tasks.Lagrange.LessonsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Lessons
  alias Mix.Tasks.Lagrange.Lessons, as: Task

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @now ~U[2026-11-11 12:00:00Z]

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "product")
    File.mkdir_p!(Path.join(root, "openspec"))
    File.write!(Lessons.ledger(root), "")
    git!(root, ~w(init -b main -q))
    git!(root, ~w(add .))
    git!(root, ~w(-c user.email=t@t -c user.name=t commit -q -m a))

    opts = [
      root: root,
      dir: Path.join(dir, "cache"),
      env: %{},
      now: @now,
      shell: Mix.Shell.Process
    ]

    %{root: root, opts: opts, journal: Lessons.journal(root, dir: opts[:dir])}
  end

  @tag subject: "verification/FR-1014/S3"
  test "add appends one review row to the ledger", %{root: root, opts: opts} do
    Task.run(["add", "claim: overstated", "--source", "review", "--cost", "20"], opts)

    assert [%{signature: "claim: overstated", source: "review", cost: 20, status: "open"}] =
             Lessons.read(Lessons.ledger(root))
  end

  @tag subject: "verification/FR-1015/S1"
  test "three journal rows are promoted and drafted with their dates and sources", ctx do
    journal(ctx.journal, "credo: x", 3)

    Task.run([], ctx.opts)

    assert [_, _, _] = rows = Lessons.read(Lessons.ledger(ctx.root))
    assert Enum.all?(rows, &(&1.status == "open" and &1.signature == "credo: x"))
    assert_received {:mix_shell, :info, ["open  3x  3 min  -  credo: x"]}
    draft = drafts() |> Enum.join()
    assert draft =~ "## Draft: credo: x"
    assert draft =~ "- 2026-11-01T00:00:01Z gate, 1 min"
  end

  @tag subject: "verification/FR-1015/S2"
  test "two rows of four minutes stay in the journal", ctx do
    journal(ctx.journal, "credo: x", 2, 2)

    Task.run([], ctx.opts)

    assert Lessons.read(Lessons.ledger(ctx.root)) == []
  end

  @tag subject: "verification/FR-1015/S3"
  test "a guarded signature that fails again is promoted at once and prints first", ctx do
    File.write!(Lessons.ledger(ctx.root), [
      row("2026-11-01T00:00:00Z", "b: y", 0, "-", "open"),
      row("2026-11-02T00:00:00Z", "a: x", 0, "verification/FR-1", "guarded")
    ])

    File.write!(ctx.journal |> tap(&File.mkdir_p!(Path.dirname(&1))), [
      row("2026-11-03T00:00:00Z", "a: x", 1, "-", "open")
    ])

    Task.run([], ctx.opts)

    assert %{signature: "a: x", status: "recurred"} =
             List.last(Lessons.read(Lessons.ledger(ctx.root)))

    assert [first | _] = infos()
    assert first =~ "recurred" and first =~ "a: x"
  end

  @tag subject: "verification/FR-1015/S4"
  test "the weekly cap prints two drafts and names the third", ctx do
    slow = "slow:packages/p/test/a_test.exs"

    File.write!(
      Lessons.ledger(ctx.root),
      for(s <- ~w(a b c), do: row("2026-11-0#{1}T00:00:00Z", "#{s}: x", 1, "-", "open")) ++
        [Enum.join(["2026-11-02T00:00:00Z", slow, "slow", 3, "-", "open"], "\t") <> "\n"]
    )

    Task.run([], ctx.opts)

    lines = infos()
    assert [_, _] = drafts(lines)
    assert "no draft this week (cap 2): c: x" in lines
    assert "no draft this week (cap 2): #{slow}" in lines
  end

  @tag subject: "verification/FR-1015/S5"
  test "promotion and drafts change only the ledger and commit nothing", ctx do
    journal(ctx.journal, "credo: x", 3)
    {head, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: ctx.root)

    Task.run([], ctx.opts)

    assert {" M openspec/lessons.tsv\n", 0} =
             System.cmd("git", ~w(status --porcelain), cd: ctx.root)

    assert {^head, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: ctx.root)
  end

  @tag subject: "verification/FR-1017/S1"
  test "a signature inside the platform is a platform lesson", ctx do
    journal(
      ctx.journal,
      "compile: deps/lagrange/packages/gatehouse/lib/gatehouse/gates.ex:<n>",
      3
    )

    Task.run([], ctx.opts)

    lines = infos()
    assert Enum.any?(lines, &(&1 =~ "  platform  "))
    assert Enum.join(drafts(lines)) =~ "belongs in Lagrange"
  end

  @tag subject: "verification/FR-1017/S2"
  test "a product signature is not a platform lesson", ctx do
    journal(ctx.journal, "compile: lib/shop/cart.ex:<n>", 3)

    Task.run([], ctx.opts)

    lines = infos()
    refute Enum.any?(lines, &(&1 =~ "platform"))
    refute Enum.join(drafts(lines)) =~ "Lagrange"
  end

  defp journal(path, sig, n, cost \\ 1) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, for(i <- 1..n, do: row("2026-11-01T00:00:0#{i}Z", sig, cost, "-", "open")))
  end

  defp row(date, sig, cost, req, status),
    do: Enum.join([date, sig, "gate", cost, req, status], "\t") <> "\n"

  defp infos(acc \\ []) do
    receive do
      {:mix_shell, :info, [line]} -> infos([line | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp drafts(lines \\ infos()), do: Enum.filter(lines, &(&1 =~ "## Draft:"))

  defp git!(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
end
