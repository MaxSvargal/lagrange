defmodule Lagrange.Engine.Flow.Signals do
  @moduledoc """
  Signals to a flow run (`agents/FR-465`, `agents/FR-468`): each is a
  `:signal_received` event written under the run's lock, and a run waiting
  for one gets a check job. A `wait on: {:signal, name}` takes the oldest
  signal of that name no earlier wait took. A signal a detached step
  `forwards:` reaches its child too (`engine/FR-607`).
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Flow.Info
  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Flow.Step
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Port.AgentRuns.Refused
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts

  @doc "Sends `name` to the run the caller's scope can read. See `Lagrange.Engine.Flow.signal/4`."
  @spec send(String.t(), atom() | String.t(), map(), keyword()) :: :ok | {:error, term()}
  def send(run_id, name, payload, opts) do
    with {:ok, run} <- Engine.get_run(run_id, opts), do: deliver(run.id, name, payload)
  end

  @doc "Tells a child's parent the child ended, with its state and last result."
  @spec child_finished(Run.t()) :: :ok | {:error, term()}
  def child_finished(%Run{parent_run_id: parent} = child) when is_binary(parent) do
    deliver(parent, :child_finished, %{
      "child_run_id" => child.id,
      "state" => to_string(child.state),
      "result" => last_result(child.id)
    })
  end

  @doc """
  Writes the signal for `run_id` as the platform, and wakes a waiting run's
  check. Whether the run is over is decided under the run's lock, in the
  transaction that would write the signal: a run found over answers
  `{:error, {:run_finished, state}}` and takes nothing (`engine/FR-572`).
  """
  @spec deliver(String.t(), atom() | String.t(), map()) :: :ok | {:error, term()}
  def deliver(run_id, name, payload) do
    [Run, RunEvent, Stage]
    |> Events.transact(fn ->
      case locked(run_id) do
        {:ok, %Run{state: state}} when state in [:completed, :failed, :cancelled, :expired] ->
          {:error, {:run_finished, state}}

        {:ok, run} ->
          Engine.emit_run_event!(
            %{
              run_id: run.id,
              kind: :signal_received,
              payload: %{"name" => to_string(name), "payload" => payload}
            },
            authorize?: false
          )

          if run.state == :waiting, do: {:ok, _job} = Runner.enqueue(run.id, run.current_stage)
          {:ok, run}

        {:error, reason} ->
          {:error, reason}
      end
    end)
    |> case do
      {:ok, {:ok, %Run{} = run}} -> forward(run, name, payload)
      {:ok, %Run{} = run} -> forward(run, name, payload)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Reads the answer of a signal the platform sent as `sender` to `run_id`
  (`engine/FR-594`): a run already over is logged at debug; any other
  refusal is a warning naming the sender, the run and the reason, and the
  telemetry event `[:lagrange, :engine, :signal, :refused]`. Always `:ok`.
  """
  @spec sent(String.t(), String.t(), term()) :: :ok
  def sent(sender, run_id, {:error, error}) do
    case Refused.from(error) do
      %Refused{reason: :run_finished, detail: state} ->
        Logger.debug("#{sender}: run #{run_id} is #{state} and took no signal (:run_finished)")

      %Refused{reason: reason} = refused ->
        Logger.warning("#{sender}: run #{run_id} refused its signal: #{inspect(refused.detail)}")

        :telemetry.execute([:lagrange, :engine, :signal, :refused], %{count: 1}, %{
          sender: sender,
          run_id: run_id,
          reason: reason
        })
    end

    :ok
  end

  def sent(_sender, _run_id, _answer), do: :ok

  # Hands `name` on to each detached child whose step `forwards:` it
  # (`engine/FR-607`); a child already over takes none.
  defp forward(%Run{origin: :flow} = run, name, payload) do
    name = to_string(name)

    with {:ok, module} <- Pipelines.fetch(run.pipeline),
         [_ | _] = roles <- forwarding(module, name) do
      run_id = run.id

      Stage
      |> Ash.Query.filter(run_id == ^run_id and role in ^roles and step_kind == :flow)
      |> Ash.read!(authorize?: false)
      |> Enum.each(fn %Stage{input: input} ->
        case deliver(input["child_run_id"], name, payload) do
          {:error, {:run_finished, _state}} ->
            :ok

          {:error, error} ->
            Logger.warning(
              "engine: run #{run_id} did not forward #{name} to #{input["child_run_id"]}: #{inspect(error)}"
            )

          _sent ->
            :ok
        end
      end)
    end

    :ok
  end

  defp forward(_run, _name, _payload), do: :ok

  defp forwarding(module, name) do
    for %Step{detached: true, forwards: forwards} = step <- Info.steps(module),
        name in Enum.map(forwards, &to_string/1),
        do: step.name
  end

  @doc """
  The oldest `:signal_received` named `name` on `run_id` whose `seq` is not
  in `taken`, narrowed by `match` on its payload (`nil` for any).
  """
  @spec oldest(String.t(), String.t(), [integer()], map() | nil) :: RunEvent.t() | nil
  def oldest(run_id, name, taken, match \\ nil) do
    RunEvent
    |> Ash.Query.filter(
      run_id == ^run_id and kind == :signal_received and
        fragment("(?->>'name')", payload) == ^name and seq not in ^taken
    )
    |> narrow(match)
    |> Ash.Query.sort(seq: :asc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!(authorize?: false)
  end

  defp narrow(query, nil), do: query

  defp narrow(query, %{"child_run_id" => child}),
    do: Ash.Query.filter(query, fragment("(?->'payload'->>'child_run_id')", payload) == ^child)

  defp narrow(query, %{"job_ref" => ref}),
    do: Ash.Query.filter(query, fragment("(?->'payload'->>'job_ref')", payload) == ^ref)

  defp locked(run_id) do
    Run
    |> Ash.Query.filter(id == ^run_id)
    |> Ash.Query.lock("FOR UPDATE")
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, nil} -> {:error, {:run_not_found, run_id}}
      other -> other
    end
  end

  @doc "The result of the last top-level step `run_id` finished, or `nil`."
  @spec last_result(String.t()) :: map() | nil
  def last_result(run_id) do
    Stage
    |> Ash.Query.filter(
      run_id == ^run_id and not is_nil(finished_at) and is_nil(item) and is_nil(variant)
    )
    |> Ash.Query.sort(inserted_at: :desc, id: :desc)
    |> Ash.Query.limit(1)
    |> Ash.Query.select([:id])
    |> Ash.read_one!(authorize?: false)
    |> case do
      %Stage{} = stage -> StageProducts.get(stage, :output)
      nil -> nil
    end
  end
end
