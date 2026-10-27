defmodule LagrangeAdminWeb.ImageModelLive do
  @moduledoc """
  `/agents/images`: the image models, their prices and markup
  (`billing/FR-010`, `model-access/FR-036`).

  Every operator reads the models in force and their history; an operator
  granted `configures_agents?` publishes a model's next version, audited.
  Which model a tenant uses, and at what size, is the `image.generate`
  profile, edited on its own agent page.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  on_mount {LagrangeAdminWeb.AgentWriter, :guard}

  alias Lagrange.ModelAccess
  alias Lagrange.ModelAccess.ImageModel
  alias LagrangeAdminWeb.Format

  @prices [:input_usd_per_mtok, :output_text_usd_per_mtok, :output_image_usd_per_mtok]

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(page_title: "Image models", dialog: nil) |> load()}
  end

  defp load(socket) do
    operator = socket.assigns.current_user

    assign(socket,
      models: ModelAccess.current_image_models!(actor: operator, query: [sort: [model: :asc]]),
      history: ModelAccess.image_model_history!(actor: operator)
    )
  end

  @impl true
  def handle_event("edit", params, socket) do
    params =
      case Enum.find(socket.assigns.models, &(&1.model == params["model"])) do
        nil ->
          %{"model" => "", "label" => "", "enabled" => "true", "sizes" => ["1K"], "markup" => "1"}

        model ->
          %{
            "model" => model.model,
            "label" => model.label,
            "enabled" => to_string(model.enabled),
            "sizes" => Enum.map(model.sizes, &to_string/1),
            "markup" => Decimal.to_string(model.markup, :normal)
          }
          |> Map.merge(
            Map.new(@prices, &{to_string(&1), Decimal.to_string(Map.fetch!(model, &1), :normal)})
          )
      end

    {:noreply,
     assign(socket, dialog: %{form: model_form(Map.put(params, "note", "")), error: nil})}
  end

  def handle_event("change", %{"image_model" => params}, %{assigns: %{dialog: %{}}} = socket),
    do: {:noreply, assign(socket, dialog: %{socket.assigns.dialog | form: model_form(params)})}

  def handle_event("publish", %{"image_model" => params}, socket) do
    attrs = %{
      model: params["model"],
      label: params["label"],
      enabled: params["enabled"] == "true",
      sizes: Enum.reject(List.wrap(params["sizes"]), &(&1 == "")),
      input_usd_per_mtok: params["input_usd_per_mtok"],
      output_text_usd_per_mtok: params["output_text_usd_per_mtok"],
      output_image_usd_per_mtok: params["output_image_usd_per_mtok"],
      markup: params["markup"],
      note: params["note"] || "",
      author_id: socket.assigns.current_user.id
    }

    case ModelAccess.publish_image_model(attrs, actor: socket.assigns.current_user) do
      {:ok, model} ->
        {:noreply,
         socket
         |> assign(dialog: nil)
         |> load()
         |> put_flash(:info, "Published #{model.model} version #{model.version}.")}

      {:error, error} ->
        dialog = %{socket.assigns.dialog | form: model_form(params), error: refusal(error)}
        {:noreply, assign(socket, dialog: dialog)}
    end
  end

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, dialog: nil)}

  defp refusal(%{errors: [_ | _] = errors}),
    do: errors |> Enum.map(&refusal/1) |> Enum.uniq() |> Enum.join("; ")

  defp refusal(%{field: field} = error) when is_atom(field) and not is_nil(field),
    do: "#{String.replace(to_string(field), "_", " ")} #{Format.error(error)}"

  defp refusal(error), do: Format.error(error)

  defp model_form(params), do: to_form(params, as: :image_model)

  @impl true
  def render(assigns) do
    assigns = assign(assigns, sizes: Enum.map(ImageModel.sizes(), &to_string/1))

    ~H"""
    <Layouts.admin
      socket={@socket}
      flash={@flash}
      fluid?={false}
      live_resource={nil}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
    >
      <div id="image-models" class="space-y-6">
        <.page_header title="Image models">
          <.button :if={@writer?} id="publish-new" phx-click="edit">Add a model</.button>
          <p :if={!@writer?} id="read-only" class="text-sm text-base-content/70">
            Read only: changing agents needs the agent-configuration permission.
          </p>
        </.page_header>

        <p class="text-sm">
          Prices are the provider's, in USD per million tokens; the markup multiplies them before they become credits. Which model a tenant uses, and the largest size, is the <.link
            navigate={~p"/agents/profiles/image.generate"}
            id="image-profile"
            class="link"
          >
            image.generate profile
          </.link>.
        </p>

        <.card title="In force">
          <p :if={@models == []} class="text-base-content/60">
            None published: image generation offers no model.
          </p>
          <.table
            :if={@models != []}
            id="models-rows"
            table_id="models"
            rows={@models}
            class="table table-sm"
            row_attrs={
              fn model -> %{"data-model" => model.model, "data-version" => model.version} end
            }
          >
            <:col :let={model} label="Model">
              <span class="font-mono">{model.model}</span>
              <span class="text-base-content/60">{model.label}</span>
            </:col>
            <:col :let={model} label="Version">v{model.version}</:col>
            <:col :let={model} label="Enabled">{if model.enabled, do: "yes", else: "no"}</:col>
            <:col :let={model} label="Sizes">{Enum.join(model.sizes, ", ")}</:col>
            <:col :let={model} label="Input">{model.input_usd_per_mtok}</:col>
            <:col :let={model} label="Text out">{model.output_text_usd_per_mtok}</:col>
            <:col :let={model} label="Image out">{model.output_image_usd_per_mtok}</:col>
            <:col :let={model} label="Markup">×{model.markup}</:col>
            <:col :let={model} label="">
              <.button
                :if={@writer?}
                phx-click="edit"
                phx-value-model={model.model}
                data-action="edit"
              >
                Publish a new version
              </.button>
            </:col>
          </.table>
        </.card>

        <.card :if={@writer? and @dialog} id="publish" title="Publish an image model">
          <.form for={@dialog.form} id="publish-form" phx-change="change" phx-submit="publish">
            <div class="grid gap-x-4 sm:grid-cols-2">
              <.input field={@dialog.form[:model]} label="Model id" />
              <.input field={@dialog.form[:label]} label="Label" />
            </div>
            <.input
              field={@dialog.form[:enabled]}
              type="select"
              label="Enabled"
              options={[{"yes", "true"}, {"no", "false"}]}
            />
            <.input
              field={@dialog.form[:sizes]}
              type="select"
              multiple
              label="Sizes"
              options={@sizes}
            />
            <div class="grid gap-x-4 sm:grid-cols-4">
              <.input field={@dialog.form[:input_usd_per_mtok]} label="Input, USD/Mtok" />
              <.input field={@dialog.form[:output_text_usd_per_mtok]} label="Text out, USD/Mtok" />
              <.input
                field={@dialog.form[:output_image_usd_per_mtok]}
                label="Image out, USD/Mtok"
              />
              <.input field={@dialog.form[:markup]} label="Markup" />
            </div>
            <.input field={@dialog.form[:note]} type="textarea" label="Note (required): why" />
            <p :if={@dialog.error} id="publish-error" class="text-error">{@dialog.error}</p>
            <div class="flex gap-2">
              <button type="submit" class="btn btn-primary">Publish</button>
              <button type="button" class="btn" phx-click="cancel">Cancel</button>
            </div>
          </.form>
        </.card>

        <.card title="Versions">
          <.table
            id="history-rows"
            table_id="history"
            rows={@history}
            class="table table-sm"
            row_attrs={
              fn row ->
                %{
                  "id" => "image-model-#{row.id}",
                  "data-model" => row.model,
                  "data-version" => row.version
                }
              end
            }
          >
            <:col :let={row} label="Model">{row.model}</:col>
            <:col :let={row} label="Version">v{row.version}</:col>
            <:col :let={row} label="Enabled">{if row.enabled, do: "yes", else: "no"}</:col>
            <:col :let={row} label="Image out">{row.output_image_usd_per_mtok}</:col>
            <:col :let={row} label="Markup">×{row.markup}</:col>
            <:col :let={row} label="Note">{row.note}</:col>
            <:col :let={row} label="Published">{Format.datetime(row.inserted_at)}</:col>
          </.table>
        </.card>
      </div>
    </Layouts.admin>
    """
  end
end
