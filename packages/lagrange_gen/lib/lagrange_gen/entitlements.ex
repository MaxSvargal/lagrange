defmodule LagrangeGen.Entitlements do
  @moduledoc """
  Plans beside roles: every scoped resource's writes are
  allowed only when the subscriber's plan grants them, and its creates only
  under the plan's limits, counted with the subscriber's row locked. The
  check and the limit ask `MyApp.Billing.Entitlements`, which the
  `subscriptions` item adds; without it they allow everything.
  """

  alias LagrangeGen.Plan

  @doc "`files` with the entitlement check and limit wired, when `plan` sells subscriptions."
  @spec wire(%{Path.t() => String.t()}, String.t(), Plan.t()) :: %{Path.t() => String.t()}
  def wire(files, app, %Plan{} = plan) do
    if Plan.subscriptions?(plan) do
      organizations? = Plan.organizations?(plan)
      spell = &LagrangeGen.Accounts.spell(&1, app)

      %{
        "lib/#{app}/accounts/refusal.ex" => spell.(template("refusal.ex")),
        "lib/#{app}/accounts/checks/entitled.ex" =>
          spell.(template("entitled.ex", organizations?: organizations?)),
        "lib/#{app}/accounts/changes/within.ex" =>
          "within.ex"
          |> template()
          |> String.replace("MY_APP_SUBSCRIBERS", subscribers(organizations?))
          |> spell.()
      }
      |> Map.merge(files, fn _path, _new, kept -> kept end)
      |> resources(app)
      |> teams(app, spell)
      |> tests(app)
    else
      files
    end
  end

  @doc "`files` with each scoped resource under `lib/<app>/content/` entitled."
  def resources(files, app) do
    otp = LagrangeApp.Naming.names(app).prefix

    Map.new(files, fn {path, source} ->
      if String.starts_with?(path, "lib/#{app}/content/") and scoped?(source) and
           not String.contains?(source, ".Checks.Entitled"),
         do: {path, entitle(source, otp)},
         else: {path, source}
    end)
  end

  @doc """
  `files` with each scoped operation's test signing in on a plan that grants
  the operation, once `MyApp.Billing.Entitled` is there to subscribe it.
  """
  def tests(files, app) do
    web = inspect(LagrangeApp.Naming.names(app).web)
    signed_in = "{session, #{web}.Who.for_user(user)}"

    Map.new(files, fn {path, source} ->
      case Regex.run(~r{^test/#{app}_web/operations/(\w+)_test\.exs$}, path) do
        [_path, slug] ->
          if String.contains?(source, signed_in) and
               not String.contains?(source, "Billing.Entitled"),
             do: {path, String.replace(source, signed_in, entitled(app, web, slug))},
             else: {path, source}

        nil ->
          {path, source}
      end
    end)
  end

  defp entitled(app, web, slug) do
    entitled = LagrangeApp.Naming.names(app).prefix <> ".Billing.Entitled"

    "{session, #{web}.Who.for_user(user) |> then(&if(Code.ensure_loaded?(#{entitled}), " <>
      "do: apply(#{entitled}, :entitled, [&1, :#{slug}]), else: &1))}"
  end

  defp scoped?(source),
    do:
      String.contains?(source, ".Accounts.Checks.Role") or
        String.contains?(source, "relates_to_actor_via(:user)")

  defp entitle(source, otp) do
    String.replace(
      source,
      "  policies do\n",
      """
        changes do
          change #{otp}.Accounts.Changes.Within, on: [:create]
        end

        policies do
          policy action_type([:create, :update, :destroy]) do
            authorize_if #{otp}.Accounts.Checks.Entitled
          end

      """,
      global: false
    )
  end

  defp teams(files, app, spell) do
    web = "lib/#{app}_web"

    LagrangeGen.Backend.wire(files, [
      {:insert, spell.("lib/#{app}/accounts/membership.ex"), "Changes.Within",
       "      accept [:user_id, :organization_id, :role, :used_at]\n",
       spell.(
         "      accept [:user_id, :organization_id, :role, :used_at]\n" <>
           "      change {MyApp.Accounts.Changes.Within, key: \"members\", subscriber: :organization_id}\n"
       )},
      {:insert, "#{web}/controllers/invitation_controller.ex", "Entitlements.room",
       """
             {{:ok, invitation}, %{user: %{}}} ->
               render(conn, :show, state: :join, invitation: invitation, token: token)
       """,
       spell.("""
             {{:ok, invitation}, %{user: %{} = user}} ->
               organization = invitation.organization_id

               with nil <- Teams.role(user.id, organization),
                    {:refused, refusal} <-
                      MyApp.Billing.Entitlements.room(organization, "members", length(Teams.members(organization))) do
                 render(conn, :show, state: :refused, refusal: refusal, invitation: nil, token: token)
               else
                 _room -> render(conn, :show, state: :join, invitation: invitation, token: token)
               end
       """)},
      {:insert, "#{web}/controllers/invitation_controller.ex", "Refusal.find",
       """
             {:error, _error} ->
               render(conn, :show, state: :invalid, invitation: nil, token: token)
       """,
       spell.("""
             {:error, error} ->
               case MyApp.Accounts.Refusal.find(error) do
                 nil -> render(conn, :show, state: :invalid, invitation: nil, token: token)
                 refusal -> render(conn, :show, state: :refused, refusal: refusal, invitation: nil, token: token)
               end
       """)},
      {:insert, "#{web}/controllers/invitation_html.ex", "<% :refused -> %>",
       "        <% _invalid -> %>\n",
       """
               <% :refused -> %>
                 <h1>This team is full</h1>
                 <p>{@refusal.explain}</p>
                 <p :if={@refusal.link}><a href={@refusal.link}>See the plans</a></p>
               <% _invalid -> %>
       """}
    ])
  end

  defp subscribers(true), do: "organizations"
  defp subscribers(false), do: "users"

  defp template(file, flags \\ []),
    do: LagrangeGen.Template.read(:lagrange_gen, "entitlements/" <> file, flags)
end
