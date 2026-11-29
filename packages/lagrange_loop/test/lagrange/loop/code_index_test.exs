defmodule Lagrange.Loop.CodeIndexTest do
  # protects: `mix lagrange.where` answers from an index kept under _build that rebuilds only changed files and
  # names a module's file, functions, callers and covering tests in a bounded answer (coding-loop/FR-1874)
  use ExUnit.Case, async: false

  alias Lagrange.Loop.CodeIndex

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @lib """
  defmodule Demo.Store do
    @moduledoc "cites coding-loop/FR-9/S1"
    def get(key, default \\\\ nil), do: {key, default}
    def put(key, value, opts), do: {key, value, opts}
    defp hidden(a), do: a
    def done?(%{a: 1, b: [1, 2]}), do: true
    defmodule Inner do
      def deep, do: :ok
    end
  end
  """

  @user """
  defmodule Demo.User do
    alias Demo.Store
    alias Demo.{Other, Store.Inner}
    def run, do: Store.get(1) && Inner.deep() && Other.x()
  end
  """

  @test """
  defmodule Demo.StoreTest do
    use ExUnit.Case
    alias Demo.Store
    test "x", do: Store.put(1, 2, [])
  end
  """

  defp tree(root) do
    for {rel, text} <- [
          {"lib/store.ex", @lib},
          {"lib/user.ex", @user},
          {"test/store_test.exs", @test},
          {"lib/readme.md", "Demo.Store"}
        ] do
      File.mkdir_p!(Path.dirname(Path.join(root, rel)))
      File.write!(Path.join(root, rel), text)
    end

    ["lib/store.ex", "lib/user.ex", "test/store_test.exs", "lib/readme.md"]
  end

  defp build(ctx, files), do: CodeIndex.build(ctx.tmp_dir, files: files, contracts: [])

  @tag scenario: "coding-loop/FR-1874/S1"
  test "a module answer names file, public functions, callers and tests", ctx do
    index = build(ctx, tree(ctx.tmp_dir))
    out = CodeIndex.where(index, "Demo.Store")

    assert out =~ "Demo.Store  lib/store.ex:1"
    assert out =~ "get/2  :3"
    assert out =~ "put/3  :4"
    assert out =~ "done?/1  :6"
    refute out =~ "hidden"
    assert out =~ "callers (1):\n  lib/user.ex"
    assert out =~ "tests (1):\n  test/store_test.exs"
    assert CodeIndex.where(index, "Demo.Store.Inner") =~ "lib/store.ex:7"
  end

  @tag scenario: "coding-loop/FR-1874/S2"
  test "a function answer gives its line and its callers, a bare name finds every definition",
       ctx do
    index = build(ctx, tree(ctx.tmp_dir))

    assert CodeIndex.where(index, "Demo.Store.get/2") =~ "lib/store.ex:3  Demo.Store.get/2"
    assert CodeIndex.where(index, "Demo.Store.get") =~ "callers (1):\n  lib/user.ex"
    assert CodeIndex.where(index, "Demo.Store.put/9") =~ "no public function"
    assert CodeIndex.where(index, "deep") =~ "lib/store.ex:8  Demo.Store.Inner.deep/0"
    assert CodeIndex.where(index, "nothing_here") =~ "no function named"
    assert CodeIndex.where(index, "Demo.Missing") =~ "no module, function, file or id"
  end

  @tag scenario: "coding-loop/FR-1874/S3"
  test "a file answer lists its modules, and a test file the modules it covers", ctx do
    index = build(ctx, tree(ctx.tmp_dir))

    assert CodeIndex.where(index, "lib/store.ex") =~ "tests (1):\n  test/store_test.exs"
    covers = CodeIndex.where(index, "test/store_test.exs")
    assert covers =~ "covers (1):\n  Demo.Store"
    assert CodeIndex.where(index, "lib/none.ex") =~ "no indexed file"
  end

  @tag scenario: "coding-loop/FR-1874/S4"
  test "an id answer names the contract test and the files citing it", ctx do
    root = ctx.tmp_dir
    files = tree(root)
    File.mkdir_p!(Path.join(root, "openspec/changes/c"))

    File.write!(Path.join(root, "openspec/changes/c/contract.yaml"), """
    scenarios:
      - id: coding-loop/FR-9/S1
        test: test/store_test.exs
        app: demo
      - id: coding-loop/FR-9/S2
        test: test/x_test.exs
    """)

    index = CodeIndex.build(root, files: files, contracts: ["openspec/changes/c/contract.yaml"])
    out = CodeIndex.where(index, "coding-loop/FR-9/S1")

    assert out =~ "contract tests (1):\n  packages/demo/test/store_test.exs"
    assert out =~ "files citing it (1):\n  lib/store.ex"
    assert CodeIndex.where(index, "coding-loop/FR-9/S2") =~ "  test/x_test.exs"
  end

  @tag scenario: "coding-loop/FR-1874/S5"
  test "a rebuild reads only files whose size or mtime changed and drops deleted files",
       ctx do
    root = ctx.tmp_dir
    files = tree(root)
    first = build(ctx, files)
    assert File.exists?(CodeIndex.path(root))

    # a stored entry that no longer matches its file would show if the file were parsed again
    stored = root |> CodeIndex.path() |> File.read!() |> JSON.decode!()
    marked = put_in(stored, ["files", "lib/user.ex", "modules"], [["Marked", 1]])
    File.write!(CodeIndex.path(root), JSON.encode!(marked))
    again = build(ctx, files)
    assert again.files["lib/user.ex"].modules == [{"Marked", 1}]

    File.write!(Path.join(root, "lib/user.ex"), @user <> "# longer\n")
    changed = build(ctx, files)
    assert changed.files["lib/user.ex"].modules == [{"Demo.User", 1}]

    dropped = build(ctx, List.delete(files, "lib/user.ex"))
    refute Map.has_key?(dropped.files, "lib/user.ex")
  end

  test "a foreign or malformed index file is rebuilt, never trusted", ctx do
    root = ctx.tmp_dir
    files = tree(root)
    File.mkdir_p!(Path.dirname(CodeIndex.path(root)))

    foreign = [
      :erlang.term_to_binary(%{version: 1, files: %{"evil.ex" => :boom}, scenarios: %{}}),
      JSON.encode!(%{
        "version" => 1,
        "files" => %{"evil.ex" => %{"key" => "x"}},
        "scenarios" => %{}
      }),
      JSON.encode!(%{"version" => 1, "files" => [], "scenarios" => %{}}),
      JSON.encode!(%{"version" => 99, "files" => %{}, "scenarios" => %{}})
    ]

    for bin <- foreign do
      File.write!(CodeIndex.path(root), bin)
      index = build(ctx, files)
      refute Map.has_key?(index.files, "evil.ex")
      assert index.files["lib/user.ex"].modules == [{"Demo.User", 1}]
    end
  end

  @tag scenario: "coding-loop/FR-1874/S6"
  test "an answer is bounded and an unreadable index file is rebuilt", ctx do
    root = ctx.tmp_dir

    for n <- 1..30 do
      File.write!(
        Path.join(root, "t#{n}_test.exs"),
        "defmodule T#{n} do\n  alias Demo.Store\n  Store.get(1)\nend\n"
      )
    end

    files = tree(root) ++ for n <- 1..30, do: "t#{n}_test.exs"
    File.mkdir_p!(Path.dirname(CodeIndex.path(root)))
    File.write!(CodeIndex.path(root), "not a term")

    out = CodeIndex.where(build(ctx, files), "Demo.Store")
    assert out =~ "  ... 19 more"
    assert length(String.split(out, "\n")) <= 40
    assert CodeIndex.where(build(ctx, files), "") =~ "usage: mix lagrange.where"
  end

  @tag scenario: "coding-loop/FR-1874/S7"
  test "aliases resolve through groups and as:, and arity counts nested arguments", _ctx do
    entry =
      CodeIndex.parse(
        """
        defmodule A.B do
          alias X.Y.{P, Q}
          alias Z.W, as: V
          def f(%{a: {1, 2}}, [c, d], e), do: P.go() && V.run() && Q.list([1])
        end
        """,
        {0, 0}
      )

    assert [{"A.B", "f", 3, 4}] = entry.funs
    assert "X.Y.P.go" in entry.calls
    assert "Z.W.run" in entry.calls
    assert "X.Y.Q.list" in entry.calls
  end
end
