defmodule LagrangeGen.AccountsTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.{Accounts, Plan}

  @fields [%{"name" => "title", "type" => "string", "required" => true}]

  @base %{
    "mix.exs" =>
      ~s|  defp deps do\n    [\n      {:ash_phoenix, "~> 2.3"},\n      {:ash_postgres, "~> 2.6"}\n    ]\n  end\n|,
    ".formatter.exs" => "[import_deps: [:phoenix, :ash, :ash_postgres]]\n",
    "config/config.exs" => "config :tasks, ash_domains: [Tasks.Content]\n",
    "config/test.exs" => "import Config\n",
    "lib/tasks/application.ex" =>
      "    children = [\n      Tasks.Repo,\n      TasksWeb.Endpoint\n    ]\n",
    "lib/tasks_web.ex" =>
      "  def live_view do\n    quote do\n      use Phoenix.LiveView\n    end\n  end\n",
    "lib/tasks_web/router.ex" => """
    defmodule TasksWeb.Router do
      pipeline :browser do
        plug :frame_headers
        plug :visitor
      end

      scope "/", TasksWeb do
        pipe_through :browser
        live "/", HomeLive
      end

      defp visitor(conn, _opts) do
        conn
      end
    end
    """,
    "lib/tasks_web/live.ex" => """
        visitor = session["visitor_id"]
        socket |> assign(visitor_id: visitor) |> assign(PageData.load(page, visitor))
        Operations.run(operation, params, socket.assigns.visitor_id)
    """,
    "AGENTS.md" => "# tasks\n\n## Adding an entity\n",
    "lib/tasks_web/components/layouts/app.html.heex" => "{@inner_content}\n",
    "lib/tasks_web/components/design/home.html.heex" =>
      ~s|<form id="delete_deal" phx-submit="delete_deal"><button>Delete</button></form>\n|,
    "priv/repo/seeds/design.exs" =>
      "\n_deal_seeds =\n  case Ash.read!(Tasks.Content.Deal) do\n    [] -> :seed\n  end\n\n:done\n"
  }

  defp plan(items, scope) do
    Plan.new(%{
      "items" => items,
      "entities" => [%{"name" => "Deal", "scope" => scope, "fields" => @fields}],
      "operations" => [%{"slug" => "delete_deal", "entity" => "Deal", "kind" => "delete"}]
    })
  end

  test "a plan without accounts leaves the files as they are" do
    assert Accounts.wire(@base, "tasks", plan([], "visitor")) == @base
  end

  test "accounts add people, their pages and the edits that serve them, once" do
    files = Accounts.wire(@base, "tasks", plan(["accounts"], "account"))

    assert files["mix.exs"] =~ ~s|{:ash_authentication, "~> 4.15"}|
    assert files["mix.exs"] =~ ~s|{:assent, "~> 0.3.2", override: true}|
    assert files["config/config.exs"] =~ "ash_domains: [Tasks.Content, Tasks.Accounts]"
    assert files["lib/tasks/application.ex"] =~ "{AshAuthentication.Supervisor, otp_app: :tasks}"
    assert files["lib/tasks_web/router.ex"] =~ ~s|post "/sign-in", AuthController, :sign_in|
    assert files["lib/tasks_web/router.ex"] =~ "plug :who"
    assert files["lib/tasks_web/live.ex"] =~ "PageData.load(page, who)"
    assert files["lib/tasks_web.ex"] =~ "use Phoenix.LiveView, layout: {TasksWeb.Layouts, :app}"
    assert files["lib/tasks_web/components/layouts/app.html.heex"] =~ ~s|data-generated="account"|
    assert files["lib/tasks/accounts/user.ex"] =~ "defmodule Tasks.Accounts.User"
    refute files["priv/repo/seeds/design.exs"] =~ "Tasks.Content.Deal"
    refute Map.has_key?(files, "lib/tasks/accounts/organization.ex")
    assert files["AGENTS.md"] =~ "## Accounts"
    assert files["AGENTS.md"] =~ "actor: who.user"
    refute files["AGENTS.md"] =~ "## Organizations"

    assert Accounts.wire(files, "tasks", plan(["accounts"], "account")) == files
  end

  test "a module Igniter moved elsewhere is not written again at its old path" do
    files = Accounts.wire(@base, "tasks", plan(["accounts"], "account"))

    {controller, files} = Map.pop(files, "lib/tasks_web/controllers/auth_controller.ex")
    moved = Map.put(files, "lib/tasks_web/auth_controller.ex", controller)

    assert Accounts.wire(moved, "tasks", plan(["accounts"], "account")) == moved
  end

  test "accounts over a visitor app render its operations and page data for the signed-in person" do
    live = &%{plan(&1, "visitor") | render: "live"}
    visitor = Plan.render(live.([]), app: "tasks")
    accounts = Plan.render(live.(["accounts"]), app: "tasks")
    rendered = ~w(lib/tasks_web/operations.ex lib/tasks_web/page_data.ex)

    files =
      Accounts.wire(Map.merge(@base, Map.take(visitor, rendered)), "tasks", live.(["accounts"]))

    assert map_size(Map.take(accounts, rendered)) == 2
    refute Map.take(visitor, rendered) == Map.take(accounts, rendered)
    assert Map.take(files, rendered) == Map.take(accounts, rendered)
    assert Accounts.wire(files, "tasks", live.(["accounts"])) == files
  end

  test "a scoped entity other seeds point at seeds no row, and what points at it seeds none" do
    seeds =
      "\ndeal_seeds =\n  case Ash.read!(Tasks.Content.Deal) do\n    [] -> :seed\n  end\n" <>
        "\n_tip_seeds = seed_id.(deal_seeds, 0)\n"

    files =
      Accounts.wire(
        Map.put(@base, "priv/repo/seeds/design.exs", seeds),
        "tasks",
        plan(["accounts"], "organization")
      )

    refute files["priv/repo/seeds/design.exs"] =~ "Tasks.Content.Deal"
    assert files["priv/repo/seeds/design.exs"] =~ "\ndeal_seeds = []\n"
  end

  test "a person acting alone has no organization to look up, and teams added later bring one" do
    alone = Accounts.wire(@base, "tasks", plan(["accounts"], "account"))

    refute alone["lib/tasks_web/who.ex"] =~ "Teams.current"
    assert {:ok, _quoted} = Code.string_to_quoted(alone["lib/tasks_web/who.ex"])

    teams = Accounts.wire(alone, "tasks", plan(["accounts", "organizations"], "organization"))

    assert teams["lib/tasks_web/who.ex"] =~ "Teams.current(user, organization_id)"
    assert teams["lib/tasks/accounts/teams.ex"] =~ "Membership"
  end

  test "an app with no operations still reads the signed-in person on every request" do
    router = """
    defmodule TasksWeb.Router do
      pipeline :browser do
        plug :frame_headers
      end

      scope "/", TasksWeb do
        pipe_through :browser
      end
    end
    """

    plan = Plan.new(%{"items" => ["accounts"], "entities" => [], "operations" => []})
    files = Accounts.wire(Map.put(@base, "lib/tasks_web/router.ex", router), "tasks", plan)
    wired = files["lib/tasks_web/router.ex"]

    assert wired =~ "    plug :frame_headers\n    plug :who\n"
    assert wired =~ "defp who(conn, _opts)"
    assert Code.string_to_quoted(wired) |> elem(0) == :ok
  end

  test "organizations hide a form from a role the matrix refuses it to" do
    files = Accounts.wire(@base, "tasks", plan(["accounts", "organizations"], "organization"))

    assert files["lib/tasks_web/components/design/home.html.heex"] =~
             ~s|:if={Tasks.Accounts.Roles.allowed?(@who, :delete_deal)} phx-submit="delete_deal"|

    assert files["lib/tasks/accounts/roles.ex"] =~ "defmodule Tasks.Accounts.Roles"
    assert files["lib/tasks/accounts.ex"] =~ "resource Tasks.Accounts.Membership"
    assert files["AGENTS.md"] =~ "tenant: who.organization_id"

    assert Accounts.wire(files, "tasks", plan(["accounts", "organizations"], "organization")) ==
             files
  end

  test "with the owner area, accounts add the owner's accounts page, its link and routes, once" do
    owner = %{
      "lib/tasks_web/controllers/owner_html.ex" =>
        "defmodule TasksWeb.OwnerHTML do\n  <ul class=\"owner-pages\">\n  </ul>\nend\n",
      "lib/tasks_web/router.ex" =>
        @base["lib/tasks_web/router.ex"] <>
          "  scope \"/owner\", TasksWeb do\n    get \"/\", OwnerController, :index\n  end\n"
    }

    files = Accounts.wire(Map.merge(@base, owner), "tasks", plan(["accounts"], "account"))

    assert files["lib/tasks_web/controllers/owner_html.ex"] =~
             ~s|<li><a href="/owner/accounts">Accounts</a></li>|

    assert files["lib/tasks_web/router.ex"] =~
             ~s|post "/accounts/:id/password", OwnerAccountsController, :password|

    assert files["lib/tasks_web/controllers/owner_accounts_controller.ex"] =~ "Passwords.set("

    assert files["test/tasks_web/owner_accounts_test.exs"] =~
             "defmodule TasksWeb.OwnerAccountsTest"

    assert Accounts.wire(files, "tasks", plan(["accounts"], "account")) == files

    refute Map.has_key?(
             Accounts.wire(@base, "tasks", plan(["accounts"], "account")),
             "test/tasks_web/owner_accounts_test.exs"
           )
  end

  test "every module accounts and organizations add is Elixir that parses" do
    files = Accounts.wire(@base, "tasks", plan(["accounts", "organizations"], "organization"))

    for {path, source} <- files, String.ends_with?(path, ".ex"), Map.get(@base, path) != source do
      assert {:ok, _ast} = Code.string_to_quoted(source), path
    end
  end

  describe "platform/FR-224" do
    defp followed(scope, extra \\ %{}) do
      Plan.new(
        Map.merge(
          %{
            "items" => ["accounts", "organizations"],
            "entities" => [
              %{"name" => "Deal", "scope" => scope, "fields" => @fields}
              |> Map.merge(if(scope == "visitor", do: %{"follows" => "account"}, else: %{}))
            ],
            "operations" => [
              %{"slug" => "create_deal", "entity" => "Deal", "kind" => "create"},
              %{"slug" => "delete_deal", "entity" => "Deal", "kind" => "delete"}
            ]
          },
          extra
        )
      )
    end

    @tag scenario: "platform/FR-224/S1"
    test "platform/FR-224/S1 an entity rescoped to its organization leaves the claim" do
      before = Accounts.wire(@base, "tasks", followed("visitor"))
      assert before["lib/tasks/accounts/claim.ex"] =~ "Tasks.Content.Deal"

      after_ = Accounts.wire(before, "tasks", followed("organization"))
      refute after_["lib/tasks/accounts/claim.ex"] =~ "Deal"
      assert Accounts.stale(after_, "tasks", followed("organization")) == []
    end

    @tag scenario: "platform/FR-224/S2"
    test "platform/FR-224/S2 a new role reaches the matrix" do
      before = Accounts.wire(@base, "tasks", followed("organization"))
      refute before["lib/tasks/accounts/roles.ex"] =~ "viewer"

      plan = followed("organization", %{"roles" => %{"viewer" => ["create_deal"]}})
      roles = Accounts.wire(before, "tasks", plan)["lib/tasks/accounts/roles.ex"]

      assert roles =~ ~s("viewer" => [:create_deal])
      assert roles =~ ~s("owner" => :all)

      assert Accounts.wire(Accounts.wire(before, "tasks", plan), "tasks", plan)[
               "lib/tasks/accounts/roles.ex"
             ] == roles
    end

    @tag scenario: "platform/FR-224/S3"
    test "platform/FR-224/S3 an edited claim is kept and named" do
      before = Accounts.wire(@base, "tasks", followed("visitor"))

      edited =
        String.replace(
          before["lib/tasks/accounts/claim.ex"],
          "  def claim(_visitor_id, _user), do: :ok",
          "  # Ours.\n  def claim(_visitor_id, _user), do: :ok"
        )

      files = Map.put(before, "lib/tasks/accounts/claim.ex", edited)
      plan = followed("organization")

      assert Accounts.wire(files, "tasks", plan)["lib/tasks/accounts/claim.ex"] == edited

      assert Accounts.stale(files, "tasks", plan) == [
               {"lib/tasks/accounts/claim.ex",
                "the plan's entities that follow the account: none"}
             ]
    end

    @tag scenario: "platform/FR-224/S3"
    test "platform/FR-224/S3 a claim that does not parse is kept and named" do
      before = Accounts.wire(@base, "tasks", followed("visitor"))
      broken = before["lib/tasks/accounts/claim.ex"] <> "\n  def half(\n"
      files = Map.put(before, "lib/tasks/accounts/claim.ex", broken)
      plan = followed("organization")

      assert Accounts.wire(files, "tasks", plan)["lib/tasks/accounts/claim.ex"] == broken
      assert [{"lib/tasks/accounts/claim.ex", _wanted}] = Accounts.stale(files, "tasks", plan)
    end

    @tag scenario: "platform/FR-224/S3"
    test "platform/FR-224/S3 a claim moved elsewhere is not written again at its old path" do
      before = Accounts.wire(@base, "tasks", followed("visitor"))
      {claim, files} = Map.pop(before, "lib/tasks/accounts/claim.ex")
      files = Map.put(files, "lib/tasks/accounts/claims/claim.ex", claim)

      refute Map.has_key?(
               Accounts.wire(files, "tasks", followed("organization")),
               "lib/tasks/accounts/claim.ex"
             )
    end

    @tag scenario: "platform/FR-224/S3"
    test "platform/FR-224/S3 a generated claim reformatted is still recognised" do
      before = Accounts.wire(@base, "tasks", followed("visitor"))
      claim = before["lib/tasks/accounts/claim.ex"]
      reflowed = String.replace(claim, "\n\n", "\n\n\n", global: false)
      files = Map.put(before, "lib/tasks/accounts/claim.ex", reflowed)

      refute Accounts.wire(files, "tasks", followed("organization"))[
               "lib/tasks/accounts/claim.ex"
             ] =~ "Deal"
    end
  end
end
