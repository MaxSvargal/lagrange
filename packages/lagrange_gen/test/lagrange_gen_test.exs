defmodule LagrangeGenTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  @router """
  defmodule TestWeb.Router do
    use Phoenix.Router

    scope "/", TestWeb do
      pipe_through :browser

      get "/", PageController, :home
    end
  end
  """

  @controller """
  defmodule TestWeb.PageController do
    use TestWeb, :controller

    @paths %{"home" => "/"}

    def home(conn, _params), do: conn |> page("home") |> render(:home)

    defp page(conn, page), do: conn
  end
  """

  @live """
  defmodule TestWeb.Live do
    @paths %{"home" => "/"}
  end
  """

  @page_data """
  defmodule TestWeb.PageData do
    def load(page, visitor_id) do
      %{page: page, errors: %{}, values: %{}}
    end
  end
  """

  @home "<main>\n  <h1>Home</h1>\n</main>\n"

  defp project(:site) do
    test_project(
      files: %{
        "lib/test_web/router.ex" => @router,
        "lib/test_web/page_data.ex" => @page_data,
        "lib/test_web/controllers/page_controller.ex" => @controller,
        "lib/test_web/controllers/page_html/home.html.heex" => @home
      }
    )
  end

  defp project(:app) do
    test_project(
      files: %{
        "lib/test_web/router.ex" => @router,
        "lib/test_web/live.ex" => @live,
        "lib/test_web/page_data.ex" => @page_data,
        "lib/test_web/controllers/page_html/home.html.heex" => @home
      }
    )
  end

  defp gen(igniter, task, argv),
    do: Igniter.compose_task(igniter, "lagrange_gen.gen." <> task, argv)

  defp located(igniter, module) do
    {:ok, {_igniter, source, _zipper}} = Igniter.Project.Module.find_module(igniter, module)
    Rewrite.Source.get(source, :content)
  end

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  test "names a path, a table and a label the way the pages and the domain do" do
    assert LagrangeApp.Naming.page_slug("/") == "home"
    assert LagrangeApp.Naming.page_slug("/team/new") == "team_new"
    assert LagrangeApp.Naming.table("Task") == "tasks"
    assert LagrangeApp.Naming.table("Category") == "categories"
    assert LagrangeApp.Naming.table("Box") == "boxes"
    assert LagrangeGen.humanize("rename_task") == "Rename task"
  end

  test "a name in code reads hyphens as underscores and refuses what would not compile" do
    assert LagrangeGen.identifier!("rename-task") == "rename_task"
    assert LagrangeGen.identifier!("priority2") == "priority2"

    for name <- ["2fa", "Priority", "rename task", "end", ""] do
      assert_raise Mix.Error, ~r/cannot be a name in code/, fn ->
        LagrangeGen.identifier!(name)
      end
    end
  end

  test "each generator stops on a name that would not compile" do
    assert_raise Mix.Error, ~r/"2fa" cannot be a name/, fn ->
      project(:site) |> gen("page", ["/2fa"])
    end

    assert_raise Mix.Error, ~r/"9lives" cannot be a name/, fn ->
      project(:site) |> gen("field", ["Task", "9lives:integer"])
    end

    igniter =
      project(:site) |> gen("operation", ["rename-task", "--entity", "Task", "--inputs", "title"])

    assert content(igniter, "lib/test_web/operations.ex") =~
             "def run(:rename_task, params, visitor)"
  end

  test "routes go under the first pipe_through :browser, once" do
    routes = [~s(live "/cart", CartLive), ~s(post "/cart", CartController, :add)]

    igniter =
      project(:site)
      |> LagrangeGen.browser_routes("CartController, :add", routes)

    assert content(igniter, "lib/test_web/router.ex") =~ """
               pipe_through :browser

               live "/cart", CartLive
               post "/cart", CartController, :add

               get "/", PageController, :home
           """

    igniter
    |> apply_igniter!()
    |> LagrangeGen.browser_routes("CartController, :add", routes)
    |> assert_unchanged()
  end

  describe "a page" do
    test "on a site, the controller serves it under its route, with a test that a visitor reaches it" do
      igniter = project(:site) |> gen("page", ["/notes"])

      igniter
      |> assert_creates("lib/test_web/controllers/page_html/notes.html.heex")
      |> assert_creates("test/test_web/pages/notes_test.exs")

      assert content(igniter, "lib/test_web/router.ex") =~
               ~s(get "/notes", PageController, :notes)

      controller = content(igniter, "lib/test_web/controllers/page_controller.ex")
      assert controller =~ "def notes(conn, _params)"
      assert controller =~ ~s("notes" => "/notes")
      assert content(igniter, "test/test_web/pages/notes_test.exs") =~ ~s|assert_path("/notes")|
    end

    test "on an application, it is a LiveView" do
      igniter = project(:app) |> gen("page", ["/notes"])

      assert located(igniter, TestWeb.NotesLive) =~
               ~s|TestWeb.Live.mount("notes", session, socket)|

      assert content(igniter, "lib/test_web/router.ex") =~ ~s(live "/notes", NotesLive)
      assert content(igniter, "lib/test_web/live.ex") =~ ~s("notes" => "/notes")
    end

    test "generated again, changes nothing" do
      for base <- [:site, :app] do
        project(base)
        |> gen("page", ["/notes"])
        |> apply_igniter!()
        |> gen("page", ["/notes"])
        |> assert_unchanged()
      end
    end

    test "with no place for its route, is still written and the gap is named" do
      project(:site)
      |> Igniter.update_file("lib/test_web/router.ex", fn source ->
        Rewrite.Source.update(
          source,
          :content,
          &String.replace(&1, "pipe_through :browser\n", "")
        )
      end)
      |> apply_igniter!()
      |> gen("page", ["/notes"])
      |> assert_creates("lib/test_web/controllers/page_html/notes.html.heex")
      |> assert_has_notice(&(&1 =~ "lib/test_web/router.ex has no place"))
    end
  end

  describe "an operation" do
    test "on a site, posts to a route that exists and is tested filled, blank and per visitor" do
      igniter =
        project(:site)
        |> gen("operation", ["create_task", "--entity", "Task", "--inputs", "title,done"])

      assert content(igniter, "lib/test_web/router.ex") =~
               ~s(post "/actions/create_task", PageController, :create_task)

      assert content(igniter, "lib/test_web/controllers/page_controller.ex") =~
               "def create_task(conn, params), do: submitted(conn, :create_task, params)"

      operations = content(igniter, "lib/test_web/operations.ex")
      assert operations =~ "%{slug: :create_task, entity: Test.Content.Task, kind: :create"
      assert operations =~ "def run(:create_task, params, visitor)"

      form = located(igniter, TestWeb.Forms.CreateTask)
      assert form =~ ~s(action="/actions/create_task")
      assert form =~ ~s(name="_page")

      assert form =~
               ~s|<label for="create_task-done" class={FormStyle.class(:label)}>Done</label>|

      assert content(igniter, "lib/test_web/controllers/page_html/home.html.heex") =~
               "<TestWeb.Forms.CreateTask.form"

      test = content(igniter, "test/test_web/operations/create_task_test.exs")

      assert test =~
               "@inputs Enum.find(TestWeb.Operations.operations(), &(&1.slug == :create_task)).inputs"

      assert test =~ "LagrangeApp.Probe.findings(:create_task)"
      assert test =~ ~S"Enum.any?(submitted, &(&1 in ~w(filled toggle click)))"
      assert test =~ "with each required input of"
      assert test =~ "aimed at another visitor's row"
      assert_creates(igniter, "test/support/samples.ex")
    end

    test "a page that already submits it is left as it was" do
      bound =
        ~s(<main>\n  <form phx-submit="create_task"><input name="title" /></form>\n</main>\n)

      igniter =
        project(:app)
        |> Igniter.update_file("lib/test_web/controllers/page_html/home.html.heex", fn source ->
          Rewrite.Source.update(source, :content, fn _ -> bound end)
        end)
        |> gen("operation", ["create_task", "--entity", "Task", "--inputs", "title"])

      assert content(igniter, "lib/test_web/controllers/page_html/home.html.heex") == bound
    end

    test "an update on an application reads the visitor's rows and forges another visitor's" do
      igniter =
        project(:app)
        |> gen("operation", [
          "rename_task",
          "--entity",
          "Task",
          "--kind",
          "update",
          "--inputs",
          "title"
        ])

      assert content(igniter, "lib/test_web/page_data.ex") =~ "list_tasks_for_visitor(visitor_id"
      assert content(igniter, "lib/test_web/operations.ex") =~ ~s(@not_yours "That record)

      form = located(igniter, TestWeb.Forms.RenameTask)
      assert form =~ ~s(method="post" action="/actions/rename_task")
      assert form =~ ~s(<input type="hidden" name="id")

      test = content(igniter, "test/test_web/operations/rename_task_test.exs")
      assert test =~ "aimed at another visitor's row"
      assert test =~ "LagrangeApp.Probe.findings(:rename_task)"
      refute test =~ "defp filled"
    end

    test "rows that cannot be read leave the page empty and say why in the log" do
      igniter =
        project(:app)
        |> gen("operation", [
          "rename_task",
          "--entity",
          "Task",
          "--kind",
          "update",
          "--inputs",
          "title"
        ])

      source =
        igniter
        |> content("lib/test_web/page_data.ex")
        |> String.replace("TestWeb.PageData", "LagrangeGenTest.UnreadPageData")

      ExUnit.CaptureIO.capture_io(:stderr, fn -> send(self(), Code.compile_string(source)) end)
      assert_received [{page_data, _bytecode}]

      log =
        ExUnit.CaptureLog.capture_log(fn ->
          assert %{tasks: []} = page_data.load("home", "visitor")
        end)

      assert log =~ "page rows could not be read"
      assert log =~ "UndefinedFunctionError"
    end

    test "every generated file parses" do
      for {project, kind} <- [
            site: "create",
            site: "update",
            app: "update",
            app: "delete",
            site: "delete"
          ] do
        igniter =
          project(project)
          |> gen("operation", [
            "op_#{kind}",
            "--entity",
            "Task",
            "--kind",
            kind,
            "--inputs",
            "title"
          ])

        for source <- Rewrite.sources(igniter.rewrite),
            source.from == :string,
            Path.extname(source.path) in ~w(.ex .exs) do
          path = source.path

          assert {:ok, _ast} = Code.string_to_quoted(content(igniter, path)),
                 "#{project} #{kind}: #{path}"
        end
      end
    end

    test "a second one joins the first in the operations map, with no gap named" do
      igniter =
        project(:site)
        |> gen("operation", ["create_task", "--entity", "Task", "--inputs", "title"])
        |> apply_igniter!()
        |> gen("operation", ["create_note", "--entity", "Note", "--inputs", "title"])

      operations = content(igniter, "lib/test_web/operations.ex")
      assert operations =~ "%{slug: :create_note,"
      assert operations =~ "%{slug: :create_task,"

      refute Enum.any?(igniter.notices, &(&1 =~ "operations.ex has no place"))
    end

    test "generated again, changes nothing" do
      argv = ["rename_task", "--entity", "Task", "--kind", "update", "--inputs", "title"]

      for base <- [:site, :app] do
        project(base)
        |> gen("operation", argv)
        |> apply_igniter!()
        |> gen("operation", argv)
        |> assert_unchanged()
      end
    end
  end

  test "an acceptance test starts on its page and names no selector" do
    igniter = project(:app) |> gen("acceptance", ["adding_a_task"])

    test = content(igniter, "test/acceptance/adding_a_task_test.exs")
    assert test =~ ~s|visit("/")|
    assert test =~ ~s(test "Adding a task")
    refute test =~ "#"
  end
end
