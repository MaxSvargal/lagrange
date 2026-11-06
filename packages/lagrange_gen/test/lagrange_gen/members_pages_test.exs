defmodule LagrangeGen.MembersPagesTest do
  @moduledoc """
  `platform/FR-227` and `FR-228`: a page the plan keeps for members, over a
  rendered application. Its router and its `Members` module are compiled as
  rendered; the controllers, the live page and `Who` are stand-ins that read
  the signed-in person from the session.
  """
  use ExUnit.Case, async: true

  alias LagrangeGen.{Accounts, Base, Plan}
  alias LagrangeGen.Accounts.Members

  @plan Plan.new(%{
          "pages" => [
            %{"path" => "/about", "access" => "public"},
            %{"path" => "/", "access" => "members"}
          ]
        })

  @routes %{
    "plain" => ~s(    get "/about", PageController, :about\n    get "/", PageController, :home\n),
    "live" => ~s(    get "/about", PageController, :about\n    live "/", HomeLive\n)
  }

  @session Plug.Session.init(store: :cookie, key: "_members", signing_salt: "members")

  setup_all do
    %{plain: render("members_plain", "plain"), live: render("members_live", "live")}
  end

  defp render(app, render) do
    files =
      app
      |> Base.files(render, routes: @routes[render], plan: @plan)
      |> Accounts.wire(app, @plan)

    web = Macro.camelize(app) <> "Web"
    members = "lib/#{app}_web/members.ex"
    router = "lib/#{app}_web/router.ex"

    Code.compile_string(pages(web))
    Code.compile_string(files[members], members)
    Code.compile_string(auth(web))
    Code.compile_string(files[router], router)

    %{files: files, router: Module.concat(web, Router), members: Module.concat(web, "Members")}
  end

  # Stand-ins the rendered `Members` and router call: `Who`, the pages.
  defp pages(web) do
    """
    defmodule #{web}.Who do
      def from_conn(conn), do: conn |> Plug.Conn.get_session() |> from_session()
      def from_session(session), do: %{user: session["user"]}
    end

    defmodule #{web}.PageController do
      def init(action), do: action
      def call(conn, action), do: Plug.Conn.send_resp(conn, 200, to_string(action))
    end

    defmodule #{web}.HomeLive do
      use Phoenix.LiveView
      def render(assigns), do: ~H"home"
    end
    """
  end

  # The sign-in stand-in, which calls the rendered `Members.back/1`.
  defp auth(web) do
    """
    defmodule #{web}.AuthController do
      def init(action), do: action

      def call(conn, :sign_in) do
        conn |> Plug.Conn.put_session("user", "ada") |> #{web}.Members.back()
      end

      def call(conn, :new_session),
        do: Plug.Conn.send_resp(conn, 200, Plug.CSRFProtection.get_csrf_token())

      def call(conn, action), do: Plug.Conn.send_resp(conn, 200, to_string(action))
    end
    """
  end

  defp request(router, method, path, params \\ %{}, previous \\ nil) do
    conn = Plug.Test.conn(method, path, params)
    conn = if previous, do: Plug.Test.recycle_cookies(conn, previous), else: conn

    conn
    |> Map.put(:secret_key_base, String.duplicate("s", 64))
    |> Plug.Session.call(@session)
    |> router.call(router.init([]))
  end

  defp location(conn), do: conn |> Plug.Conn.get_resp_header("location") |> List.first()

  defp sign_in(router, previous) do
    form = request(router, :get, "/sign-in", %{}, previous)
    request(router, :post, "/sign-in", %{"_csrf_token" => form.resp_body}, form)
  end

  describe "platform/FR-227" do
    @tag scenario: "platform/FR-227/S1"
    test "platform/FR-227/S1 a visitor at a members' page signs in and lands on it", %{
      plain: %{router: router, files: files}
    } do
      first = request(router, :get, "/")
      assert {first.status, location(first)} == {302, "/sign-in"}

      back = sign_in(router, first)
      assert {back.status, location(back)} == {302, "/"}
      assert request(router, :get, "/", %{}, back).status == 200

      kept = request(router, :get, "/?view=open")
      assert location(kept) == "/sign-in"
      assert location(sign_in(router, kept)) == "/?view=open"

      assert files["lib/members_plain_web/controllers/auth_controller.ex"] =~
               "|> MembersPlainWeb.Members.back()"
    end

    @tag scenario: "platform/FR-227/S1"
    test "platform/FR-227/S1 only a local page is kept to return to", %{
      plain: %{members: members}
    } do
      for {kept, landing} <- [{"/notes?x=1", "/notes?x=1"}, {"//elsewhere.test", "/"}, {nil, "/"}] do
        conn =
          Plug.Test.conn(:post, "/sign-in")
          |> Plug.Test.init_test_session(%{return_to: kept})
          |> members.back()

        assert {location(conn), Plug.Conn.get_session(conn, :return_to)} == {landing, nil}
      end
    end

    @tag scenario: "platform/FR-227/S2"
    test "platform/FR-227/S2 open pages and sign-in stay open", %{plain: plain, live: live} do
      for %{router: router} <- [plain, live], path <- ["/about", "/sign-in", "/sign-up"] do
        conn = request(router, :get, path)
        assert {path, conn.status, location(conn)} == {path, 200, nil}
      end
    end

    @tag scenario: "platform/FR-227/S3"
    test "platform/FR-227/S3 a live members' page sends a signed-out visitor to sign in", %{
      live: %{router: router, members: members}
    } do
      conn = request(router, :get, "/")
      assert {conn.status, location(conn)} == {302, "/sign-in"}

      %{phoenix_live_view: {_live, _action, _opts, %{extra: extra}}} =
        Phoenix.Router.route_info(router, "GET", "/", "localhost")

      assert Enum.any?(extra.on_mount, &(&1.id == {members, :default}))

      socket = %Phoenix.LiveView.Socket{}

      assert {:halt, %{redirected: {:redirect, %{to: "/sign-in"}}}} =
               members.on_mount(:default, %{}, %{}, socket)

      assert {:cont, ^socket} = members.on_mount(:default, %{}, %{"user" => "ada"}, socket)
    end
  end

  describe "platform/FR-227 after the accounts are wired" do
    @tag scenario: "platform/FR-227/S1"
    test "platform/FR-227/S1 a members' page added later moves behind sign-in, once", %{
      plain: %{files: files}
    } do
      router = files["lib/members_plain_web/router.ex"]

      # As `LagrangeGen.browser_routes/3` adds a page: under the first
      # `pipe_through :browser`, which is the sign-in routes' scope.
      added =
        String.replace(
          router,
          "    pipe_through :browser\n",
          ~s(    pipe_through :browser\n\n    get "/notes", PageController, :notes\n),
          global: false
        )

      moved = Members.router(added, "members_plain", ["/", "/notes"])

      [_, scope] =
        Regex.run(
          ~r/(  scope "\/", MembersPlainWeb do\n    pipe_through \[:browser, :members\].*?\n  end\n)/s,
          moved
        )

      assert scope =~ ~s(get "/notes", PageController, :notes)
      assert scope =~ ~s(get "/", PageController, :home)
      assert moved |> String.split(~s(get "/notes")) |> length() == 2
      assert moved == String.replace(router, scope_of(router), scope)
      assert Members.router(moved, "members_plain", ["/", "/notes"]) == moved
    end

    @tag scenario: "platform/FR-227/S1"
    test "platform/FR-227/S1 a router without the sign-in routes keeps every route" do
      router = """
      defmodule ShopWeb.Router do
        use Phoenix.Router

        scope "/", ShopWeb do
          pipe_through :browser

          get "/", PageController, :home
        end
      end
      """

      assert Members.router(router, "shop", ["/"]) == router
    end

    @tag scenario: "platform/FR-227/S1"
    test "platform/FR-227/S1 lagrange_gen.gen.page puts a members' page behind sign-in" do
      plan =
        Plan.new(%{
          "pages" => [
            %{"path" => "/", "access" => "public"},
            %{"path" => "/notes", "access" => "members"}
          ]
        })

      files =
        "test"
        |> Base.files("plain", routes: ~s(    get "/", PageController, :home\n))
        |> Accounts.wire("test", plan)

      igniter =
        Igniter.Test.test_project(
          files: %{
            "lib/test_web/router.ex" => files["lib/test_web/router.ex"],
            Plan.path() => Plan.encode(plan)
          }
        )
        |> Igniter.compose_task("lagrange_gen.gen.page", ["/notes", "--render", "plain"])

      router = content(igniter, "lib/test_web/router.ex")

      [_, scope] =
        Regex.run(
          ~r/(  scope "\/", TestWeb do\n    pipe_through \[:browser, :members\].*?\n  end\n)/s,
          router
        )

      assert scope =~ ~s(get "/notes", PageController, :notes)
      assert router |> String.split(~s(get "/notes")) |> length() == 2

      test = content(igniter, "test/test_web/pages/notes_test.exs")
      assert test =~ ~s[|> assert_path("/sign-in")]
      refute test =~ ~s[assert_path("/notes")]
    end
  end

  defp scope_of(router) do
    [_, scope] =
      Regex.run(
        ~r/(  scope "\/", \w+ do\n    pipe_through \[:browser, :members\].*?\n  end\n)/s,
        router
      )

    scope
  end

  defp content(igniter, path) do
    igniter = Igniter.include_existing_file(igniter, path)
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  describe "platform/FR-228" do
    @tag scenario: "platform/FR-228/S1"
    test "platform/FR-228/S1 wiring the accounts marks a members' page in the pages test" do
      files =
        "members_late"
        |> Base.files("plain", routes: @routes["plain"])
        |> Accounts.wire("members_late", @plan)

      [_, literal] = Regex.run(~r/@paths (.+)\n/, files["test/pages_test.exs"])
      assert Code.string_to_quoted!(literal) == [{"/", "/sign-in"}]
    end

    @tag scenario: "platform/FR-228/S1"
    test "platform/FR-228/S1 the pages test expects a members' page at sign-in", %{
      plain: %{router: router, files: files}
    } do
      source = files["test/pages_test.exs"]
      [_, literal] = Regex.run(~r/@paths (.+)\n/, source)
      paths = Code.string_to_quoted!(literal)

      assert paths == [{"/about", "/about"}, {"/", "/sign-in"}]
      assert source =~ "for {path, expected} <- @paths do"
      assert source =~ "|> assert_path(expected)"

      for {path, expected} <- paths,
          do: assert({path, landing(router, path)} == {path, expected})
    end
  end

  # Where a signed-out visitor at `path` ends up, following redirects as the
  # rendered test's `visit/2` does.
  defp landing(router, path, previous \\ nil) do
    conn = request(router, :get, path, %{}, previous)

    case location(conn) do
      nil -> path
      next -> landing(router, next, conn)
    end
  end
end
