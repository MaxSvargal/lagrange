defmodule LagrangeAdminWeb.ModelTierLive do
  @moduledoc """
  `/agents/tiers`: which model, provider and backend kind each tier runs on
  (`model-access/FR-028`, `FR-051`).

  Each tier shows the binding in force, whether it is a published version or
  the environment's shipped one, and a published binding a later catalog
  rejects, which runs on the shipped binding instead. An operator
  granted `configures_agents?` binds a tier, with the catalog's check shown as
  the model and provider are chosen, and rolls a tier back to an older
  binding; each is a new version, audited.

  The CLI fallback model a shipped profile launches with is shown apart: it
  is the environment's configuration, not a tier (`admin-console/FR-035`).
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  on_mount({LagrangeAdminWeb.AgentWriter, :guard})

  alias Lagrange.Engine.Profiles.Changes.Validate
  alias Lagrange.Engine.Profiles.Defaults
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Profiles.Registry
  alias Lagrange.ModelAccess
  alias Lagrange.ModelAccess.Catalog
  alias LagrangeAdminWeb.Format

  @shown [:name, :model, :provider, :backend, :note, :reason]

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(page_title: "Model tiers", dialog: nil) |> load()}
  end

  defp load(socket) do
    operator = socket.assigns.current_user

    assign(socket,
      bindings: Loader.tiers(),
      fallback: Defaults.fallback_model(),
      stale: Loader.stale_tiers(),
      history: ModelAccess.tier_history!(actor: operator)
    )
  end

  @impl true
  def handle_event("bind", params, socket) do
    tier = params["tier"] || "balanced"
    current = socket.assigns.bindings[Catalog.tier(tier)] || %{}

    params = %{
      "name" => tier,
      "model" => current[:model] || "",
      "provider" => to_string(current[:provider] || "anthropic"),
      "backend" => to_string(current[:backend] || "delegated_cli"),
      "note" => ""
    }

    {:noreply,
     assign(socket,
       dialog: %{kind: :bind, form: bind_form(params, socket.assigns.current_user), error: nil}
     )}
  end

  def handle_event(
        "change",
        %{"tier" => params},
        %{assigns: %{dialog: %{kind: :bind, form: form}}} = socket
      ),
      do:
        {:noreply,
         assign(socket,
           dialog: %{socket.assigns.dialog | form: AshPhoenix.Form.validate(form, params)}
         )}

  def handle_event("publish", %{"tier" => params}, socket) do
    case AshPhoenix.Form.submit(socket.assigns.dialog.form, params: params) do
      {:ok, tier} ->
        {:noreply, done(socket, "Bound #{tier.name} as version #{tier.version}.")}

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
      {:ok, tier} ->
        {:noreply, done(socket, "Published #{tier.name} version #{tier.version}.")}

      {:error, error} ->
        {:noreply, assign(socket, dialog: %{dialog | error: Format.error(error)})}
    end
  end

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, dialog: nil)}

  defp bind_form(params, operator) do
    Lagrange.ModelAccess.Tier
    |> AshPhoenix.Form.for_create(:publish,
      as: "tier",
      actor: operator,
      params: params,
      transform_params: fn params, _type -> Map.put_new(params, "backend", "delegated_cli") end
    )
    |> to_form()
  end

  defp done(socket, message),
    do: socket |> assign(dialog: nil) |> load() |> put_flash(:info, message)

  @doc "The catalog's word on a model on a provider, as the form shows it."
  @spec check(String.t() | nil, String.t() | nil) :: :ok | {:error, String.t()}
  def check(model, provider) do
    provider = Catalog.provider(provider)

    case model && provider && Catalog.check(model, provider) do
      :ok -> :ok
      {:error, reason} -> {:error, Validate.refusal(reason, model, provider)}
      _incomplete -> {:error, "choose a model and a provider"}
    end
  end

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
      <div id="model-tiers" class="space-y-6">
        <.page_header title="Model tiers">
          <.button :if={@writer?} id="bind-new" phx-click="bind">Bind a tier</.button>
          <p :if={!@writer?} id="read-only" class="text-sm text-base-content/70">
            Read only: changing agents needs the agent-configuration permission.
          </p>
        </.page_header>

        <div :if={@stale != []} id="stale-tiers" role="alert" class="alert alert-warning">
          <ul>
            <li :for={row <- @stale} data-tier={row.name}>
              {row.name} v{row.version} is bound to {row.model} on {row.provider}, but {row.reason}; it runs on its shipped binding.
            </li>
          </ul>
        </div>

        <.card title="In force">
          <.table
            id="bindings-rows"
            table_id="bindings"
            rows={Catalog.tiers()}
            class="table table-sm"
            row_attrs={fn tier -> %{"data-tier" => tier} end}
          >
            <:col :let={tier} label="Tier">{tier}</:col>
            <:col :let={tier} label="Model">{(@bindings[tier] || %{})[:model] || "unbound"}</:col>
            <:col :let={tier} label="Provider">{(@bindings[tier] || %{})[:provider] || "—"}</:col>
            <:col :let={tier} label="Backend">{(@bindings[tier] || %{})[:backend] || "—"}</:col>
            <:col :let={tier} label="Source">{source(@bindings[tier])}</:col>
          </.table>
          <p id="fallback" class="text-sm" data-fallback={@fallback || "none"}>
            CLI fallback: <span class="font-mono">{@fallback || "none"}</span>, from this environment's configuration (<code>Cli.Args</code> <code>fallback_model</code>), not from a tier. A profile that sets a fallback tier uses that tier's model instead.
          </p>
        </.card>

        <.card :if={@writer? and match?(%{kind: :bind}, @dialog)} id="bind" title="Bind a tier">
          <.form for={@dialog.form} id="bind-form" phx-change="change" phx-submit="publish">
            <div class="grid gap-x-4 sm:grid-cols-4">
              <.input
                field={@dialog.form[:name]}
                type="select"
                label="Tier"
                options={Catalog.tiers()}
              />
              <.input
                field={@dialog.form[:model]}
                type="select"
                label="Model"
                prompt="Choose a model"
                options={Enum.sort(Map.keys(Catalog.models()))}
              />
              <.input
                field={@dialog.form[:provider]}
                type="select"
                label="Provider"
                options={Catalog.providers()}
              />
              <.input
                field={@dialog.form[:backend]}
                type="select"
                label="Backend"
                options={[{"Delegated CLI", "delegated_cli"}, {"Platform loop over the API", "api"}]}
              />
            </div>
            <p id="catalog-check" class="text-sm">
              <%= case check(@dialog.form[:model].value, @dialog.form[:provider].value) do %>
                <% :ok -> %>
                  <span class="text-success">The catalog accepts this binding.</span>
                <% {:error, reason} -> %>
                  <span class="text-error">Refused: {reason}.</span>
              <% end %>
            </p>
            <.input field={@dialog.form[:note]} type="textarea" label="Note (required): why" />
            <p :if={@dialog.error} id="bind-error" class="text-error">{@dialog.error}</p>
            <div class="flex gap-2">
              <button type="submit" class="btn btn-primary">Publish</button>
              <button type="button" class="btn" phx-click="cancel">Cancel</button>
            </div>
          </.form>
        </.card>

        <.card :if={@writer? and match?(%{kind: :rollback}, @dialog)} id="confirm">
          <h2 class="card-title">Roll {@dialog.row.name} back to v{@dialog.row.version}</h2>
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
          <p :if={@history == []} class="text-base-content/60">
            None published: every tier runs on this environment's shipped binding.
          </p>
          <.table
            :if={@history != []}
            id="history-rows"
            table_id="history"
            rows={@history}
            class="table table-sm"
            row_attrs={
              fn row ->
                %{"id" => "tier-#{row.id}", "data-tier" => row.name, "data-version" => row.version}
              end
            }
          >
            <:col :let={row} label="Tier">{row.name}</:col>
            <:col :let={row} label="Version">v{row.version}</:col>
            <:col :let={row} label="Model">{row.model}</:col>
            <:col :let={row} label="Provider">{row.provider}</:col>
            <:col :let={row} label="Backend">{row.backend}</:col>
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

  defp source(nil), do: "—"
  defp source(%{version: version}) when is_integer(version), do: "published v#{version}"
  defp source(_shipped), do: "shipped"
end
