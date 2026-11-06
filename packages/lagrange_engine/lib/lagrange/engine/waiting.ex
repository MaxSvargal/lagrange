defmodule Lagrange.Engine.Waiting do
  @moduledoc """
  The Planner stage's summary and waiting lines, written by a fast model
  beside the Planner's one call (`agents/FR-325`). Nothing here fails or
  delays the stage.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Prompt.Fragment
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.OutputContract
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Engine.Harness
  alias Lagrange.Engine.Workspace

  @schema %{
    "type" => "object",
    "properties" => %{
      "summary" => %{"type" => "string"},
      "waiting" => %{"type" => "array", "items" => %{"type" => "string"}}
    },
    "required" => ["summary", "waiting"],
    "additionalProperties" => false
  }

  @doc """
  Starts the fast model's call for `context`'s stage. Answers the task to
  `stop/1` when the stage is done, or `nil` when the reader is off.
  """
  @spec start(Context.t(), String.t() | nil) :: Task.t() | nil
  def start(%Context{} = context, objective) do
    if enabled?() and is_binary(objective) do
      Task.Supervisor.async_nolink(Lagrange.Engine.Config.task_supervisor(), fn ->
        announce(context, objective)
      end)
    end
  end

  @doc "Lets the call finish if it already has, and ends it otherwise."
  @spec stop(Task.t() | nil) :: :ok
  def stop(nil), do: :ok

  def stop(%Task{} = task) do
    _ = Task.yield(task, 0) || Task.shutdown(task, :brutal_kill)
    :ok
  end

  @doc "Asks the fast model and emits what it wrote on the stage."
  @spec announce(Context.t(), String.t()) :: :ok
  def announce(%Context{} = context, objective) do
    case ask(context, objective) do
      {:ok, %{"waiting" => [_ | _] = lines} = reading} ->
        emit(context, :plan, %{plan: %{"waiting" => lines}})

        with summary when is_binary(summary) and summary != "" <- reading["summary"] do
          emit(context, :model_output, %{"text" => summary, "phase" => "plan"})
        end

        :ok

      other ->
        Logger.info("agents: run #{context.run.id} has no waiting lines: #{inspect(other)}")
    end

    :ok
  rescue
    error ->
      Logger.warning("agents: the waiting lines failed: #{Exception.message(error)}")
      :ok
  end

  defp ask(context, objective) do
    attribution = %{
      tenant_ref: context.run.tenant_id,
      run_ref: context.run.id,
      environment_ref: :none,
      interaction_ref: "#{context.stage.id}:waiting",
      stage_ref: context.stage.id,
      call: "waiting"
    }

    text = prompt(context, objective)

    opts = [
      json_schema: @schema,
      tools: [],
      model:
        :lagrange_engine
        |> Lagrange.Config.get_env(__MODULE__, [])
        |> Keyword.get(:model, "claude-haiku-4-5-20251001"),
      effort: nil,
      fallback_model: nil,
      max_turns: 3,
      deadline_ms: 30_000,
      thinking: :off,
      session_id: Ash.UUID.generate()
    ]

    case Harness.invoke_metered(
           Harness.driver(),
           text,
           fn -> launch_paths(attribution) end,
           opts,
           attribution
         ) do
      {:ok, %{events: events}} -> reading(events)
      other -> {:error, other}
    end
  end

  defp reading(events) do
    case Wire.raw_result(events) do
      %{"structured_output" => %{} = reading} -> {:ok, reading}
      _none -> {:error, :reading_absent}
    end
  end

  @doc false
  def prompt(%Context{} = context, objective) do
    language = OutputContract.language_name(Context.locale(context)) || "English"

    Fragment.render(
      "reader.waiting",
      "text",
      %{objective: objective, language: language},
      context.profiles
    )
  end

  @doc false
  def launch_paths(attribution) do
    with {:ok, run_path} <- Workspace.run_path(attribution),
         {:ok, cwd} <- Workspace.workspace_path(attribution) do
      {:ok, %{storage_path: Path.join(run_path, "waiting"), cwd: cwd}}
    end
  end

  defp emit(context, kind, payload) do
    Engine.emit_run_event(
      %{run_id: context.run.id, kind: kind, stage_id: context.stage.id, payload: payload},
      scope: context.scope
    )
  end

  defp enabled?,
    do: Keyword.get(Lagrange.Config.get_env(:lagrange_engine, __MODULE__, []), :enabled, false)
end
