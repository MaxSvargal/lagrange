defmodule Gatehouse.SourceRules.DbInLoopTest do
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules.DbInLoop

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @in_loop [
    {"Enum.map callback", "def f(ids), do: Enum.map(ids, fn id -> Ash.get!(R, id) end)"},
    {"piped Enum.each", "def f(rs), do: rs |> Enum.each(&Ash.load!(&1, :lines))"},
    {"reduce", "def f(xs), do: Enum.reduce(xs, 0, fn x, n -> n + Ash.count!(q(x)) end)"},
    {"flat_map capture", "def f(qs), do: Enum.flat_map(qs, &Ash.read!/1)"},
    {"filter", "def f(xs), do: Enum.filter(xs, &App.Repo.exists?(q(&1)))"},
    {"for body",
     "def f(ids) do\n  for id <- ids, do: Ash.calculate!(R, :total, refs: %{id: id})\nend"},
    {"configured module", "def f(ks), do: Enum.map(ks, &Ledgers.balance(&1, []))"},
    {"configured by full name", "def f(ks), do: Enum.map(ks, &Shop.Ledgers.balance(&1, []))"},
    {"local reader", "def f(ks), do: Enum.map(ks, &page/1)\ndefp page(k), do: Ash.read!(q(k))"}
  ]

  @not_in_loop [
    {"one read, then map", "def f(q), do: q |> Ash.read!() |> Enum.map(& &1.id)"},
    {"read in a generator", "def f, do: for(r <- Ash.read!(R), do: r.id)"},
    {"pure callback", "def f(xs), do: Enum.map(xs, &String.upcase/1)"},
    {"Repo.config in a loop", "def f(ks), do: Enum.map(ks, fn k -> App.Repo.config()[k] end)"},
    {"unconfigured module", "def f(ks), do: Enum.map(ks, &Other.balance(&1, []))"},
    {"prose", "@moduledoc \"never Enum.map(ids, &Ash.get!(R, &1))\""}
  ]

  @after_read [
    {"bound then filtered",
     "def f(q) do\n  rows = Ash.read!(q)\n  Enum.filter(rows, & &1.live)\nend"},
    {"with then summed",
     "def f(q) do\n  with {:ok, rows} <- Ash.read(q), do: Enum.sum(rows)\nend"},
    {"pipe from the binding",
     "def f(k) do\n  {:ok, %{rows: rows}} = Ledgers.movements(k)\n  rows |> shape() |> Enum.reject(& &1.void)\nend"},
    {"local reader",
     "def f(k) do\n  rows = pages(k)\n  Enum.count(rows, & &1.ok)\nend\ndefp pages(k), do: Ash.read!(q(k))"},
    {"reduce",
     "def f(q) do\n  rows = q |> Ash.Query.limit(9) |> Ash.read!()\n  Enum.reduce(rows, 0, &(&1.n + &2))\nend"}
  ]

  @not_after_read [
    {"argument, not a read", "def f(rows), do: Enum.filter(rows, & &1.live)"},
    {"read mapped only", "def f(q) do\n  rows = Ash.read!(q)\n  Enum.map(rows, & &1.id)\nend"},
    {"other function's binding",
     "def f(q), do: (rows = Ash.read!(q); rows)\ndef g(rows), do: Enum.filter(rows, & &1.live)"}
  ]

  defp wrap(body), do: "defmodule M do\n" <> body <> "\nend\n"

  describe "db_in_loop" do
    @tag subject: [
           "testing/FR-12194/S1",
           "Gatehouse.SourceRules.DbInLoop.in_loop/each-shape-it-claims"
         ]
    @tag scenario: "testing/FR-12194/S1"
    test "a database call in a callback or a for body is named, other loops are not" do
      for {shape, body} <- @in_loop,
          do: assert(DbInLoop.in_loop(wrap(body), [Shop.Ledgers]) != [], shape)

      for {shape, body} <- @not_in_loop,
          do: assert(DbInLoop.in_loop(wrap(body), [Shop.Ledgers]) == [], shape)
    end

    test "the line named is the call's" do
      assert DbInLoop.in_loop(
               wrap("def f(ids) do\n  Enum.map(ids, fn id ->\n    Ash.get!(R, id)\n  end)\nend")
             ) ==
               [4]
    end
  end

  describe "filter_after_read" do
    @tag subject: [
           "testing/FR-12194/S2",
           "Gatehouse.SourceRules.DbInLoop.after_read/each-shape-it-claims"
         ]
    @tag scenario: "testing/FR-12194/S2"
    test "Elixir work over a variable bound from a read is named, other work is not" do
      for {shape, body} <- @after_read,
          do: assert(DbInLoop.after_read(wrap(body), ["Shop.Ledgers"]) != [], shape)

      for {shape, body} <- @not_after_read,
          do: assert(DbInLoop.after_read(wrap(body), ["Shop.Ledgers"]) == [], shape)
    end
  end

  describe "rules/1" do
    @tag subject: [
           "testing/FR-12194/S3",
           "Gatehouse.SourceRules.DbInLoop.rules/new-hits-refused-counted-kept"
         ]
    @tag scenario: "testing/FR-12194/S3"
    test "a new hit is refused, a counted or permitted one passes, a stale row is named",
         %{tmp_dir: dir} do
      loop = "def f(ids), do: Enum.map(ids, &Ash.get!(R, &1))"
      put(dir, "lib/new.ex", wrap(loop))
      put(dir, "lib/counted.ex", wrap(loop))

      put(
        dir,
        "lib/grown.ex",
        wrap(loop <> "\ndef g(ids), do: Enum.each(ids, &Ash.load!(&1, :x))")
      )

      put(dir, "lib/allowed.ex", wrap(loop))
      put(dir, "lib/fixed.ex", wrap("def f(q), do: Ash.read!(q)"))
      put(dir, "seams.exs", inspect(%{"db_in_loop" => %{"lib/allowed.ex" => "a batch of one"}}))

      put(dir, "db.tsv", """
      db_in_loop\tlib/counted.ex\t1
      db_in_loop\tlib/grown.ex\t1
      db_in_loop\tlib/fixed.ex\t1
      filter_after_read\tlib/new.ex\t1
      """)

      config = [
        lib: "lib/**/*.ex",
        seams: Path.join(dir, "seams.exs"),
        db_in_loop: [baseline: "db.tsv"]
      ]

      found =
        for %{name: "db_in_loop", check: check} <- DbInLoop.rules(config), f <- check.(dir), do: f

      assert found |> Enum.map(&{&1.file, &1.line}) |> Enum.sort() ==
               [
                 {"lib/fixed.ex", nil},
                 {"lib/grown.ex", 2},
                 {"lib/grown.ex", 3},
                 {"lib/new.ex", 2}
               ]

      assert Enum.find(found, &(&1.file == "lib/grown.ex")).message =~
               "over its baseline row of 1"

      stale =
        for %{name: "filter_after_read", check: check} <- DbInLoop.rules(config),
            f <- check.(dir),
            do: f

      assert [%{file: "lib/new.ex", line: nil}] = stale
    end
  end

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end
end
