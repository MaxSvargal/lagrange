if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Page do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.page /notes --title Notes"
    @moduledoc """
    Adds a page at a path: its template beside the others in
    `controllers/page_html/`, its route, and a test that a visitor reaches it.
    On a LiveView application the page is a LiveView; otherwise the page
    controller serves it. `--render plain` or `--render live` serves this
    page that way whatever the application's default (`design/FR-369`).

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds a page, its route and its test"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :lagrange_gen,
        example: @example,
        positional: [:path],
        schema: [title: :string, render: :string]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      path = "/" <> String.trim(igniter.args.positional.path, "/")
      slug = LagrangeGen.identifier!(LagrangeApp.Naming.page_slug(path))
      title = igniter.args.options[:title] || LagrangeGen.humanize(slug)
      web = LagrangeGen.web(igniter)
      dir = LagrangeGen.web_dir(igniter)

      igniter
      |> LagrangeGen.create_once("#{dir}/controllers/page_html/#{slug}.html.heex", """
      <main>
        <h1>#{title}</h1>
      </main>
      """)
      |> serve(base(igniter), web, dir, path, slug)
      |> LagrangeGen.create_module(
        Module.concat([web, Pages, LagrangeGen.camelize(slug) <> "Test"]),
        """
        defmodule #{inspect(web)}.Pages.#{LagrangeGen.camelize(slug)}Test do
          use #{inspect(web)}.ConnCase, async: true

          import PhoenixTest

          test "a visitor reaches #{path}", %{conn: conn} do
            conn
            |> visit("#{path}")
            |> assert_path("#{path}")
            |> assert_has("h1", text: #{inspect(title)})
          end
        end
        """,
        :test
      )
    end

    defp base(igniter) do
      case igniter.args.options[:render] do
        nil -> LagrangeGen.base(igniter)
        render when render in ~w(plain live) -> LagrangeApp.Naming.base(render)
        other -> Mix.raise("--render is plain or live, not #{inspect(other)}")
      end
    end

    defp serve(igniter, :app, web, dir, path, slug) do
      live = "#{LagrangeGen.camelize(slug)}Live"

      igniter
      |> LagrangeGen.create_module(Module.concat(web, live), """
      defmodule #{inspect(web)}.#{live} do
        use #{inspect(web)}, :live_view

        @impl true
        def mount(_params, session, socket), do: #{inspect(web)}.Live.mount(#{inspect(slug)}, session, socket)

        @impl true
        def render(assigns), do: #{inspect(web)}.PageHTML.#{slug}(assigns)

        @impl true
        def handle_event(event, params, socket), do: #{inspect(web)}.Live.submitted(event, params, socket)
      end
      """)
      |> path(dir <> "/live.ex", path, slug)
      |> route(~s(live "#{path}", #{live}))
    end

    defp serve(igniter, :site, web, dir, path, slug) do
      controller = dir <> "/controllers/page_controller.ex"

      igniter
      |> LagrangeGen.create_once(controller, LagrangeGen.PageController.source(web))
      |> LagrangeGen.insert(
        controller,
        "def #{slug}(conn, ",
        ~r/^  defp page\(conn, page\)/m,
        "  def #{slug}(conn, _params), do: conn |> page(#{inspect(slug)}) |> render(:#{slug})\n\n  defp page(conn, page)"
      )
      |> path(controller, path, slug)
      |> route(~s(get "#{path}", PageController, :#{slug}))
    end

    defp path(igniter, file, path, slug) do
      LagrangeGen.insert(
        igniter,
        file,
        ~s("#{slug}" => ),
        "@paths %{",
        ~s(@paths %{"#{slug}" => "#{path}", )
      )
    end

    defp route(igniter, route), do: LagrangeGen.browser_routes(igniter, route, route)
  end
end
