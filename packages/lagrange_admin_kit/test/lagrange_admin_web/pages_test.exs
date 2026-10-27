defmodule LagrangeAdminWeb.PagesTest do
  @moduledoc """
  `admin-console/FR-058`: every admin page is mounted and listed once.
  `admin-console/FR-059`: a product's admin declaration is checked when it
  compiles.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LagrangeAdminWeb.Pages
  alias LagrangeAdminWeb.ProductAdmin.Page
  alias LagrangeAdminWeb.ProductAdmin.Section
  alias LagrangeAdminWeb.ProductAdmin.Validate

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  defp sidebar_paths(html) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query("li[data-sidebar-item] a")
    |> Enum.flat_map(&LazyHTML.attribute(&1, "href"))
  end

  defp declared_paths do
    for page <- Pages.all(), Map.get(page, :nav?, true), do: page.path
  end

  @tag criterion: "admin-console/FR-058/S1"
  @tag subject: "LagrangeAdminWeb.HomeLive/each-sidebar-entry-opens-its-page-and"
  test "each sidebar entry opens its page and the entries are the declared pages", ctx do
    {:ok, _view, html} = live(ctx.conn, "/")

    paths = sidebar_paths(html)
    assert Enum.sort(paths) == Enum.sort(declared_paths())
    assert paths == Enum.uniq(paths)

    for path <- paths do
      {:ok, view, _html} = live(ctx.conn, "/")

      assert {:error, {:live_redirect, %{to: ^path}}} =
               view
               |> element(~s(li[data-sidebar-item] a[href="#{path}"]))
               |> render_click()

      assert {:ok, _page, page_html} = live(ctx.conn, path)
      assert path in sidebar_paths(page_html)
    end
  end

  @tag criterion: "admin-console/FR-058/S1"
  @tag subject: "LagrangeAdminWeb.Pages/the-router-mounts-every-declared-liveresource-at"
  test "the router mounts every declared LiveResource at its path" do
    for page <- Pages.live_resources() do
      index = Module.concat([LagrangeAdminWeb, page.live_resource, Index])

      assert %{phoenix_live_view: {^index, :index, _, _}} =
               Phoenix.Router.route_info(LagrangeAdminKit.Router, "GET", page.path, "localhost")
    end
  end

  @tag criterion: "admin-console/FR-058/S2"
  @tag subject: "LagrangeAdminWeb.Pages/a-liveresource-with-no-pages-entry-fails"
  test "a LiveResource with no Pages entry fails compilation and names the module" do
    source = """
    defmodule AxonnAdminWeb.UndeclaredLive do
      use LagrangeAdminWeb.LiveResource

      backpex do
        resource Lagrange.Billing.Plan
        layout {LagrangeAdminWeb.AdminLayout, :admin}
        singular_name "Plan"
        plural_name "Plans"

        fields do
          field :key
        end
      end
    end
    """

    message = undeclared_live_resource(source)
    assert message =~ "AxonnAdminWeb.UndeclaredLive"
    assert message =~ "LagrangeAdminWeb.Pages"
  end

  defp undeclared_live_resource(source) do
    ExUnit.CaptureLog.capture_log(fn ->
      {_pid, ref} = spawn_monitor(fn -> Code.compile_string(source) end)
      assert_receive {:DOWN, ^ref, :process, _, {%ArgumentError{message: message}, _}}, 30_000
      send(self(), {:message, message})
    end)

    assert_received {:message, message}
    message
  end

  defp page(path, opts \\ []),
    do: struct!(Page, [path: path, label: path, icon: "hero-gift"] ++ opts)

  defp section(name, module), do: %Section{name: name, module: module}

  defp assert_raised_as_value(message, errors) do
    for {_kind, text} <- errors, do: assert(message =~ text)
  end

  defp compile_error(source) do
    ExUnit.CaptureIO.capture_io(:stderr, fn -> Code.compile_string(source, "fixture_admin.ex") end)
  end

  @tag criterion: "admin-console/FR-059"
  @tag subject: "LagrangeAdminWeb.ProductAdmin/a-page-at-a-platform-page-s-path"
  test "a page at a platform page's path fails to compile, naming the path and the file" do
    message =
      compile_error("""
      defmodule LagrangeAdminWeb.PagesTest.TakesTenants do
        use LagrangeAdminWeb.ProductAdmin

        pages do
          page "/tenants", label: "Tenants", icon: "hero-building-office-2"
          page "/promos", label: "Promos", icon: "hero-gift", group: :nowhere
          page "/promos", label: "Promos", icon: "hero-gift", group: :catalog
        end
      end
      """)

    assert message =~ "/tenants"
    assert message =~ "platform page"
    assert message =~ "page /promos's group :nowhere is not one of"
    assert message =~ "page /promos is declared twice"
    assert message =~ "fixture_admin.ex"

    errors =
      Validate.errors(%{
        pages: [
          page("/tenants"),
          page("/promos", group: :nowhere),
          page("/promos", group: :catalog)
        ]
      })

    assert [:platform_path, :unknown_group, :duplicate_page] == Enum.map(errors, &elem(&1, 0))
    assert_raised_as_value(message, errors)
  end

  @tag criterion: "admin-console/FR-059"
  @tag subject: "LagrangeAdminWeb.ProductAdmin/a-declaration-naming-a-missing-module-fails"
  test "a declaration naming a missing module fails to compile, naming it" do
    message =
      compile_error("""
      defmodule LagrangeAdminWeb.PagesTest.Missing do
        use LagrangeAdminWeb.ProductAdmin

        run_sections do
          section :build, AxonnAdminWeb.Product.NoSuchSection
        end
      end
      """)

    assert message =~ "AxonnAdminWeb.Product.NoSuchSection"
    assert message =~ "fixture_admin.ex"

    errors =
      Validate.errors(%{
        run_sections: [section(:build, AxonnAdminWeb.Product.NoSuchSection)],
        pages: [page("/promos", live_resource: AxonnAdminWeb.ElsewhereLive)]
      })

    assert [:missing_module, :missing_module, :outside_product] == Enum.map(errors, &elem(&1, 0))
    assert_raised_as_value(message, Enum.filter(errors, &(elem(&1, 1) =~ "run section")))
  end

  @tag criterion: "admin-console/FR-059"
  @tag subject: "LagrangeAdminWeb.ProductAdmin/a-tenant-section-under-a-platform-section-s"
  test "a tenant section under a platform section's name fails to compile, naming it" do
    message =
      compile_error("""
      defmodule LagrangeAdminWeb.PagesTest.TakesMembers do
        use LagrangeAdminWeb.ProductAdmin

        tenant_sections do
          section :members, LagrangeAdminWeb.TenantSection
          section :projects, LagrangeAdminWeb.TenantSection
          section :projects, LagrangeAdminWeb.TenantSection
          section :other, LagrangeAdminWeb.TenantSection
        end
      end
      """)

    assert message =~ "tenant section :members is a platform section's name"
    assert message =~ "tenant section :projects is declared twice"
    assert message =~ "(declared in fixture_admin.ex)"
    refute message =~ ":other is declared twice"
    refute message =~ "false (declared in"

    errors =
      Validate.errors(%{
        tenant_sections:
          for(
            name <- [:members, :projects, :projects, :other],
            do: section(name, LagrangeAdminWeb.TenantSection)
          )
      })

    assert [:platform_section, :duplicate_section] == Enum.map(errors, &elem(&1, 0))
    assert_raised_as_value(message, errors)
  end

  @tag criterion: "admin-console/FR-059"
  @tag subject: "LagrangeAdminWeb.LiveResource/a-product-liveresource-its-declaration-leaves-out"
  test "a product LiveResource its declaration leaves out fails compilation, naming it" do
    source = """
    defmodule AxonnAdminWeb.Product.UndeclaredLive do
      use LagrangeAdminWeb.LiveResource

      backpex do
        resource Lagrange.Billing.Plan
        layout {LagrangeAdminWeb.AdminLayout, :admin}
        singular_name "Plan"
        plural_name "Plans"

        fields do
          field :key
        end
      end
    end
    """

    message = undeclared_live_resource(source)
    assert message =~ "AxonnAdminWeb.Product.UndeclaredLive"
    assert message =~ "the product's admin declaration"
  end
end
