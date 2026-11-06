if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Page do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.page /notes --title Notes"
    @moduledoc """
    Adds a page at a path: its template beside the others in
    `controllers/page_html/`, its route, and a test that a visitor reaches it.
    On a LiveView application the page is a LiveView; otherwise the page
    controller serves it. `--render plain` or `--render live` serves this
    page that way whatever the application's default.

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
      members? = members?(igniter, path)

      igniter
      |> LagrangeGen.create_once("#{dir}/controllers/page_html/#{slug}.html.heex", """
      <main>
        <h1>#{title}</h1>
      </main>
      """)
      |> serve(base(igniter), web, dir, path, slug)
      |> behind_sign_in(members?, path)
      |> LagrangeGen.create_module(
        Module.concat([web, Pages, LagrangeGen.camelize(slug) <> "Test"]),
        """
        defmodule #{inspect(web)}.Pages.#{LagrangeGen.camelize(slug)}Test do
          use #{inspect(web)}.ConnCase, async: true

          import PhoenixTest

          #{reaches(path, title, members?)}
        end
        """,
        :test
      )
    end

    # A page the plan keeps for members (`platform/FR-227`, `FR-228`).
    defp members?(igniter, path) do
      files =
        for file <- [LagrangeGen.Plan.path(), LagrangeGen.Plan.old_path()],
            Igniter.exists?(igniter, file),
            {:ok, source} =
              Rewrite.source(Igniter.include_existing_file(igniter, file).rewrite, file),
            into: %{},
            do: {file, Rewrite.Source.get(source, :content)}

      path in LagrangeGen.Plan.members_pages(LagrangeGen.Accounts.Igniter.plan(files))
    end

    defp reaches(path, _title, true) do
      """
      test "a signed-out visitor at #{path} is sent to sign in", %{conn: conn} do
          conn
          |> visit("#{path}")
          |> assert_path("/sign-in")
        end
      """
    end

    defp reaches(path, title, false) do
      """
      test "a visitor reaches #{path}", %{conn: conn} do
          conn
          |> visit("#{path}")
          |> assert_path("#{path}")
          |> assert_has("h1", text: #{inspect(title)})
        end
      """
    end

    defp behind_sign_in(igniter, false, _path), do: igniter

    defp behind_sign_in(igniter, true, path) do
      app = to_string(LagrangeGen.app(igniter))

      Igniter.update_file(
        igniter,
        LagrangeGen.web_dir(igniter) <> "/router.ex",
        &Rewrite.Source.update(&1, :content, fn source ->
          LagrangeGen.Accounts.Members.router(source, app, [path])
        end)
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
