defmodule Gatehouse.Tests.ClosureTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Fixture
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @a "test/shop/hosting/a_test.exs"
  @tests ~w(test/shop/hosting/a_test.exs test/shop/hosting/c_test.exs test/shop/engine/store_test.exs)

  setup do
    root = Fixture.write!("closure_project", "closure")
    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root, store: Path.join(root, ".store/shop-test-passes")}
  end

  defp closure(root, test), do: Closure.closure(root, test, ports: Fixture.ports())
  defp affected(root, changed), do: Closure.affected(root, changed, ports: Fixture.ports())

  defp selected(root, changed),
    do: root |> affected(changed) |> Enum.map(&elem(&1, 0)) |> Enum.sort()

  defp key(root, test), do: Closure.key(root, test, ports: Fixture.ports())
  defp unpassed(root, store), do: Closure.unpassed(root, store, ports: Fixture.ports())

  describe "the closure" do
    test "holds what a test references, transitively, and nothing else", %{root: root} do
      closure = closure(root, @a)

      assert @a in closure
      assert "lib/shop/hosting/a.ex" in closure
      assert "lib/shop/hosting/b.ex" in closure
      refute "lib/shop/hosting/c.ex" in closure
    end

    test "crosses a port to its configured fake and not its real adapter", %{root: root} do
      closure = closure(root, "test/shop/engine/store_test.exs")

      assert "lib/shop/engine/store.ex" in closure
      assert "dev/fakes/engine/store/fake.ex" in closure
      refute "lib/shop/release/ports/store.ex" in closure
      refute "lib/shop/hosting/c.ex" in closure
    end

    test "holds the configured globals and the project's own mix.exs and helper", %{root: root} do
      File.write!(Path.join(root, "mix.exs"), "defmodule Shop.MixProject do\nend\n")
      closure = closure(root, "test/shop/hosting/c_test.exs")

      for global <- ~w(config/config.exs config/test.exs
                       priv/repo/migrations/20260101000000_init.exs mix.exs) do
        assert global in closure, "#{global} is missing from the closure"
      end

      refute "mix.lock" in closure
    end

    test "a literal naming a project file or a glob of them is an edge to those files",
         %{root: root} do
      File.write!(Path.join(root, "docs/rules.ceiling"), "1\n")

      File.write!(
        Path.join(root, "lib/shop/hosting/d.ex"),
        ~s|defmodule Shop.Hosting.D do\n  def go, do: {"docs/rules.ceiling", "docs/*.md", "/no/such.txt"}\nend\n|
      )

      File.write!(
        Path.join(root, "test/shop/hosting/d_test.exs"),
        ~s|defmodule Shop.Hosting.DTest do\n  use ExUnit.Case\n  test "d", do: Shop.Hosting.D.go()\nend\n|
      )

      closure = closure(root, "test/shop/hosting/d_test.exs")

      assert "docs/rules.ceiling" in closure
      assert "docs/readme.md" in closure
      refute "docs/readme.md" in closure(root, "test/shop/hosting/c_test.exs")
    end

    test "a literal that is no valid glob is no edge", %{root: root} do
      File.write!(
        Path.join(root, "lib/shop/hosting/d.ex"),
        ~s|defmodule Shop.Hosting.D do\n  def go, do: {"docs/{*.md", "docs/rules.ceiling"}\nend\n|
      )

      File.write!(Path.join(root, "docs/rules.ceiling"), "1\n")

      File.write!(
        Path.join(root, "test/shop/hosting/d_test.exs"),
        ~s|defmodule Shop.Hosting.DTest do\n  use ExUnit.Case\n  test "d", do: Shop.Hosting.D.go()\nend\n|
      )

      closure = closure(root, "test/shop/hosting/d_test.exs")

      assert "docs/rules.ceiling" in closure
      refute "docs/readme.md" in closure
    end

    test "a guards line naming a directory above the test selects it on an edit of any file there",
         %{root: root} do
      skill = Path.join(root, "priv/skills/lead/references")
      File.mkdir_p!(skill)
      File.write!(Path.join(skill, "tools.md"), "Tools.\n")

      File.write!(
        Path.join(root, "test/shop/hosting/e_test.exs"),
        ~s|defmodule Shop.Hosting.ETest do\n  use ExUnit.Case\n  # guards: priv/skills\n  test "e", do: :ok\nend\n|
      )

      File.write!(
        Path.join(root, "test/shop/hosting/f_test.exs"),
        ~s|defmodule Shop.Hosting.FTest do\n  use ExUnit.Case\n  # guards: the shop rule and priv/skills\n  test "f", do: :ok\nend\n|
      )

      assert "priv/skills/lead/references/tools.md" in closure(
               root,
               "test/shop/hosting/e_test.exs"
             )

      assert selected(root, ["priv/skills/lead/references/tools.md"]) == [
               "test/shop/hosting/e_test.exs"
             ]
    end

    test "reads the serial tag from the configuration", %{root: root} do
      graph = Closure.build(root, ports: Fixture.ports())
      refute Closure.machine_global?(graph, "test/shop/hosting/c_test.exs")

      File.write!(
        Path.join(root, ".gatehouse.exs"),
        "[tests: [tests: [\"test/**/*_test.exs\"], serial_tags: [:machine_global]]]\n"
      )

      graph = Closure.build(root, ports: Fixture.ports())
      assert Closure.machine_global?(graph, "test/shop/hosting/c_test.exs")
      assert Closure.shares_the_machine?(graph, "test/shop/hosting/c_test.exs")
      refute Closure.machine_global?(graph, @a)
    end

    @tag scenario: "testing/FR-001/S7"
    test "the module-level closure holds the files of a module's other functions",
         %{root: root} do
      File.write!(
        Path.join(root, "lib/shop/hosting/a.ex"),
        "defmodule Shop.Hosting.A do\n  def go, do: :ok\n  def g, do: Shop.Hosting.B.go()\nend\n"
      )

      assert "lib/shop/hosting/b.ex" in Closure.closure(root, @a,
               mode: :module,
               ports: Fixture.ports()
             )

      store = Path.join(root, ".store/shop-test-passes")
      Gatehouse.CodeLinksFixture.record(root, store)

      refute "lib/shop/hosting/b.ex" in Closure.closure(root, @a,
               mode: :node,
               store: store,
               ports: Fixture.ports()
             )
    end
  end

  describe "the selection" do
    test "a change to a module selects the test that loads it and no other", %{root: root} do
      assert selected(root, ["lib/shop/hosting/b.ex"]) == [@a]
    end

    test "a change under config selects every test file", %{root: root} do
      assert selected(root, ["config/test.exs"]) == Enum.sort(@tests)
    end

    test "a change to a document selects nothing", %{root: root} do
      assert selected(root, ["docs/readme.md"]) == []
    end

    test "each selected test names a changed file in its closure", %{root: root} do
      assert affected(root, ["lib/shop/hosting/b.ex", "docs/readme.md"]) ==
               [{@a, "lib/shop/hosting/b.ex"}]
    end

    test "a route names its module relative to the router scope's alias", %{root: root} do
      File.mkdir_p!(Path.join(root, "lib/shop_web"))

      File.write!(Path.join(root, "lib/shop_web/router.ex"), """
      defmodule ShopWeb.Router do
        scope "/", ShopWeb do
          live "/studio", Live.StudioLive, :index

          scope "/admin", Admin, as: :admin do
            live "/", PanelLive, :index
          end

          scope "/", alias: false do
            live "/other", Live.OtherLive, :index
          end
        end
      end
      """)

      for {file, module} <- [
            {"live/studio_live.ex", "ShopWeb.Live.StudioLive"},
            {"live/other_live.ex", "ShopWeb.Live.OtherLive"},
            {"admin/panel_live.ex", "ShopWeb.Admin.PanelLive"}
          ] do
        path = Path.join([root, "lib/shop_web", file])
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, "defmodule #{module} do\nend\n")
      end

      studio = "test/shop_web/studio_test.exs"
      File.mkdir_p!(Path.join(root, "test/shop_web"))

      File.write!(Path.join(root, studio), """
      defmodule ShopWeb.StudioTest do
        use ExUnit.Case
        test "mounts", do: assert(ShopWeb.Router)
      end
      """)

      assert studio in selected(root, ["lib/shop_web/live/studio_live.ex"])
      assert studio in selected(root, ["lib/shop_web/admin/panel_live.ex"])
      refute studio in selected(root, ["lib/shop_web/live/other_live.ex"])
    end
  end

  describe "recorded passes" do
    test "a file whose closure is unchanged since its pass is not selected", ctx do
      :ok = Store.record(ctx.store, key(ctx.root, @a))
      refute @a in unpassed(ctx.root, ctx.store)
    end

    test "a change outside the closure keeps the key", ctx do
      before = key(ctx.root, @a)

      File.write!(
        Path.join(ctx.root, "lib/shop/hosting/c.ex"),
        "defmodule Shop.Hosting.C do\nend\n"
      )

      assert key(ctx.root, @a) == before

      File.write!(
        Path.join(ctx.root, "lib/shop/hosting/b.ex"),
        "defmodule Shop.Hosting.B do\nend\n"
      )

      refute key(ctx.root, @a) == before
    end

    test "a file with no recorded pass is selected again", ctx do
      refute Store.passed?(ctx.store, key(ctx.root, @a))
      assert @a in unpassed(ctx.root, ctx.store)
    end

    test "a second tree with the same contents shares the pass", ctx do
      other = Fixture.write!("closure_project", "closure-other")
      on_exit(fn -> File.rm_rf!(other) end)

      :ok = Store.record(ctx.store, key(ctx.root, @a))

      assert key(other, @a) == key(ctx.root, @a)
      refute @a in unpassed(other, ctx.store)
    end

    test "a failure under a key that has a recorded pass is a miss", ctx do
      passed = key(ctx.root, @a)
      :ok = Store.record(ctx.store, passed)

      assert Store.misses(ctx.store, [passed, "never-recorded"]) == [passed]
    end

    test "skips, durations and the scan cache sit beside the store under its prefix", ctx do
      assert Store.skipped_dir(ctx.store) ==
               Path.join(Path.dirname(ctx.store), "shop-test-skipped")

      assert Store.beside(ctx.store, "steady") ==
               Path.join(Path.dirname(ctx.store), "shop-test-steady")
    end
  end
end
