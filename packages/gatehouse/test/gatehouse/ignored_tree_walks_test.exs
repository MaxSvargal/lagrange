defmodule Gatehouse.IgnoredTreeWalksTest do
  @moduledoc """
  The hot gate steps list no directory inside a tree git ignores
  (`verification/FR-1307`): a fixture checkout holds an ignored `_build/` of
  2,000 nested directories and an ignored nested worktree, and a trace of the
  directory listings (the node's file server and `:prim_file.list_dir/1`)
  shows none inside either, with the findings of a checkout without them.
  """
  # Sync: node_global -- its 2,000-directory fixtures and the walks it traces go through the node's one file server, which every async neighbour's file call waits on.
  use ExUnit.Case, async: false

  # protects: verification/FR-1307, a hot gate step's file-system work does not grow with an ignored tree
  # guards: a root-wide Path.wildcard in Gatehouse.SourceRules.files/2 listing _build/ and the nested worktrees

  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  defmodule Todo do
    @moduledoc false
    @behaviour Gatehouse.SourceRules
    import Gatehouse.SourceRules

    @impl true
    def rules do
      [
        forbids("no_todo", ["packages/**/*.ex", "**/*.ex"], text("TODO"), "a TODO"),
        forbids("no_fixme", ["packages/*/lib/*.ex"], text("FIXME"), "a FIXME")
      ]
    end
  end

  @files %{
    ".gitignore" => "_build/\n.claude/\n",
    "packages/a/lib/a.ex" => "defmodule A do\n  # TODO one\nend\n",
    "packages/b/lib/b.ex" => "defmodule B do\n  # FIXME two\nend\n",
    "packages/a/lib/config.ex" =>
      "defmodule A.Config do\n  def jobs, do: [queues: [mail: 1]]\nend\n",
    "packages/b/lib/queue.ex" => "defmodule B.Queue do\n  use Oban.Worker, queue: :mail\nend\n"
  }

  # The tracked tree, and with `ignored?` an ignored `_build/` and nested worktree beside it.
  defp checkout(dir, name, ignored?) do
    root = Path.join(dir, name)
    File.mkdir_p!(root)
    GitFixture.repo!(root, @files)

    if ignored? do
      for i <- 1..2000 do
        GitFixture.put!(root, "_build/d#{i}/lib/x#{i}.ex", "# TODO ignored #{i}\n")
      end

      GitFixture.git!(root, ["worktree", "add", "-q", "--detach", ".claude/worktrees/w1"])
    end

    root
  end

  # The paths listed while `fun` runs, from the file server's requests and `:prim_file.list_dir/1`.
  # A trace session of its own (OTP 27) holds its own flags and call pattern,
  # so another tracer of the file server runs beside it; `assert_skips/2`
  # looks only under this test's root.
  defp traced(fun) do
    server = Process.whereis(:file_server_2)
    session = :trace.session_create(__MODULE__, self(), [])
    :trace.process(session, server, true, [:receive])
    :trace.process(session, self(), true, [:call, :set_on_spawn])
    :trace.function(session, {:prim_file, :list_dir, 1}, true, [:local])

    result =
      try do
        fun.()
      after
        :trace.session_destroy(session)
      end

    {result, collect([])}
  end

  defp collect(listed) do
    receive do
      {:trace, _, :call, {:prim_file, :list_dir, [path]}} ->
        collect([path | listed])

      {:trace, _, :receive, {:"$gen_call", _, {request, path}}}
      when request in [:list_dir, :list_dir_all] ->
        collect([path | listed])

      {:trace, _, _, _} ->
        collect(listed)
    after
      200 -> listed |> Enum.map(&IO.chardata_to_string/1) |> Enum.uniq()
    end
  end

  defp inside?(path, root),
    do:
      Enum.any?(
        ["_build", ".claude/worktrees/w1"],
        &String.starts_with?(path, Path.join(root, &1))
      )

  defp assert_skips(run, dir) do
    root = checkout(dir, "big", true)
    {found, listed} = traced(fn -> run.(root) end)
    assert [] == Enum.filter(listed, &inside?(&1, root))
    assert found != []
    assert found == run.(checkout(dir, "plain", false))
  end

  @tag scenario: "verification/FR-1307/S1"
  test "verification/FR-1307/S1 source rules skip a large ignored tree", %{tmp_dir: dir} do
    run = fn root ->
      for f <- Gatehouse.SourceRules.findings([Todo], root, config_root: root),
          do: {f.rule, f.file, f.line}
    end

    assert_skips(run, dir)
  end

  @tag scenario: "verification/FR-1307/S2"
  test "verification/FR-1307/S2 registries skip a large ignored tree", %{tmp_dir: dir} do
    run = fn root ->
      File.write!(Path.join(root, ".gatehouse.exs"), "[registries: [queues: []]]\n")
      {failing, _reported} = Gatehouse.Registries.check(root)
      failing
    end

    assert_skips(run, dir)
  end
end
