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

  describe "design/FR-369: a page can be a website page in a web app" do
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
end
