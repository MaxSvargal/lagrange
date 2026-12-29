defmodule Gatehouse.CodeLinks.RecordTest do
  @moduledoc "`testing/FR-12202`: the links of the code come from the compiler, one record per source file."
  # protects: testing/FR-12202, a record that misses a link leaves a test unselected
  use ExUnit.Case, async: true

  alias Gatehouse.CodeLinks
  alias Gatehouse.CodeLinks.Record

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mix """
  defmodule Scratch.MixProject do
    use Mix.Project
    def project, do: [app: :scratch, version: "0.1.0", deps: []]
  end
  """

  defp project!(root, files) do
    for {path, body} <- Map.put(files, "mix.exs", @mix), do: put!(root, path, body)
    root
  end

  defp put!(root, path, body) do
    full = Path.join(root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, body)
  end

  defp compile!(root) do
    env = [
      {"MIX_ENV", "test"},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil}
    ]

    assert {_out, 0} =
             CodeLinks.compile(["mix", "compile"],
               root: root,
               cd: root,
               env: env,
               store: store(root)
             )
  end

  defp store(root), do: Path.join(root, "fx-passes")
  defp stored(root), do: root |> store() |> CodeLinks.dir() |> File.ls!() |> MapSet.new()

  defp record(root, path),
    do: root |> Record.read(CodeLinks.dir(store(root)), [path]) |> Map.get(path)

  defp links(record, from), do: for({^from, kind, to, _line} <- record.links, do: {kind, to})

  @tag scenario: "testing/FR-12202/S1"
  test "testing/FR-12202/S1 a call through a macro and one through an import both link", %{
    tmp_dir: root
  } do
    project!(root, %{
      "lib/a.ex" => """
      defmodule A do
        defmacro go, do: quote(do: B.run())
      end
      """,
      "lib/b.ex" => """
      defmodule B do
        def run, do: :ok
      end
      """,
      "lib/c.ex" => """
      defmodule C do
        require A
        def through_macro, do: A.go()
      end
      """,
      "lib/d.ex" => """
      defmodule D do
        import B
        def through_import, do: run()
      end
      """
    })

    compile!(root)

    assert Enum.sort(links(record(root, "lib/c.ex"), {C, {:through_macro, 0}})) ==
             [call: {B, {:run, 0}}, macro: {A, {:go, 0}}]

    assert links(record(root, "lib/d.ex"), {D, {:through_import, 0}}) == [call: {B, {:run, 0}}]
    assert [%{name: B, functions: [{:def, :run, 0}]}] = record(root, "lib/b.ex").modules
  end

  @tag scenario: "testing/FR-12202/S1"
  test "a record holds the structs, the names and the behaviours of a module", %{tmp_dir: root} do
    project!(root, %{
      "lib/s.ex" => "defmodule S do\n  defstruct handler: Default\nend\n",
      "lib/default.ex" => "defmodule Default do\nend\n",
      "lib/p.ex" => "defmodule P do\n  @callback go() :: :ok\nend\n",
      "lib/named.ex" => "defmodule Named do\n  def size, do: 1\nend\n",
      "lib/u.ex" => """
      defmodule U do
        @behaviour P
        @size Named.size()
        @table [Named, S]
        def go, do: :ok
        def table, do: @table
        def size, do: @size
        def new, do: %S{}
        def given, do: %S{handler: Named}
        def captured, do: &Named.size/0
        def applied, do: apply(Named, :size, [])
        def matched(%S{}), do: :ok
        def rescued do
          go()
        rescue
          ArgumentError -> :error
        end
      end
      """
    })

    compile!(root)
    record = record(root, "lib/u.ex")

    assert [%{name: U, behaviours: [P]}] = record.modules
    body = links(record, {U, :body})
    assert {:call, {Named, {:size, 0}}} in body
    assert {:name, {Named, :all}} in body
    assert {:name, {S, :all}} in body

    assert Enum.sort(links(record, {U, {:table, 0}})) ==
             [macro: {Kernel, {:@, 1}}, name: {Named, :all}, name: {S, :all}]

    assert links(record, {U, {:new, 0}}) == [struct: {S, :body}]

    assert Enum.sort(links(record, {U, {:given, 0}})) ==
             [name: {Named, :all}, struct: {S, :body}]

    assert links(record, {U, {:captured, 0}}) == [call: {Named, {:size, 0}}]
    assert {:call, {Named, {:size, 0}}} in links(record, {U, {:applied, 0}})
    refute {:name, {Named, :all}} in links(record, {U, {:applied, 0}})
    assert links(record, {U, {:matched, 1}}) == [struct: {S, :body}]

    assert Enum.sort(links(record, {U, {:rescued, 0}})) ==
             [call: {U, {:go, 0}}, struct: {ArgumentError, :body}]
  end

  @tag scenario: "testing/FR-12202/S2"
  test "testing/FR-12202/S2 a configuration gives its module names and no other value", %{
    tmp_dir: root
  } do
    project!(root, %{"config/config.exs" => "import Config\n"})
    app = :code_links_record_fixture

    env = [repo: [adapter: {C, pool: 5}, password: "hunter2-secret", tokens: %{key: ~c"s3cret"}]]
    :ok = :application.load({:application, app, env: env, vsn: ~c"1.0.0"})
    on_exit(fn -> :application.unload(app) end)

    dir = CodeLinks.dir(store(root))
    assert :ok = Record.configuration(root, dir, "mix.exs", ["config/config.exs"])

    record = record(root, "mix.exs")
    assert links(record, {:application, app}) == [name: {C, :all}]

    for name <- stored(root) do
      kept = dir |> Path.join(name) |> File.read!() |> :erlang.binary_to_term()
      refute inspect(kept, limit: :infinity, printable_limit: :infinity) =~ ~r/hunter2|s3cret/
      refute name =~ "hunter2"
    end

    put!(root, "config/config.exs", "import Config\nconfig :scratch, a: B\n")
    refute record(root, "mix.exs")
  end

  @tag scenario: "testing/FR-12202/S3"
  test "testing/FR-12202/S3 only the changed file gets a new record", %{tmp_dir: root} do
    project!(root, %{
      "lib/a.ex" => "defmodule A do\n  def go, do: 1\nend\n",
      "lib/b.ex" => "defmodule B do\n  def go, do: 1\nend\n"
    })

    compile!(root)
    before = stored(root)
    assert MapSet.size(before) == 2

    put!(root, "lib/a.ex", "defmodule A do\n  def go, do: B.go()\nend\n")
    refute record(root, "lib/a.ex")
    compile!(root)

    assert [new] = MapSet.to_list(MapSet.difference(stored(root), before))
    kept = root |> store() |> CodeLinks.dir() |> Path.join(new) |> File.read!()
    assert %Record{file: "lib/a.ex"} = :erlang.binary_to_term(kept)
    assert links(record(root, "lib/a.ex"), {A, {:go, 0}}) == [call: {B, {:go, 0}}]
    assert record(root, "lib/b.ex")
  end

  @tag scenario: "testing/FR-12202/S4"
  test "testing/FR-12202/S4 a changed macro writes the record of its user again", %{
    tmp_dir: root
  } do
    macro = &"defmodule M do\n  defmacro go, do: quote(do: #{&1}.run())\nend\n"
    run = &"defmodule #{&1} do\n  def run, do: :ok\nend\n"

    project!(root, %{
      "lib/macro.ex" => macro.("B"),
      "lib/b.ex" => run.("B"),
      "lib/d.ex" => run.("Dee"),
      "lib/user.ex" => "defmodule User do\n  require M\n  def go, do: M.go()\nend\n"
    })

    compile!(root)
    assert {:call, {B, {:run, 0}}} in links(record(root, "lib/user.ex"), {User, {:go, 0}})

    put!(root, "lib/macro.ex", macro.("Dee"))
    refute record(root, "lib/user.ex"), "the record holds while the macro it expanded changed"
    compile!(root)

    links = links(record(root, "lib/user.ex"), {User, {:go, 0}})
    assert {:call, {Dee, {:run, 0}}} in links
    refute {:call, {B, {:run, 0}}} in links
  end

  @tag scenario: "testing/FR-12202/S4"
  test "a changed body behind an import keeps the record, a moved function does not", %{
    tmp_dir: root
  } do
    project!(root, %{
      "lib/b.ex" => "defmodule B do\n  def run, do: :ok\nend\n",
      "lib/d.ex" => "defmodule D do\n  import B\n  def go, do: run()\nend\n"
    })

    compile!(root)
    put!(root, "lib/b.ex", "defmodule B do\n  def run, do: :changed\nend\n")
    compile!(root)
    assert record(root, "lib/d.ex")

    put!(root, "lib/b.ex", "defmodule B do\n  def run, do: :ok\n  def other, do: :ok\nend\n")
    refute record(root, "lib/d.ex")
    compile!(root)
    assert %Record{deps: [{"lib/b.ex", :functions}]} = record(root, "lib/d.ex")
  end
end
