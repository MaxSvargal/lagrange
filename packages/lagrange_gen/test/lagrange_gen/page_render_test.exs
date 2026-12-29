defmodule LagrangeGen.PageRenderTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  alias LagrangeGen.Plan

  @router """
  defmodule TestWeb.Router do
    use Phoenix.Router

    scope "/", TestWeb do
      pipe_through :browser

      live "/", HomeLive
    end
  end
  """

  @page_data """
  defmodule TestWeb.PageData do
    def load(page, visitor_id) do
      %{page: page, errors: %{}, values: %{}}
    end
  end
  """

  defp live_project do
    test_project(
      files: %{
        "lib/test_web/router.ex" => @router,
        "lib/test_web/live.ex" => ~s(defmodule TestWeb.Live do\n  @paths %{"home" => "/"}\nend\n),
        "lib/test_web/page_data.ex" => @page_data,
        "lib/test_web/controllers/page_html/home.html.heex" =>
          "<main>\n  <h1>Home</h1>\n</main>\n"
      }
    )
  end

  defp gen(igniter, task, argv),
    do: Igniter.compose_task(igniter, "lagrange_gen.gen." <> task, argv)

  defp content(igniter, path) do
    igniter = Igniter.include_existing_file(igniter, path)
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  describe "a page can be a website page in a web app" do
    test "a plain /jobs page in a live application is routed to a controller and its form posts (S1)" do
      igniter =
        live_project()
        |> gen("page", ["/jobs", "--render", "plain"])
        |> gen("page", ["/board"])
        |> gen("operation", [
          "apply",
          "--entity",
          "Application",
          "--inputs",
          "name",
          "--page",
          "/jobs"
        ])
        |> gen("operation", [
          "create_note",
          "--entity",
          "Note",
          "--inputs",
          "title",
          "--page",
          "/board"
        ])

      router = content(igniter, "lib/test_web/router.ex")
      assert router =~ ~s(get "/jobs", PageController, :jobs)
      assert router =~ ~s(live "/board", BoardLive)
      assert router =~ ~s(live "/", HomeLive)
      assert router =~ ~s(post "/actions/apply", PageController, :apply)
      refute router =~ ~s(post "/actions/create_note")

      controller = content(igniter, "lib/test_web/controllers/page_controller.ex")
      assert controller =~ "def jobs(conn, _params)"
      assert controller =~ "def apply(conn, params), do: submitted(conn, :apply, params)"
      assert controller =~ ~s("jobs" => "/jobs")
      assert controller =~ "redirect(conn, to: back_to(params))"
      assert {:ok, _ast} = Code.string_to_quoted(controller)

      apply_form = content(igniter, "lib/test_web/forms/apply.ex")
      assert apply_form =~ ~s(method="post" action="/actions/apply")
      refute apply_form =~ "phx-submit"

      note_form = content(igniter, "lib/test_web/forms/create_note.ex")
      assert note_form =~ ~s(phx-submit="create_note")
    end

    test "a render other than plain or live stops the generator" do
      assert_raise Mix.Error, ~r/--render is plain or live/, fn ->
        live_project() |> gen("page", ["/jobs", "--render", "static"])
      end
    end

    test "the plan's builders choose each operation's form by its page" do
      plan =
        Plan.new(%{
          "render" => "live",
          "entities" => [
            %{"name" => "Application", "fields" => [%{"name" => "name", "type" => "string"}]}
          ],
          "pages" => [%{"path" => "/"}, %{"path" => "/jobs", "render" => "plain"}],
          "operations" => [
            %{
              "slug" => "apply",
              "entity" => "Application",
              "kind" => "create",
              "inputs" => ["name"],
              "page" => "/jobs"
            },
            %{
              "slug" => "add_application",
              "entity" => "Application",
              "kind" => "create",
              "inputs" => ["name"],
              "page" => "/"
            }
          ]
        })

      files = Plan.render(plan, app: "test")

      assert files["lib/test_web/forms/apply.ex"] =~ ~s(action="/actions/apply")
      assert files["lib/test_web/forms/add_application.ex"] =~ ~s(phx-submit="add_application")
      assert Plan.page_render(plan, "/jobs") == "plain"
      assert Plan.page_render(plan, "/") == "live"
      assert Plan.page_render(%{plan | render: "plain"}, "/") == "plain"
    end

    test "a web app's unmarked page that submits nothing is served plain" do
      plan =
        Plan.new(%{
          "render" => "live",
          "pages" => [
            %{"path" => "/"},
            %{"path" => "/pricing"},
            %{"path" => "/board", "render" => "live"}
          ],
          "operations" => [
            %{"slug" => "add", "entity" => "Deal", "kind" => "create", "page" => "/"}
          ]
        })
        |> Plan.with_page_renders()

      assert Enum.map(plan.pages, &Plan.page_render(plan, &1["path"])) == ~w(live plain live)
      assert Plan.with_page_renders(%{plan | render: "plain"}).pages == plan.pages
    end
  end

  @session Plug.Session.init(store: :cookie, key: "_return", signing_salt: "return")

  setup_all do
    source =
      LagrangeGen.PageController.source(ReturnWeb)
      |> String.replace(
        ~r/\nend\n\z/,
        """

          def home(conn, _params), do: conn |> page("home") |> text("ok")
          def add(conn, params), do: submitted(conn, :add, params)
        end
        """
      )
      |> String.replace("@paths %{}", ~s(@paths %{"home" => "/", "jobs" => "/jobs"}))

    Code.compile_string("""
    defmodule ReturnWeb do
      def controller do
        quote do
          use Phoenix.Controller, formats: [:html]
          import Plug.Conn
        end
      end

      defmacro __using__(which), do: apply(__MODULE__, which, [])
    end

    defmodule ReturnWeb.PageData do
      def load(page, _visitor), do: %{page: page, errors: %{}, values: %{}}
    end

    defmodule ReturnWeb.Operations do
      def operation("add"), do: {:ok, :add}
      def values(params), do: Map.take(params, ["name"])

      def submit(:add, %{"name" => ""}, _visitor), do: {:refused, %{"name" => "can't be blank"}}
      def submit(:add, _params, _visitor), do: :ok
    end
    """)

    Code.compile_string(source)
    :ok
  end

  defp request(method, path, params \\ %{}) do
    Plug.Test.conn(method, path, params)
    |> Map.put(:secret_key_base, String.duplicate("a", 64))
    |> Plug.Test.init_test_session(%{})
    |> Plug.Session.call(@session)
    |> Plug.Conn.fetch_session()
    |> Phoenix.Controller.fetch_flash()
  end

  defp controller, do: Module.concat(ReturnWeb, PageController)

  defp submit(params) do
    conn = request(:post, "/actions/add", params)
    controller().add(conn, conn.params)
  end

  describe "a submitted form returns to its whole address (platform/FR-239)" do
    @tag scenario: "platform/FR-239/S1"
    test "a searched list stays searched after a saved and a refused submission (S1)" do
      page = request(:get, "/?page=2&q=milk") |> controller().home(%{})
      assert page.assigns.return_to == "/?page=2&q=milk"

      for name <- ["milk", ""] do
        sent = submit(%{"name" => name, "_page" => "home", "_return" => page.assigns.return_to})
        assert Plug.Conn.get_resp_header(sent, "location") == ["/?page=2&q=milk"]
      end
    end

    @tag scenario: "platform/FR-239/S2"
    test "the plain form carries its address, the live form does not and its page stays put (S2)" do
      operation = %{
        kind: :create,
        slug: "add",
        table: "rows",
        inputs: ["name"],
        entity: "Row",
        files: []
      }

      plain = LagrangeGen.Forms.component(ReturnWeb, :site, operation)
      live = LagrangeGen.Forms.component(ReturnWeb, :app, operation)

      assert plain =~ ~s(<input type="hidden" name="_return" value={@return_to} />)
      refute live =~ "_return"
      assert LagrangeGen.Forms.call(ReturnWeb, operation) =~ "return_to={assigns[:return_to]}"

      page = live_project() |> gen("page", ["/board"]) |> content("lib/test_web/board_live.ex")

      assert page =~ "TestWeb.Live.submitted(event, params, socket)"
      refute page =~ ~r/push_(patch|navigate)|redirect\(/
    end

    @tag scenario: "platform/FR-239/S3"
    test "an address on another host or one the application does not serve is not followed (S3)" do
      for return <- ["//elsewhere.example/", "/not-served?q=1", "https://elsewhere.example/", ""] do
        sent = submit(%{"name" => "milk", "_page" => "jobs", "_return" => return})
        assert Plug.Conn.get_resp_header(sent, "location") == ["/jobs"]
      end
    end
  end
end
