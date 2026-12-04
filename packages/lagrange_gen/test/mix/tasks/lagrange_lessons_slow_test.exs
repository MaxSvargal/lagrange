defmodule Mix.Tasks.Lagrange.LessonsSlowTest do
  # protects: a slow test file's lesson is drafted under the shared weekly cap and its draft names the file, its median, its budget and the four helpers (verification/FR-1150)
  use ExUnit.Case, async: true

  alias Gatehouse.Lessons
  alias Gatehouse.Tests.Store
  alias Mix.Tasks.Lagrange.Lessons, as: Task

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @now ~U[2026-11-11 12:00:00Z]
  @path "packages/p/test/a2_test.exs"

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "product")
    File.mkdir_p!(Path.join(root, "openspec"))
    File.write!(Lessons.ledger(root), "")
    git!(root, ~w(init -b main -q))
    git!(root, ~w(add .))
    git!(root, ~w(-c user.email=t@t -c user.name=t commit -q -m a))
    store = Path.join(dir, "store")

    opts = [
      root: root,
      dir: Path.join(dir, "cache"),
      env: %{},
      now: @now,
      store: store,
      shell: Mix.Shell.Process
    ]

    journal = Lessons.journal(root, dir: opts[:dir])
    File.mkdir_p!(Path.dirname(journal))
    %{root: root, opts: opts, journal: journal, store: store}
  end

  @tag subject: "verification/FR-1150/S5"
  test "three slow files promoted after two drafts this week wait for next week", ctx do
    slow = for name <- ~w(a b c), do: "slow:packages/p/test/#{name}_test.exs"

    File.write!(
      ctx.journal,
      for(sig <- slow, do: row("2026-11-09T00:00:00Z", sig, "slow", 30))
    )

    File.write!(
      Path.rootname(ctx.journal) <> ".drafts",
      "2026-W46\tcredo: x\n2026-W46\treview: y\n"
    )

    Task.run([], ctx.opts)

    lines = infos()
    assert drafts(lines) == []
    for sig <- slow, do: assert("no draft this week (cap 2): #{sig}" in lines)
    assert length(Lessons.read(Lessons.ledger(ctx.root))) == 3
  end

  @tag subject: "verification/FR-1150/S6"
  test "a slow draft names the file, its median and budget, and the four helpers", ctx do
    for _ <- 1..3, do: Store.record_duration(ctx.store, @path, :plain, 32_000, 1.0)
    File.mkdir_p!(Path.join(ctx.root, "packages/p"))
    File.write!(Path.join(ctx.root, "packages/p/time.ceiling"), "median:test/a2_test.exs 4000\n")
    File.write!(ctx.journal, row("2026-11-09T00:00:00Z", "slow:" <> @path, "slow", 30))

    Task.run([], ctx.opts)

    assert [draft] = drafts(infos())
    assert draft =~ "## Draft: slow:#{@path}"
    assert draft =~ "Make `#{@path}` faster: its median is 32000 ms against a budget of 4000 ms"

    for helper <- ["`Within.until/2`", "`Fixtures.once/2`", "`async: true`", "`Converged`"],
        do: assert(draft =~ helper)

    refute draft =~ "contract.yaml"
  end

  defp row(date, sig, source, cost),
    do: Enum.join([date, sig, source, cost, "-", "open"], "\t") <> "\n"

  defp infos(acc \\ []) do
    receive do
      {:mix_shell, :info, [line]} -> infos([line | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp drafts(lines), do: Enum.filter(lines, &(&1 =~ "## Draft:"))

  defp git!(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
end
