defmodule Lagrange.Engine.Run.Request do
  @moduledoc """
  `Run.:request`: reads the thread, routes, admits and enqueues the first
  stage (`api/FR-002`). Studio's `Port.Live.start_run/3` and `POST /runs`
  both start a run here. A caller inside the platform passes its extra
  options (environment, route, origin, ...) as `context: %{request: opts}`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.ManualCreate

  defmodule Refused do
    @moduledoc """
    A run start refusal the engine no longer raises: `Run.:request` refuses
    with `Lagrange.Engine.Port.AgentRuns.Refused`, and
    `mix lagrange_kernel.upgrade` moves a product's match onto it
    (`engine/FR-574`).
    """
    @moduledoc tier: :internal
    use Splode.Error, fields: [:reason], class: :invalid

    def message(%{reason: :no_pipeline_registered}),
      do: "the run could not start: #{Lagrange.Engine.Pipelines.none_registered()}"

    def message(%{reason: reason}), do: "the run could not start: #{inspect(reason)}"
  end

  alias Lagrange.Engine
  alias Lagrange.Engine.Conversation
  alias Lagrange.Engine.Evals.Experiments
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Routes
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Workers.StageWorker

  @impl true
  def create(changeset, _opts, context) do
    thread_id = Ash.Changeset.get_argument(changeset, :thread_id)
    instruction = Ash.Changeset.get_argument(changeset, :instruction)
    opts = request_opts(changeset)

    with {:ok, scope} <- scope(changeset, context),
         {:ok, thread} <- Engine.get_thread(thread_id, scope: scope),
         :ok <- open?(thread),
         {:ok, conversation} <- Conversation.for_thread(thread.id, nil, scope: scope),
         :ok <- registered(opts[:pipeline]),
         draft = draft(thread, instruction, opts, scope),
         {:ok, start} <- start(draft.route),
         {:ok, run} <- admit(draft, start, opts, scope),
         {:ok, _job} <- enqueue(run, first_step(run, start, opts), instruction, conversation) do
      {:ok, run}
    else
      {:error, reason} -> {:error, AgentRuns.Refused.run_not_started(reason)}
    end
  end

  defp request_opts(changeset) do
    opts = Map.get(changeset.context, :request, [])

    case Ash.Changeset.get_argument(changeset, :pipeline) do
      nil -> opts
      pipeline -> Keyword.put(opts, :pipeline, pipeline)
    end
  end

  defp scope(%{context: %{tenant_id: tenant_id}}, context) when is_binary(tenant_id),
    do: Lagrange.Scope.for_tenant(tenant_id, actor: context.actor)

  defp scope(_changeset, _context), do: {:error, :tenant_not_determinable}

  defp registered(pipeline) do
    case Pipelines.fetch(pipeline) do
      {:ok, _module} -> :ok
      :error when is_nil(pipeline) -> {:error, :no_pipeline_registered}
      :error -> {:error, {:unregistered_pipeline, pipeline}}
    end
  end

  defp open?(%{state: :active}), do: :ok
  defp open?(%{id: id, state: state}), do: {:error, {:thread_not_open, id, state}}

  defp draft(thread, instruction, opts, scope) do
    %Run{
      tenant_id: thread.tenant_id,
      thread_id: thread.id,
      project_id: thread.project_id,
      instruction: instruction,
      route: Keyword.get_lazy(opts, :route, fn -> Pipelines.default_route(opts[:pipeline]) end),
      pipeline: Keyword.get(opts, :pipeline),
      route_decided_by: Keyword.get(opts, :route_decided_by, :rule),
      route_reason: Keyword.get(opts, :route_reason, :backfill),
      route_facts: Keyword.get(opts, :route_facts, %{}),
      origin: Keyword.get(opts, :origin, :live),
      executor_mode: Keyword.get(opts, :executor_mode, :live),
      experiment_arm_id: Keyword.get(opts, :experiment_arm_id),
      scope_snapshot: snapshot(thread, scope),
      message_id: Keyword.get(opts, :message_id)
    }
    |> assign_arm(scope)
  end

  defp assign_arm(%Run{experiment_arm_id: nil} = draft, scope),
    do: %{draft | experiment_arm_id: Experiments.arm_for(draft, scope: scope)}

  defp assign_arm(draft, _scope), do: draft

  defp start(route) do
    case Routes.start(route) do
      nil -> {:error, {:parked_route, route}}
      step -> {:ok, %{step: step}}
    end
  end

  defp admit(draft, %{step: {role, _pass}}, opts, scope) do
    draft
    |> Map.take([
      :tenant_id,
      :thread_id,
      :project_id,
      :instruction,
      :route,
      :route_decided_by,
      :route_reason,
      :origin,
      :executor_mode,
      :experiment_arm_id,
      :scope_snapshot,
      :message_id,
      :pipeline
    ])
    |> Map.reject(fn {key, value} -> key == :pipeline and is_nil(value) end)
    |> Map.merge(%{
      # ⚠️ From the caller, never picked from the thread: a project has many
      # environments, and a project with several arrives here as `nil`.
      environment_id: Keyword.get(opts, :environment_id),
      starting_stage: Keyword.get(opts, :starting_stage, role),
      project_plan_id: Keyword.get(opts, :project_plan_id),
      route_facts: draft.route_facts
    })
    |> Engine.admit_run(scope: scope)
  end

  # A string locale: the snapshot is a JSON map every stage reads back.
  defp snapshot(thread, %{actor: %{locale: locale}}) when is_atom(locale) and not is_nil(locale),
    do: %{"tenant_id" => thread.tenant_id, "locale" => Atom.to_string(locale)}

  defp snapshot(thread, _scope), do: %{"tenant_id" => thread.tenant_id}

  defp enqueue(run, step, instruction, []) do
    StageWorker.enqueue(run, step, %{"objective" => instruction})
  end

  defp enqueue(run, step, instruction, conversation) do
    StageWorker.enqueue(run, step, %{
      "objective" => instruction,
      "conversation" => conversation
    })
  end

  defp first_step(run, %{step: step}, opts) do
    if Keyword.has_key?(opts, :starting_stage), do: run.starting_stage, else: step
  end
end
