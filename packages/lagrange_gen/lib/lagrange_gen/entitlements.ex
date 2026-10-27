defmodule LagrangeGen.Entitlements do
  @moduledoc """
  Plans beside roles (`design/FR-339`): every scoped resource's writes are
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
        "lib/#{app}/accounts/refusal.ex" => spell.(refusal()),
        "lib/#{app}/accounts/checks/entitled.ex" => spell.(entitled(organizations?)),
        "lib/#{app}/accounts/changes/within.ex" => spell.(within(organizations?))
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
    otp = Macro.camelize(app)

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
    web = Macro.camelize(app) <> "Web"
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
    entitled = Macro.camelize(app) <> ".Billing.Entitled"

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

  @doc "`MyApp.Accounts.Refusal`: what a plan does not allow, said with where to change it."
  def refusal do
    ~S'''
    defmodule MyApp.Accounts.Refusal do
      @moduledoc "An operation the subscriber's plan does not allow, and where to change that (`design/FR-339`)."

      use Splode.Error, fields: [:explain, :link], class: :forbidden

      def message(%{explain: explain}), do: explain

      @doc "The refusal `error` carries, or nil."
      def find(%__MODULE__{} = refusal), do: refusal
      def find(%{errors: errors}) when is_list(errors), do: Enum.find_value(errors, &find/1)
      def find(_error), do: nil
    end
    '''
  end

  @doc "`MyApp.Accounts.Checks.Entitled`, for an application with or without organizations."
  def entitled(organizations?) do
    {subscriber, role} =
      if organizations? do
        {"""
           defp subscriber(_actor, %{tenant: organization}) when is_binary(organization), do: organization
           defp subscriber(_actor, _subject), do: nil
         """,
         """
           defp role_allows?(%{id: user_id}, organization, operation) do
             case MyApp.Accounts.Teams.role(user_id, organization) do
               nil -> false
               role -> MyApp.Accounts.Roles.allowed?(role, operation)
             end
           end

           defp role_allows?(_actor, _organization, _operation), do: false
         """}
      else
        {"""
           defp subscriber(%{id: user_id}, _subject) when is_binary(user_id), do: user_id
           defp subscriber(_actor, _subject), do: nil
         """,
         """
           defp role_allows?(_actor, _subscriber, _operation), do: true
         """}
      end

    """
    defmodule MyApp.Accounts.Checks.Entitled do
      @moduledoc \"\"\"
      The subscriber's plan grants the operation (`design/FR-339`). A role
      that may not run it is left to `Checks.Role`; a plan that does not grant
      it refuses with where to change the plan.
      \"\"\"

      use Ash.Policy.SimpleCheck

      @entitlements MyApp.Billing.Entitlements

      @impl true
      def describe(_opts), do: "the subscriber's plan grants the operation"

      @impl true
      def match?(actor, %{subject: subject, action: %{name: operation}}, _opts) do
        with subscriber when is_binary(subscriber) <- subscriber(actor, subject),
             true <- role_allows?(actor, subscriber, operation),
             true <- Code.ensure_loaded?(@entitlements),
             {:refused, refusal} <- apply(@entitlements, :check, [subscriber, operation]) do
          {:error, refusal}
        else
          _allowed -> true
        end
      end

      def match?(_actor, _context, _opts), do: true

    #{subscriber}
    #{role}end
    """
  end

  @doc "`MyApp.Accounts.Changes.Within`: a create under the plan's limit for its rows."
  def within(organizations?) do
    table = if organizations?, do: "organizations", else: "users"

    ~S'''
    defmodule MyApp.Accounts.Changes.Within do
      @moduledoc """
      A create stays within the subscriber's plan limit for its rows
      (`design/FR-339`, design D5). The count runs in the create's
      transaction with the subscriber's row locked, so two creates cannot
      both take the last place.
      """

      use Ash.Resource.Change

      require Ash.Query

      @entitlements MyApp.Billing.Entitlements

      @impl true
      def change(changeset, opts, context) do
        Ash.Changeset.before_action(changeset, fn changeset ->
          key = opts[:key] || changeset.resource |> Module.split() |> List.last()

          with subscriber when is_binary(subscriber) <- subscriber(changeset, opts, context),
               true <- Code.ensure_loaded?(@entitlements),
               {limit, plan} when is_integer(limit) <- apply(@entitlements, :limit, [subscriber, key]),
               :ok <- lock(subscriber),
               count when count >= limit <- count(changeset, opts, subscriber) do
            Ash.Changeset.add_error(changeset, apply(@entitlements, :over_limit, [subscriber, key, limit, plan]))
          else
            _within -> changeset
          end
        end)
      end

      defp subscriber(changeset, opts, context) do
        cond do
          attribute = opts[:subscriber] -> Ash.Changeset.get_attribute(changeset, attribute)
          is_binary(changeset.tenant) -> changeset.tenant
          match?(%{id: id} when is_binary(id), context.actor) -> context.actor.id
          true -> nil
        end
      end

      defp lock(subscriber) do
        {:ok, id} = Ecto.UUID.dump(subscriber)
        MyApp.Repo.query!("SELECT 1 FROM __TABLE__ WHERE id = $1 FOR UPDATE", [id])
        :ok
      end

      defp count(changeset, opts, subscriber) do
        case opts[:subscriber] do
          nil ->
            query =
              if is_binary(changeset.tenant),
                do: changeset.resource,
                else: Ash.Query.filter(changeset.resource, user_id == ^subscriber)

            Ash.count!(query, tenant: changeset.tenant, authorize?: false)

          attribute ->
            changeset.resource
            |> Ash.Query.filter(^ref(attribute) == ^subscriber)
            |> Ash.count!(authorize?: false)
        end
      end
    end
    '''
    |> String.replace("__TABLE__", table)
  end
end
