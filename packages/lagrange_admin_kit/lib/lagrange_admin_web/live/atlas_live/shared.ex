defmodule LagrangeAdminWeb.AtlasLive.Shared do
  @moduledoc "The atlas for a chosen plan, and the views' shared header (`admin-console/FR-025`)."
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :html

  require Phoenix.LiveView

  alias Lagrange.Engine.Atlas
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Profiles.Loader

  @plans Enum.map(Lagrange.Tenancy.Plans.keys(), &Atom.to_string/1)

  @doc "The plan `params` names, or Pro."
  @spec plan(map()) :: String.t()
  def plan(%{"plan" => plan}) when plan in @plans, do: plan
  def plan(_params), do: "pro"

  @doc "The registered pipelines the selector offers (`agents/FR-396`)."
  @spec pipelines() :: [String.t()]
  def pipelines, do: Enum.map(Pipelines.names(), &Atom.to_string/1)

  @doc "The pipeline `params` names, or the default one."
  @spec pipeline(map()) :: String.t()
  def pipeline(%{"pipeline" => pipeline} = params) when is_binary(pipeline) do
    if pipeline in pipelines(), do: pipeline, else: pipeline(Map.delete(params, "pipeline"))
  end

  def pipeline(_params), do: to_string(Pipelines.default())

  @doc "The query a path carries for `pipeline`: none for the default one."
  @spec pipeline_query(String.t()) :: keyword()
  def pipeline_query(pipeline) do
    if pipeline == to_string(Pipelines.default()), do: [], else: [pipeline: pipeline]
  end

  @doc """
  The profiles context and the atlas of `pipeline` for `plan`, as a launch on
  that plan resolves.
  """
  @spec load(String.t(), String.t() | nil) :: {Lagrange.Engine.Profiles.Context.t(), Atlas.t()}
  def load(plan, pipeline \\ nil) do
    context = Loader.context(%{plan: String.to_existing_atom(plan)}, nil)
    pipeline = pipeline(%{"pipeline" => pipeline})

    {context,
     Atlas.build(plan: plan, context: context, pipeline: String.to_existing_atom(pipeline))}
  end

  @doc """
  Builds `build` (a function of no arguments) on the connected socket and
  assigns it to `:view`, after the first HTML shows `view_result/1`'s loading text.
  """
  @spec assign_view(Phoenix.LiveView.Socket.t(), (-> term())) :: Phoenix.LiveView.Socket.t()
  def assign_view(socket, build),
    do:
      Phoenix.LiveView.assign_async(socket, :view, fn -> {:ok, %{view: build.()}} end,
        reset: true
      )

  attr :result, Phoenix.LiveView.AsyncResult, required: true
  slot :inner_block, required: true

  @doc "The atlas view while it builds, when it fails, and once built."
  def view_result(assigns) do
    ~H"""
    <.async_result :let={view} assign={@result}>
      <:loading>
        <p id="atlas-loading" class="text-sm">Building the atlas…</p>
      </:loading>
      <:failed>
        <p id="atlas-failed" class="text-error">The atlas could not be built.</p>
      </:failed>
      {render_slot(@inner_block, view)}
    </.async_result>
    """
  end

  attr :current, :atom, required: true
  attr :plan, :string, required: true
  attr :title, :string, required: true
  attr :pipeline, :string, default: nil

  @doc """
  The title, the links between the atlas views, the plan selector, and the
  pipeline selector when more than one pipeline is registered.
  """
  def header(assigns) do
    assigns = assign(assigns, plans: @plans, pipelines: pipelines())

    ~H"""
    <.page_header title={@title}>
      <nav class="flex flex-wrap gap-4 text-sm" aria-label="Agent system views">
        <.link
          :for={{id, label, path} <- views(@plan)}
          navigate={path}
          class={["link", id == @current && "font-semibold"]}
          aria-current={id == @current && "page"}
        >
          {label}
        </.link>
        <.link navigate={~p"/agents"} class="link">Agent matrix</.link>
      </nav>
      <form :if={@current in [:map, :inspector, :flow]} id="plan-selector" phx-change="plan">
        <label class="text-sm">
          Plan
          <select name="plan" class="select select-sm">
            <option :for={plan <- @plans} value={plan} selected={plan == @plan}>{plan}</option>
          </select>
        </label>
        <label :if={@pipeline && length(@pipelines) > 1} class="text-sm">
          Pipeline
          <select name="pipeline" class="select select-sm">
            <option :for={pipeline <- @pipelines} value={pipeline} selected={pipeline == @pipeline}>
              {pipeline}
            </option>
          </select>
        </label>
      </form>
    </.page_header>
    """
  end

  defp views(plan) do
    [
      {:map, "System map", ~p"/agents/map?#{[plan: plan]}"},
      {:flow, "Data flow", ~p"/agents/flow?#{[plan: plan]}"},
      {:live, "Live work", ~p"/agents/live"}
    ]
  end

  @doc "A profile's effort ladder as one line."
  @spec ladder([map()]) :: String.t()
  def ladder([]), do: "default"

  def ladder(rungs),
    do:
      Enum.map_join(rungs, " → ", fn rung -> "#{rung.effort || "default"}#{tier(rung.tier)}" end)

  defp tier(nil), do: ""
  defp tier(tier), do: " (#{tier})"

  @doc "A list of tool names, or the CLI's default set."
  @spec tools(String.t() | [String.t()]) :: String.t()
  def tools("default"), do: "default"
  def tools([]), do: "none"
  def tools(tools), do: Enum.join(tools, ", ")
end
