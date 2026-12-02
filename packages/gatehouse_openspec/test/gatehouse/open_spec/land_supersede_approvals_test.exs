defmodule Gatehouse.OpenSpec.LandSupersedeApprovalsTest do
  # protects: coding-loop/FR-1573 - a superseding entry carries the approvals of the entries it supersedes
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land
  alias Gatehouse.OpenSpec.Land.Store

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    git_init(main)
    commit(main, "init")
    {:ok, dir: dir, main: main}
  end

  defp lane(main, dir, name, from \\ "main") do
    path = Path.join([dir, "wt", name])
    git(main, ["worktree", "add", "-q", "-b", "lane/" <> name, path, from])
    put(path, name <> ".txt", name <> "\n")
    commit(path, "Add " <> name)
    path
  end

  defp queue(path, name, approve, opts \\ []) do
    assert {:ok, _} =
             Land.enqueue(
               path,
               "lane/" <> name,
               [change: name, fields: %{"approve" => approve}] ++ opts
             )
  end

  defp entry(main, branch), do: main |> Land.queue() |> Enum.find(&(&1["branch"] == branch))

  defp superseded(main) do
    main |> Store.dir() |> Store.outcomes(50) |> Enum.filter(&(&1["outcome"] == "superseded"))
  end

  @tag scenario: "coding-loop/FR-1573/S1"
  test "the names move to the new entry", ctx do
    a = lane(ctx.main, ctx.dir, "a")
    queue(a, "a", ~w(x y z))
    a2 = lane(ctx.main, ctx.dir, "a2", "lane/a")
    queue(a2, "a2", ~w(w))

    assert entry(ctx.main, "lane/a2")["approve"] == ~w(w x y z)

    assert [%{"branch" => "lane/a", "by" => "lane/a2", "carried" => ~w(x y z)} = record] =
             superseded(ctx.main)

    refute Map.has_key?(record, "dropped")
  end

  @tag scenario: "coding-loop/FR-1573/S2"
  test "an approved change is not carried", ctx do
    put(ctx.main, "openspec/changes/y/.openspec.yaml", "schema: lagrange\nstatus: approved\n")
    put(ctx.main, "openspec/changes/x/.openspec.yaml", "schema: lagrange\nstatus: draft\n")
    commit(ctx.main, "Approve y")

    a = lane(ctx.main, ctx.dir, "a")
    queue(a, "a", ~w(x y))
    a2 = lane(ctx.main, ctx.dir, "a2", "lane/a")
    queue(a2, "a2", [])

    assert entry(ctx.main, "lane/a2")["approve"] == ~w(x)
    assert [%{"branch" => "lane/a", "carried" => ~w(x)}] = superseded(ctx.main)
  end

  @tag scenario: "coding-loop/FR-1573/S3"
  test "no carry is explicit", ctx do
    a = lane(ctx.main, ctx.dir, "a")
    queue(a, "a", ~w(x y))
    a2 = lane(ctx.main, ctx.dir, "a2", "lane/a")
    queue(a2, "a2", [], no_carry: true)

    assert entry(ctx.main, "lane/a2")["approve"] in [nil, []]

    assert [%{"branch" => "lane/a", "dropped" => ~w(x y)} = record] = superseded(ctx.main)
    refute Map.has_key?(record, "carried")
  end
end
