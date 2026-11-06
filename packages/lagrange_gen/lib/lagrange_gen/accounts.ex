defmodule LagrangeGen.Accounts do
  @moduledoc """
  Accounts and organizations for an application: the files they add and the edits they
  make to the pages, router, layout and configuration. The materializer
  applies them to a fresh tree and `mix lagrange_gen.gen.accounts` and
  `mix lagrange_gen.gen.organizations` to an existing one; applying them again
  changes nothing.
  """
  @moduledoc tier: :public

  alias LagrangeGen.Accounts.{Members, OwnerSources, Sources, TeamSources}
  alias LagrangeGen.{Backend, Plan, Template}

  @client_address_1_1 "c1e87f428efe605334c3fdc155bb2c35fcac2c45191bd7787c6119619b666167"
  @visitor_shaped ~r/def run\(_unknown, _params, _visitor\)|def load\(page, _?visitor_id\b/

  @doc "`files`, as `path => contents`, wired for the accounts and organizations `plan` needs."
  @spec wire(%{Path.t() => String.t()}, String.t(), Plan.t()) :: %{Path.t() => String.t()}
  def wire(files, app, %Plan{} = plan) do
    if Plan.accounts?(plan) do
      organizations? = Plan.organizations?(plan)
      spell = &spell(&1, app)

      files
      |> Map.merge(new_files(files, app, plan, organizations?), fn _path, kept, _new -> kept end)
      |> regenerate(app, plan, organizations?)
      |> upgrade(app, organizations?)
      |> Backend.wire(Enum.map(edits(app, organizations?), &spelled(&1, spell)))
      |> Members.wire(app, plan)
      |> replace_all(app)
      |> for_who(app, plan)
      |> without_scoped_seeds(app, plan)
      |> gated(app, plan, organizations?)
      |> LagrangeGen.Entitlements.wire(app, plan)
      |> owner_area(app)
    else
      files
    end
  end

  @doc "`files` with the owner's accounts page added, once they have the owner area and accounts."
  @spec owner_area(%{Path.t() => String.t()}, String.t()) :: %{Path.t() => String.t()}
  def owner_area(files, app) do
    lib = "lib/#{app}"
    web = "lib/#{app}_web"
    owner_html = spell("defmodule MyAppWeb.OwnerHTML do", app)
    user = "#{lib}/accounts/user.ex"

    case Enum.find(files, fn {path, source} ->
           String.starts_with?(path, web <> "/") and source =~ owner_html
         end) do
      {owner_path, _source} when is_map_key(files, user) ->
        %{
          "#{lib}/accounts/passwords.ex" => template("accounts/owner/passwords.ex"),
          "#{lib}/accounts/notices.ex" => template("accounts/owner/notices.ex"),
          "#{web}/controllers/owner_accounts_controller.ex" =>
            template("accounts/owner/controller.ex"),
          "#{web}/controllers/owner_accounts_html.ex" => template("accounts/owner/html.ex"),
          "test/#{app}_web/owner_accounts_test.exs" =>
            template("accounts/owner/owner_accounts_test.exs")
        }
        |> Map.new(fn {path, source} -> {path, spell(source, app)} end)
        |> absent(files)
        |> Map.merge(files)
        |> Backend.wire([
          {:insert, owner_path, "/owner/accounts", "<ul class=\"owner-pages\">\n",
           "<ul class=\"owner-pages\">\n" <> OwnerSources.link()},
          {:insert, "#{web}/router.ex", "OwnerAccountsController",
           ~s(    get "/", OwnerController, :index\n),
           ~s(    get "/", OwnerController, :index\n) <> OwnerSources.routes()}
        ])

      _no_owner_area ->
        files
    end
  end

  defp new_files(files, app, plan, organizations?) do
    lib = "lib/#{app}"
    web = "lib/#{app}_web"

    accounts = %{
      "#{lib}/accounts.ex" => Sources.domain(resources(organizations?)),
      "#{lib}/accounts/user.ex" => template("accounts/user.ex"),
      "#{lib}/accounts/token.ex" => template("accounts/token.ex"),
      "#{lib}/accounts/secrets.ex" => template("accounts/secrets.ex"),
      "#{lib}/accounts/limiter.ex" => template("accounts/limiter.ex"),
      "#{lib}/accounts/claim.ex" => Sources.claim(followers(plan)),
      "#{lib}/accounts/teams.ex" =>
        if(organizations?,
          do: template("accounts/organizations/teams.ex"),
          else: template("accounts/teams_alone.ex")
        ),
      "#{web}/who.ex" => template("accounts/who.ex", organizations?: organizations?),
      "#{web}/client_address.ex" => template("accounts/client_address.ex"),
      "#{web}/members.ex" => template("accounts/members.ex"),
      "#{web}/controllers/auth_controller.ex" => template("accounts/auth_controller.ex"),
      "#{web}/controllers/auth_html.ex" => template("accounts/auth_html.ex")
    }

    teams =
      if organizations? do
        %{
          "#{lib}/accounts/organization.ex" => template("accounts/organizations/organization.ex"),
          "#{lib}/accounts/membership.ex" => template("accounts/organizations/membership.ex"),
          "#{lib}/accounts/invitation.ex" => template("accounts/organizations/invitation.ex"),
          "#{lib}/accounts/roles.ex" => TeamSources.roles(roles(plan), scoped(plan)),
          "#{lib}/accounts/checks/member.ex" =>
            template("accounts/organizations/member_check.ex"),
          "#{lib}/accounts/checks/role.ex" => template("accounts/organizations/role_check.ex"),
          "#{web}/controllers/organization_controller.ex" =>
            template("accounts/organizations/organization_controller.ex"),
          "#{web}/controllers/organization_html.ex" =>
            template("accounts/organizations/organization_html.ex"),
          "#{web}/controllers/member_controller.ex" =>
            template("accounts/organizations/member_controller.ex"),
          "#{web}/controllers/member_html.ex" =>
            template("accounts/organizations/member_html.ex"),
          "#{web}/controllers/invitation_controller.ex" =>
            template("accounts/organizations/invitation_controller.ex"),
          "#{web}/controllers/invitation_html.ex" =>
            template("accounts/organizations/invitation_html.ex")
        }
      else
        %{}
      end

    accounts
    |> Map.merge(teams)
    |> Map.new(fn {path, source} -> {path, spell(source, app)} end)
    |> absent(files)
  end

  # The files the plan decides and a person may edit (`platform/FR-224`):
  # path, the names the current file lists, the source for names, the plan's
  # names, and how a notice says them.
  defp regenerable(app, plan, organizations?) do
    lib = "lib/#{app}"

    claim =
      {"#{lib}/accounts/claim.ex", &claimed/1, &Sources.claim/1, followers(plan),
       &"the plan's entities that follow the account: #{listed(&1)}"}

    roles =
      {"#{lib}/accounts/roles.ex", &matrix/1,
       fn {roles, scoped} -> TeamSources.roles(roles, scoped) end, {roles(plan), scoped(plan)},
       fn {roles, scoped} ->
         "the plan's roles: #{listed(Enum.map(roles, &elem(&1, 0)))}; " <>
           "organization-scoped operations: #{listed(scoped)}"
       end}

    if organizations?, do: [claim, roles], else: [claim]
  end

  defp listed([]), do: "none"
  defp listed(names), do: Enum.join(names, ", ")

  # Each generated file still as the generator wrote it, rewritten for the plan.
  defp regenerate(files, app, plan, organizations?) do
    Enum.reduce(regenerable(app, plan, organizations?), files, fn
      {path, read, source_for, wanted, _say}, files ->
        case generated(files[path], read, source_for, app) do
          true -> Map.put(files, path, spell(source_for.(wanted), app))
          false -> files
        end
    end)
  end

  @doc """
  The files of `app` a person edited that the plan of `plan` would write
  otherwise (`platform/FR-224`), as `{path, what the plan wants}`. The wiring
  keeps them as they are.
  """
  @spec stale(%{Path.t() => String.t()}, String.t(), Plan.t()) :: [{Path.t(), String.t()}]
  def stale(files, app, %Plan{} = plan) do
    if Plan.accounts?(plan) do
      for {path, read, source_for, wanted, say} <-
            regenerable(app, plan, Plan.organizations?(plan)),
          source = files[path],
          source != nil,
          not generated(source, read, source_for, app),
          formatted(source) != formatted(spell(source_for.(wanted), app)),
          do: {path, say.(wanted)}
    else
      []
    end
  end

  # Whether `source` is what `source_for` renders for the names it lists.
  defp generated(nil, _read, _source_for, _app), do: false

  defp generated(source, read, source_for, app) do
    case Code.string_to_quoted(source) do
      {:ok, quoted} ->
        names = read.(quoted)
        names != :unread and formatted(source) == formatted(spell(source_for.(names), app))

      {:error, _unparsed} ->
        false
    end
  end

  defp formatted(source) do
    source |> Code.format_string!() |> IO.iodata_to_binary()
  rescue
    _unparsed -> nil
  end

  defp attribute(quoted, name) do
    {_quoted, found} =
      Macro.prewalk(quoted, :unread, fn
        {:@, _, [{^name, _, [value]}]} = node, :unread -> {node, value}
        node, found -> {node, found}
      end)

    found
  end

  defp claimed(quoted) do
    case attribute(quoted, :resources) do
      :unread ->
        []

      list when is_list(list) ->
        for {:__aliases__, _, parts} <- list, do: to_string(List.last(parts))

      _other ->
        :unread
    end
  end

  defp matrix(quoted) do
    with {:%{}, _, pairs} <- attribute(quoted, :matrix),
         scoped when is_list(scoped) <- attribute(quoted, :scoped) do
      roles =
        for {role, slugs} <- pairs,
            do: {role, if(slugs == :all, do: :all, else: Enum.map(slugs, &to_string/1))}

      {roles, Enum.map(scoped, &to_string/1)}
    else
      _other -> :unread
    end
  end

  defp absent(new, files) do
    defined =
      for {_path, source} <- files, module <- modules(source), into: MapSet.new(), do: module

    Map.reject(new, fn {path, source} ->
      Map.has_key?(files, path) or Enum.any?(modules(source), &(&1 in defined))
    end)
  end

  defp modules(source),
    do: for([_, module] <- Regex.scan(~r/^defmodule ([\w.]+) do/m, source), do: module)

  defp upgrade(files, app, true) do
    files
    |> upgrade_file(
      "lib/#{app}/accounts/teams.ex",
      "Membership",
      template("accounts/organizations/teams.ex"),
      app
    )
    |> upgrade_file(
      "lib/#{app}_web/who.ex",
      "Teams.current",
      template("accounts/who.ex", organizations?: true),
      app
    )
  end

  defp upgrade(files, _app, false), do: files

  defp upgrade_file(files, path, mark, source, app) do
    if Map.has_key?(files, path) and not (files[path] =~ mark),
      do: Map.put(files, path, spell(source, app)),
      else: files
  end

  defp resources(true), do: ~w(User Token Organization Membership Invitation)
  defp resources(false), do: ~w(User Token)

  defp followers(plan),
    do: for(%{"follows" => "account"} = entity <- plan.entities, do: entity["name"])

  @doc "Every role and what it may run: `:all`, or the operation slugs."
  def roles(%Plan{} = plan) do
    member = for %{"kind" => kind, "slug" => slug} <- plan.operations, kind != "delete", do: slug

    [{"owner", :all}, {"admin", :all}, {"member", member}]
    |> Enum.concat(Enum.sort(plan.roles))
    |> Enum.reduce([], fn {role, slugs}, acc ->
      List.keystore(
        acc,
        role,
        0,
        {role, if(slugs in [:all, "*"], do: :all, else: List.wrap(slugs))}
      )
    end)
  end

  defp scoped(plan) do
    organization =
      for entity <- plan.entities, Plan.scope(entity) == "organization", do: entity["name"]

    for %{"entity" => entity, "slug" => slug} <- plan.operations, entity in organization, do: slug
  end

  defp edits(app, organizations?) do
    web = "lib/#{app}_web"
    router = "#{web}/router.ex"
    live = "#{web}/live.ex"

    [
      {:insert, "mix.exs", "{:ash_authentication,", ~s({:ash_phoenix, "~> 2.3"}),
       ~s({:ash_phoenix, "~> 2.3"},\n      {:ash_authentication, "~> 4.15"},\n      {:assent, "~> 0.3.2", override: true},\n      {:bcrypt_elixir, "~> 3.0"},\n      {:picosat_elixir, "~> 0.2"})},
      {:insert, ".formatter.exs", ":ash_authentication", ":ash_postgres",
       ":ash_postgres, :ash_authentication"},
      {:insert, "config/config.exs", "MyApp.Accounts", "ash_domains: [MyApp.Content]",
       "ash_domains: [MyApp.Content, MyApp.Accounts]"},
      {:append, "config/test.exs", ":bcrypt_elixir", "\nconfig :bcrypt_elixir, log_rounds: 4\n"},
      {:create, "config/runtime.exs", "import Config\n"},
      {:append, "config/runtime.exs", "TOKEN_SIGNING_SECRET",
       """

       if secret = System.get_env("TOKEN_SIGNING_SECRET") do
         config :my_app, :token_signing_secret, secret
       end
       """},
      {:insert, "lib/my_app/application.ex", "AshAuthentication.Supervisor", "MyApp.Repo,",
       "MyApp.Repo,\n      {AshAuthentication.Supervisor, otp_app: :my_app},\n      MyApp.Accounts.Limiter,"},
      {:insert, router, "plug :who", ~r/    plug :frame_headers\n(    plug :visitor\n)?/,
       &(&1 <> "    plug :who\n")},
      {:insert, router, "AuthController", ~r/^  scope "\/", MyAppWeb do\n/m,
       &(Sources.routes() <> &1)},
      {:insert, "#{web}/controllers/auth_controller.ex", "MyAppWeb.Members.back()",
       "    |> put_session(:organization_id, organization)\n    |> redirect(to: \"/\")\n",
       "    |> put_session(:organization_id, organization)\n    |> MyAppWeb.Members.back()\n"},
      {:insert, router, "defp who(", ~r/\nend\s*\z/,
       "\n  defp who(conn, _opts), do: assign(conn, :who, MyAppWeb.Who.from_conn(conn))\nend\n"},
      {:insert, live, "Who.from_session", ~s(visitor = session["visitor_id"]),
       ~s|who = MyAppWeb.Who.from_session(session)|},
      {:insert, live, "assign(who: who)", "assign(visitor_id: visitor)", "assign(who: who)"},
      {:insert, live, "PageData.load(page, who", "PageData.load(page, visitor",
       "PageData.load(page, who"},
      {:insert, live, "socket.assigns.who", "socket.assigns.visitor_id", "socket.assigns.who"},
      {:insert, "#{web}/components/layouts/app.html.heex", ~s(data-generated="account"),
       "{@inner_content}", Sources.nav(organizations?) <> "\n{@inner_content}"},
      {:insert, "lib/my_app_web.ex", "layout: {MyAppWeb.Layouts, :app}", "use Phoenix.LiveView\n",
       "use Phoenix.LiveView, layout: {MyAppWeb.Layouts, :app}\n"},
      {:append, "AGENTS.md", "\n## Accounts\n", Sources.guide(:accounts)}
    ] ++
      if organizations?,
        do: [
          {:append, "AGENTS.md", "\n## Organizations\n", Sources.guide(:organizations)},
          {:insert, router, "OrganizationController",
           ~s(get "/sign-out", AuthController, :sign_out),
           ~s(get "/sign-out", AuthController, :sign_out) <> TeamSources.routes()},
          {:insert, "lib/my_app/accounts.ex", "Accounts.Organization",
           "    resource MyApp.Accounts.Token",
           "    resource MyApp.Accounts.Token\n    resource MyApp.Accounts.Organization\n" <>
             "    resource MyApp.Accounts.Membership\n    resource MyApp.Accounts.Invitation"}
        ],
        else: []
  end

  defdelegate spelled(edit, spell), to: Backend

  defp replace_all(files, app) do
    path = "lib/#{app}_web/controllers/page_controller.ex"

    case files do
      %{^path => source} ->
        Map.put(
          files,
          path,
          String.replace(source, "get_session(conn, :visitor_id)", "conn.assigns.who")
        )

      _none ->
        files
    end
  end

  defp for_who(files, app, plan) do
    rendered = Plan.render(plan, app: app)

    for path <- ["lib/#{app}_web/operations.ex", "lib/#{app}_web/page_data.ex"],
        is_map_key(rendered, path),
        Map.get(files, path, "") =~ @visitor_shaped,
        reduce: files,
        do: (files -> Map.put(files, path, rendered[path]))
  end

  defp without_scoped_seeds(files, app, plan) do
    path = "priv/repo/seeds/design.exs"
    otp = Macro.camelize(app)

    case files do
      %{^path => source} ->
        seeded =
          for entity <- plan.entities,
              Plan.scope(entity) in ["account", "organization"],
              reduce: source do
            source ->
              module = Regex.escape("#{otp}.Content.#{entity["name"]}")

              Regex.replace(
                ~r/\n(_?)(\w+_seeds) =\n  case Ash\.read!\(#{module}\) do\n.*?\n  end\n/s,
                source,
                fn
                  _block, "_", _name -> "\n"
                  _block, "", name -> "\n#{name} = []\n"
                end
              )
          end

        Map.put(files, path, seeded)

      _none ->
        files
    end
  end

  defp gated(files, _app, _plan, false), do: files

  defp gated(files, app, plan, true) do
    otp = Macro.camelize(app)
    web = otp <> "Web"
    scoped = MapSet.new(scoped(plan))
    allowed = &":if={#{otp}.Accounts.Roles.allowed?(@who, :#{&1})}"

    Map.new(files, fn {path, source} ->
      cond do
        String.starts_with?(path, "lib/#{app}_web/components/design/") and
            String.ends_with?(path, ".heex") ->
          {path,
           Regex.replace(~r/<form\b([^>]*?)\sphx-submit="(\w+)"/, source, fn whole,
                                                                             before,
                                                                             slug ->
             if MapSet.member?(scoped, slug) and not (before =~ "Roles.allowed?"),
               do: ~s(<form#{before} #{allowed.(slug)} phx-submit="#{slug}"),
               else: whole
           end)}

        String.starts_with?(path, "lib/#{app}_web/controllers/page_html/") and
            String.ends_with?(path, ".heex") ->
          {path,
           source
           |> then(
             &Regex.replace(
               ~r/(<#{web}\.Components\.Design\.\w+\b[^>]*?page=\{@page\})(?! who=)/,
               &1,
               "\\1 who={@who}"
             )
           )
           |> then(
             &Regex.replace(~r/<#{web}\.Forms\.(\w+)\.form (?!:if)/, &1, fn whole, form ->
               slug = Macro.underscore(form)

               if MapSet.member?(scoped, slug),
                 do: "<#{web}.Forms.#{form}.form #{allowed.(slug)} ",
                 else: whole
             end)
           )}

        true ->
          {path, source}
      end
    end)
  end

  @doc """
  Whether `content` is the `ClientAddress` 1.1 generated for the `web`
  module of `app`, unedited, so the 1.2 upgrade replaces it.
  """
  @spec generated_client_address?(String.t(), String.t(), String.t()) :: boolean()
  def generated_client_address?(content, web, app) do
    generic = content |> String.replace(web, "MyAppWeb") |> String.replace(":#{app},", ":my_app,")
    fingerprint(generic) == @client_address_1_1
  end

  defp fingerprint(content) do
    formatted = content |> Code.format_string!() |> IO.iodata_to_binary()
    :sha256 |> :crypto.hash(formatted) |> Base.encode16(case: :lower)
  rescue
    _unparsed -> nil
  end

  defp template(path, flags \\ []), do: Template.read(:lagrange_gen, path, flags)

  @doc "`source`, written for `my_app`, spelled for `app`."
  def spell(source, app), do: LagrangeApp.Naming.spell(source, Macro.camelize(app), app)
end
