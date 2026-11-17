defmodule Gatehouse.OpenSpec.SpecRefsIgnoredTreeTest do
  @moduledoc """
  `spec refs` lists no directory inside a tree git ignores
  (`verification/FR-1307`): its glob refs match the `git ls-files` set. The
  fixture holds an ignored `_build/` of 2,000 nested directories and an
  ignored nested worktree; a trace of the directory listings (the node's file
  server and `:prim_file.list_dir/1`) shows none inside either.
  """
  # Sync: it traces the node's file server, which one tracer at a time can do.
  use ExUnit.Case, async: false

  # protects: verification/FR-1307, spec refs does not walk an ignored tree for a glob ref
  # guards: a Path.wildcard per glob ref listing the nested worktree and _build/

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.SpecRefs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  # The paths listed while `fun` runs, from the file server's requests and `:prim_file.list_dir/1`.
  defp traced(fun) do
    server = Process.whereis(:file_server_2)
    :erlang.trace(server, true, [:receive])
    :erlang.trace(self(), true, [:call, :set_on_spawn])
    :erlang.trace_pattern({:prim_file, :list_dir, 1}, true, [:local])

    result =
      try do
        fun.()
      after
        :erlang.trace(self(), false, [:call, :set_on_spawn])
        :erlang.trace(server, false, [:receive])
        :erlang.trace_pattern({:prim_file, :list_dir, 1}, false, [:local])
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

  @tag scenario: "verification/FR-1307/S3"
  test "verification/FR-1307/S3 spec refs skip a large ignored tree", %{tmp_dir: root} do
    git_init(root)
    config(root, trees: ["apps"], source_dirs: ["lib"], refs: "refs.baseline")
    put(root, ".gitignore", "_build/\nwork/\n")
    put(root, "refs.baseline", "")
    put(root, "apps/shop/lib/shop.ex", "defmodule Shop do\nend\n")
    put(root, "apps/shop/test/test_helper.exs", "")

    put(
      root,
      "openspec/specs/billing/spec.md",
      "# billing\n\nSee `apps/**/*.ex` and `apps/*/lib/**/*.ex`.\n"
    )

    commit(root, "tracked")

    for i <- 1..2000,
        do: put(root, "apps/shop/_build/d#{i}/lib/x#{i}.ex", "defmodule X#{i} do\nend\n")

    git(root, ["worktree", "add", "-q", "--detach", "apps/shop/work/w1"])

    {found, listed} = traced(fn -> SpecRefs.findings(root) end)

    ignored = [Path.join(root, "apps/shop/_build"), Path.join(root, "apps/shop/work/w1")]
    assert [] == Enum.filter(listed, &String.starts_with?(&1, ignored))
    assert found == []
  end
end
