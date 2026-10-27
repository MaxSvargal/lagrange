defmodule LagrangeAdminWeb.RunScreensTest.Raising do
  @behaviour LagrangeAdminWeb.RunSection

  @impl true
  def load(_run, _actor), do: raise("the section's store is down")

  @impl true
  def render(_assigns), do: raise("never drawn")
end

defmodule LagrangeAdminWeb.RunScreensTest.Drawn do
  @behaviour LagrangeAdminWeb.RunSection
  use Phoenix.Component

  @impl true
  def load(_run, _actor), do: {:ok, %{}}

  @impl true
  def render(assigns), do: ~H"<p>drawn for {@run.id}</p>"
end

defmodule LagrangeAdminWeb.RunScreensTest do
  @moduledoc """
  The run screens (`admin-console/FR-010`, `FR-011`, `agents/FR-250`):

    * the thread list shows each thread's runs and how its latest ended, and
      filters on that outcome;
    * a thread's page lists its runs, each opening its run page, and its
      messages with their fates, and records the operator's read;
    * the browser error list shows a Studio error, which no run owns, with no
      run link, and filters by source;
    * the performance page reads "no data" for a period with nothing in it,
      and a rate once runs exist.

  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  require Ash.Query

  alias Lagrange.Operators.AuditEvent

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  defp run_in(state, opts) do
    {tenant, scope} = Lagrange.Engine.Test.Generators.Tenancy.tenant_with_scope()
    run = Lagrange.Engine.Test.Generators.Engine.run(scope: scope)
    thread = Ash.get!(Lagrange.Engine.Thread, run.thread_id, authorize?: false)
    thread = Ash.Seed.update!(thread, %{title: opts[:title]})

    run =
      if state == :failed,
        do: Ash.Seed.update!(run, %{state: :failed, terminal_cause: :execution_failed}),
        else: run

    %{tenant: tenant, scope: scope, thread: thread, run: run}
  end

  @tag subject: "LagrangeAdminWeb.ThreadLive/the-thread-list-filters-on-how-the"
  test "the thread list filters on how the latest run ended", %{conn: conn} do
    run_in(:failed, title: "Failing storefront")
    run_in(:running, title: "Busy blog")

    {:ok, _view, html} = live(conn, "/threads")
    assert html =~ "Failing storefront"
    assert html =~ "Busy blog"

    {:ok, _view, html} = live(conn, "/threads?filters[last_run_state]=failed")
    assert html =~ "Failing storefront"
    refute html =~ "Busy blog"
  end

  @tag subject: "LagrangeAdminWeb.ThreadLive.Page/a-thread-s-page-lists-its-runs"
  test "a thread's page lists its runs and messages, and records the read", %{conn: conn} do
    %{tenant: tenant, thread: thread, run: run} =
      run_in(:failed, title: "Checkout rework")

    Ash.Seed.seed!(Lagrange.Engine.Message, %{
      tenant_id: tenant.id,
      thread_id: thread.id,
      run_id: run.id,
      body: "make the cart sticky",
      addressee_kind: :role,
      fate: :undelivered
    })

    {:ok, view, html} = live(conn, "/threads/#{thread.id}")

    assert html =~ "Checkout rework"
    assert has_element?(view, "#messages", "make the cart sticky")
    assert has_element?(view, "#messages .badge-error", "undelivered")

    {:ok, _run_view, run_html} =
      view
      |> element("#runs a[href='/runs/#{run.id}']")
      |> render_click()
      |> follow_redirect(conn)

    assert run_html =~ ~s(id="run-outcome")

    reads =
      AuditEvent
      |> Ash.Query.filter(tenant_id == ^tenant.id and action == "read")
      |> Ash.read!(authorize?: false)
      |> Enum.map(& &1.target_id)
      |> Enum.sort()

    assert reads == ["/runs/#{run.id}", "/threads/#{thread.id}"]
  end

  @tag subject: "LagrangeAdminWeb.RunLive.Page/an-unknown-run-or-thread-sends-the"
  test "an unknown run or thread sends the operator back to the list", %{conn: conn} do
    missing = Ecto.UUID.generate()

    assert {:error, {:live_redirect, %{to: "/threads"}}} = live(conn, "/runs/#{missing}")
    assert {:error, {:live_redirect, %{to: "/threads"}}} = live(conn, "/threads/#{missing}")
  end

  @tag subject: "LagrangeAdminWeb.ClientErrorLive/a-studio-error-has-no-run-to"
  test "a Studio error has no run to link to, and the list filters by source", %{conn: conn} do
    %{scope: scope, run: run} = run_in(:running, title: "Errors")

    report = fn source, message, run_id ->
      Lagrange.Engine.report_client_error!(
        %{source: source, message: message, page_url: "/", run_id: run_id, count: 1, dropped: 0},
        scope: scope
      )
    end

    report.(:studio, "Hook crashed in composer", nil)
    report.(:render, "Uncaught Error: chart", run.id)

    {:ok, view, _html} = live(conn, "/client-errors")
    assert has_element?(view, "table tbody tr", "Hook crashed in composer")
    refute has_element?(view, "table tbody tr a", "Hook crashed in composer")
    assert has_element?(view, "table tbody tr a[href='/runs/#{run.id}']")

    {:ok, _view, html} = live(conn, "/client-errors?filters[source]=studio")
    assert html =~ "Hook crashed in composer"
    refute html =~ "Uncaught Error: chart"
  end

  @tag subject: "LagrangeAdminWeb.RunLive.Page/an-empty-period-reads-no-data-a"
  test "an empty period reads no data; a period with runs reads a rate", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/performance?period=24h")
    render_async(view, Lagrange.Engine.Performance.timeout())
    assert has_element?(view, "#run-figures td[data-figure='success']", "no data")

    assert has_element?(
             view,
             "#role-figures [data-role='say'] td[data-figure='retry']",
             "no data"
           )

    %{run: run} = run_in(:running, title: "Measured")
    Ash.Seed.update!(run, %{state: :completed, terminal_cause: :ok})

    {:ok, view, _html} = live(conn, "/performance?period=24h")

    render_async(view, Lagrange.Engine.Performance.timeout())
    assert has_element?(view, "#run-figures td[data-figure='success']", "100.0%")
  end

  @tag subject: "LagrangeAdminWeb.PerformanceLive/a-failed-read-shows-in-its-section"
  test "a failed read shows in its section and the page stays up", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/performance?period=24h")
    assert has_element?(view, "#run-figures", "Loading")
    render_async(view, Lagrange.Engine.Performance.timeout())

    Lagrange.Platform.TestRepo.query!("SET LOCAL search_path TO pg_catalog")
    view |> element("a", "Last 7 days") |> render_click()
    render_async(view, Lagrange.Engine.Performance.timeout())

    for section <- ~w(run-figures role-figures stage-figures),
        do: assert(has_element?(view, "##{section} .text-error"))

    assert has_element?(view, "#performance")
  end

  @tag criterion: "admin-console/FR-059"
  @tag subject: "LagrangeAdminWeb.RunSection/a-section-whose-load-raises-is-logged-and"
  test "a section whose load raises is logged and draws as failed, and the page draws on",
       %{conn: conn} do
    %{run: run} = run_in(:running, title: "Sections")
    section = %LagrangeAdminWeb.ProductAdmin.Section{name: :broken, module: __MODULE__.Raising}

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert %{name: :broken, failed?: true, html: nil, report: nil} =
                 LagrangeAdminWeb.RunSection.draw(section, run, nil)
      end)

    assert log =~ "the section's store is down"

    drawn = %LagrangeAdminWeb.ProductAdmin.Section{name: :drawn, module: __MODULE__.Drawn}
    assert %{failed?: false, html: html} = LagrangeAdminWeb.RunSection.draw(drawn, run, nil)
    assert Phoenix.HTML.safe_to_string(html) == "<p>drawn for #{run.id}</p>"

    {:ok, view, _html} = live(conn, "/runs/#{run.id}")
    render_async(view)
    assert has_element?(view, "[id^=event-]")
    refute has_element?(view, "[data-section-failed]")
  end
end
