defmodule Ops.Gates.ElixirFilterTest do
  @moduledoc "`gates/FR-1991`: library code filters no full read in Elixir."
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write_lib(dir, name, body) do
    path = Path.join([dir, "packages/p/lib", name])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "defmodule F do\n#{body}\nend\n")
  end

  defp hits(dir) do
    SourceRules.load()

    for %{file: "packages/p/lib/" <> name} = finding <-
          SourceRules.findings(dir, "elixir_filter"),
        do: {name, finding.line, finding.message}
  end

  @tag scenario: "gates/FR-1991/S1"
  test "a full read piped or passed into a filter, count, find or group is named with its fix",
       %{tmp_dir: dir} do
    write_lib(dir, "bad.ex", """
    def a, do: Item |> Ash.read!() |> Enum.filter(& &1.open)
    def b, do: length(Ash.read!(Item))
    def c, do: Enum.count(Ash.read!(Item), & &1.open)
    def d, do: Ash.read!(Hold) |> Enum.group_by(& &1.change)
    def e, do: Repo.all(Item) |> Enum.reject(& &1.open)
    def f, do: Enum.find(MyApp.Repo.all(Item), & &1.open)
    def g, do: Item |> Ash.read!() |> length()
    """)

    found = hits(dir)
    assert Enum.sort(for {"bad.ex", line, _} <- found, do: line) == Enum.to_list(2..8)

    for {"bad.ex", _, message} <- found do
      assert message =~ "Ash.Query.filter"
      assert message =~ "Ash.count"
    end
  end

  @tag scenario: "gates/FR-1991/S2"
  test "a filtered query, a count in the database and a mapped read pass", %{tmp_dir: dir} do
    write_lib(dir, "good.ex", """
    def a, do: Item |> Ash.Query.filter(open == true) |> Ash.read!()
    def b, do: Item |> Ash.Query.filter(open == true) |> Ash.count!()
    def c(items), do: Enum.filter(items, & &1.open)
    def d, do: Item |> Ash.read!() |> Enum.map(& &1.id)
    """)

    assert hits(dir) == []
  end

  defp lane(dir) do
    git = fn args -> {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true) end
    git.(~w(init -q -b main))
    git.(~w(config user.name t))
    git.(~w(config user.email t@t))
    baseline(dir, "packages/p/lib/old.ex\t2\n")
    git.(~w(add -A))
    git.(~w(commit -qm base))
    git.(~w(checkout -q -b lane))

    write_lib(dir, "old.ex", """
    def a, do: length(Ash.read!(Item))
    def b, do: Ash.read!(Hold) |> Enum.filter(& &1.open)
    """)

    write_lib(dir, "new.ex", "def c, do: length(Ash.read!(Run))")
    git.(~w(add -A))
    git.(~w(commit -qm lane))
  end

  defp baseline(dir, rows) do
    File.mkdir_p!(Path.join(dir, "ops/baselines"))
    File.write!(Path.join(dir, "ops/baselines/elixir_filters.tsv"), rows)
  end

  @tag scenario: "gates/FR-1991/S3"
  test "the baseline holds today's hits, only falls and admits no new file", %{tmp_dir: dir} do
    lane(dir)
    old = fn n -> "packages/p/lib/old.ex\t#{n}\n" end
    in_old = fn found -> for {"old.ex", line, message} <- found, do: {line, message} end

    baseline(dir, old.(2))
    found = hits(dir)
    assert in_old.(found) == []
    assert [{"new.ex", 2, "reads every row" <> _}] = for({"new.ex", _, _} = f <- found, do: f)

    baseline(dir, old.(2) <> "packages/p/lib/new.ex\t1\n")

    assert [{"new.ex", nil, "new baseline row" <> _}] =
             for({"new.ex", _, _} = f <- hits(dir), do: f)

    baseline(dir, old.(1))

    assert [{2, "reads filtered in Elixir over its baseline row of 1" <> _}, {3, _}] =
             Enum.sort(in_old.(hits(dir)))

    baseline(dir, old.(3))

    assert [{nil, "baseline row 3 is above its 2 reads filtered in Elixir" <> _}] =
             in_old.(hits(dir))
  end
end
