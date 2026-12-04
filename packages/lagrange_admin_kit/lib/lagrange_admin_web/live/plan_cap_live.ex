defmodule LagrangeAdminWeb.PlanCapLive do
  @moduledoc """
  `/agents/caps`: each plan's caps (`model-access/FR-029`): the highest tier,
  the highest effort and the budget per stage its runs may use. The resolver clamps every
  launch to them last.

  An operator granted `configures_agents?` publishes a plan's caps and rolls
  them back to an older version; each is a new version, audited.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  on_mount({LagrangeAdminWeb.AgentWriter, :guard})

  alias Lagrange.Engine.Profiles.Registry
  alias Lagrange.ModelAccess
  alias Lagrange.ModelAccess.Catalog
  alias LagrangeAdminWeb.Format

  @plans Lagrange.Tenancy.Plans.keys()
  @shown [:max_tier, :max_effort, :stage_budget_usd, :note, :reason]

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(page_title: "Plan caps", dialog: nil) |> load()}
  end

  defp load(socket) do
    operator = socket.assigns.current_user

    assign(socket,
      caps: Map.new(ModelAccess.current_plan_caps!(actor: operator), &{&1.plan, &1}),
      history: ModelAccess.plan_cap_history!(actor: operator)
    )
  end

  @impl true
  def handle_event("edit", %{"plan" => plan}, socket) do
    current =
      Enum.find_value(socket.assigns.caps, fn {key, cap} -> if to_string(key) == plan, do: cap end)

    params = %{
      "plan" => plan,
      "max_tier" => to_string((current && current.max_tier) || List.last(Catalog.tiers())),
      "max_effort" => (current && current.max_effort) || List.last(Catalog.efforts()),
      "stage_budget_usd" => budget(current && current.stage_budget_usd),
      "note" => ""
    }

    {:noreply,
     assign(socket,
       dialog: %{kind: :edit, form: cap_form(params, socket.assigns.current_user), error: nil}
     )}
  end

  def handle_event("publish", %{"cap" => params}, socket) do
    case AshPhoenix.Form.submit(socket.assigns.dialog.form, params: params) do
      {:ok, cap} ->
        {:noreply, done(socket, "Published the #{cap.plan} caps as version #{cap.version}.")}

      {:error, form} ->
        dialog = %{
          socket.assigns.dialog
          | form: form,
            error: Format.form_error(form, @shown)
        }

        {:noreply, assign(socket, dialog: dialog)}
    end
  end

  def handle_event("rollback", %{"id" => id}, socket) do
    case Enum.find(socket.assigns.history, &(&1.id == id)) do
      nil -> {:noreply, socket}
      row -> {:noreply, assign(socket, dialog: %{kind: :rollback, row: row, error: nil})}
    end
  end

  def handle_event(
        "confirm",
        %{"note" => note},
        %{assigns: %{dialog: %{row: row} = dialog}} = socket
      ) do
    case Registry.rollback(row, note, actor: socket.assigns.current_user) do
      {:ok, cap} ->
        {:noreply, done(socket, "Published the #{cap.plan} caps as version #{cap.version}.")}

      {:error, error} ->
        {:noreply, assign(socket, dialog: %{dialog | error: Format.error(error)})}
    end
  end

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, dialog: nil)}

  defp cap_form(params, operator) do
    Lagrange.ModelAccess.PlanCap
    |> AshPhoenix.Form.for_create(:publish,
      as: "cap",
      actor: operator,
      params: params,
      transform_params: fn params, _type ->
        Map.replace_lazy(params, "stage_budget_usd", &blank/1)
      end
    )
    |> to_form()
  end

  defp done(socket, message),
    do: socket |> assign(dialog: nil) |> load() |> put_flash(:info, message)

  defp blank(nil), do: nil
  defp blank(text), do: if(String.trim(text) == "", do: nil, else: String.trim(text))

  defp budget(nil), do: ""
  defp budget(%Decimal{} = usd), do: Decimal.to_string(usd, :normal)

  defp plans, do: @plans

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin_page
      socket={@socket}
      flash={@flash}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
      step_up={assigns[:step_up]}
    >
      <div id="plan-caps" class="space-y-6">
        <.page_header title="Plan caps">
          <p :if={!@writer?} id="read-only" class="text-sm text-base-content/70">
            Read only: changing agents needs the agent-configuration permission.
          </p>
        </.page_header>

        <.card>
          <.table
            id="caps-rows"
            table_id="caps"
            rows={plans()}
            class="table table-sm"
            row_attrs={fn plan -> %{"data-plan" => plan} end}
          >
            <:col :let={plan} label="Plan">{plan}</:col>
            <:col :let={plan} label="Highest tier">
              {(@caps[plan] && @caps[plan].max_tier) || "no cap"}
            </:col>
            <:col :let={plan} label="Highest effort">
              {(@caps[plan] && @caps[plan].max_effort) || "no cap"}
            </:col>
            <:col :let={plan} label="Budget per stage">
              {Format.usd(@caps[plan] && @caps[plan].stage_budget_usd, empty: "none")}
            </:col>
            <:col :let={plan} label="Version">
              {(@caps[plan] && "v#{@caps[plan].version}") || "—"}
            </:col>
            <:col :let={plan} label="">
              <.button :if={@writer?} phx-click="edit" phx-value-plan={plan} data-action="edit">
                Publish caps
              </.button>
            </:col>
          </.table>
        </.card>

        <.card :if={@writer? and match?(%{kind: :edit}, @dialog)} id="edit">
          <h2 class="card-title">Publish the {@dialog.form[:plan].value} caps</h2>
          <.form phx-auto-recover="ignore" for={@dialog.form} id="cap-form" phx-submit="publish">
            <input type="hidden" name="cap[plan]" value={@dialog.form[:plan].value} />
            <div class="grid gap-x-4 sm:grid-cols-3">
              <.input
                field={@dialog.form[:max_tier]}
                type="select"
                label="Highest tier"
                options={Catalog.tiers()}
              />
              <.input
                field={@dialog.form[:max_effort]}
                type="select"
                label="Highest effort"
                options={Catalog.efforts()}
              />
              <.input
                field={@dialog.form[:stage_budget_usd]}
                label="Budget per stage, USD (blank for none)"
              />
            </div>
            <.input field={@dialog.form[:note]} type="textarea" label="Note (required): why" />
            <p :if={@dialog.error} id="cap-error" class="text-error">{@dialog.error}</p>
            <div class="flex gap-2">
              <button type="submit" class="btn btn-primary">Publish</button>
              <button type="button" class="btn" phx-click="cancel">Cancel</button>
            </div>
          </.form>
        </.card>

        <.card :if={@writer? and match?(%{kind: :rollback}, @dialog)} id="confirm">
          <h2 class="card-title">
            Roll the {@dialog.row.plan} caps back to v{@dialog.row.version}
          </h2>
          <form phx-auto-recover="ignore" id="confirm-form" phx-submit="confirm">
            <.input name="note" value="" type="textarea" label="Note (required): why" />
            <p :if={@dialog.error} class="text-error">{@dialog.error}</p>
            <div class="flex gap-2">
              <button type="submit" class="btn btn-primary">Publish</button>
              <button type="button" class="btn" phx-click="cancel">Cancel</button>
            </div>
          </form>
        </.card>

        <.card title="Versions">
          <.table
            id="history-rows"
            table_id="history"
            rows={@history}
            class="table table-sm"
            row_attrs={
              fn row ->
                %{"id" => "cap-#{row.id}", "data-plan" => row.plan, "data-version" => row.version}
              end
            }
          >
            <:col :let={row} label="Plan">{row.plan}</:col>
            <:col :let={row} label="Version">v{row.version}</:col>
            <:col :let={row} label="Tier">{row.max_tier}</:col>
            <:col :let={row} label="Effort">{row.max_effort}</:col>
            <:col :let={row} label="Budget">{Format.usd(row.stage_budget_usd, empty: "none")}</:col>
            <:col :let={row} label="Note">{row.note}</:col>
            <:col :let={row} label="Published">{Format.datetime(row.inserted_at)}</:col>
            <:col :let={row} label="">
              <.button
                :if={@writer?}
                phx-click="rollback"
                phx-value-id={row.id}
                data-action="rollback"
              >
                Roll back to this
              </.button>
            </:col>
          </.table>
        </.card>
      </div>
    </Layouts.admin_page>
    """
  end
end
