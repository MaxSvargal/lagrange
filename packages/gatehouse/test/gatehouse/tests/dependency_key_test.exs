# protects: testing/FR-1501
defmodule Gatehouse.Tests.DependencyKeyTest do
  use ExUnit.Case, async: true

  import Gatehouse.LockFixture

  alias Gatehouse.GitFixture
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "p")
    File.mkdir_p!(root)
    %{root: root, store: Path.join(tmp, "store")}
  end

  # Records a pass for every test file, writes `lock` and runs the unpassed mode.
  defp after_bump(ctx, mode, lock) do
    graph = Closure.build(ctx.root, mode: mode, ports: %{})

    for {_test, key} <- Closure.keys_in(graph, graph.tests),
        do: :ok = Store.record(ctx.store, key)

    GitFixture.put!(ctx.root, "mix.lock", lock)

    graph = Closure.build(ctx.root, mode: mode, ports: %{})
    Affected.select(ctx.root, ["--explain", "--dry-run"], graph: graph, store: ctx.store)
    lines()
  end

  for mode <- [:module, :node] do
    @tag scenario: "testing/FR-1501/S1"
    test "a pin bump re-runs only the test that loads the changed file, #{mode} closure", ctx do
      {_old, new} = single!(ctx.root)

      assert after_bump(ctx, unquote(mode), lock(dep: git_entry(new))) == [
               "1 of 2 test files selected",
               "  #{x()}  <- no recorded pass"
             ]
    end
  end

  for {label, files, changes} <- [
        {"beside", %{"lib/dep/a.html.heex" => "<p>1</p>\n"},
         %{"lib/dep/a.html.heex" => "<p>2</p>\n"}},
        {"embedded by",
         %{
           "lib/dep/a.ex" =>
             "defmodule Dep.A do\n  embed_templates \"a_html/*\"\n  def go, do: 1\nend\n",
           "lib/dep/a_html/show.html.heex" => "<p>1</p>\n"
         }, %{"lib/dep/a_html/show.html.heex" => "<p>2</p>\n"}}
      ] do
    @tag scenario: "testing/FR-1501/S2"
    test "a changed template #{label} the module's file re-runs the test rendering it", ctx do
      {_old, new} =
        single!(ctx.root, "", unquote(Macro.escape(files)), unquote(Macro.escape(changes)))

      assert after_bump(ctx, :module, lock(dep: git_entry(new))) == [
               "1 of 2 test files selected",
               "  #{x()}  <- no recorded pass"
             ]
    end
  end

  test "a Hex bump re-runs the apps that reach it", ctx do
    {old, _new} = dep!(Path.join(ctx.root, "deps/dep"))
    umbrella!(ctx.root, old)

    assert after_bump(ctx, :node, lock(dep: git_entry(old), jason: hex_entry("1.1.0"))) == [
             "2 of 3 test files selected",
             "  apps/one/test/one_test.exs  <- no recorded pass",
             "  apps/two/test/two_test.exs  <- no recorded pass"
           ]
  end

  test "an unreadable revision keys its lock entry into the apps that reach it", ctx do
    dep!(Path.join(ctx.root, "deps/dep"))
    umbrella!(ctx.root, String.duplicate("f", 40))
    bump = lock(dep: git_entry(String.duplicate("e", 40)), jason: hex_entry("1.0.0"))

    assert after_bump(ctx, :module, bump) == [
             "1 of 3 test files selected",
             "  apps/one/test/one_test.exs  <- no recorded pass"
           ]
  end
end
