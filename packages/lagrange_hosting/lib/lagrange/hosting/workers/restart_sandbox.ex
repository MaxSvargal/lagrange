defmodule Lagrange.Hosting.Workers.RestartSandbox do
  @moduledoc """
  Starts a sandbox again after its gateway was lost (`sandbox/FR-281`): stops
  what is left of it and starts it on a gateway with room, or waits for one,
  then tells the edge and the preview where it runs now.
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :hosting_cold_start,
    max_attempts: 3,
    unique: [keys: [:sandbox_id], period: 60, states: [:available, :scheduled, :retryable]]

  require Logger

  alias Lagrange.Hosting.Lifecycle
  alias Lagrange.Hosting.SandboxRecord

  @doc "Queues the restart of `sandbox_id`."
  @spec restart(String.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def restart(sandbox_id), do: %{"sandbox_id" => sandbox_id} |> new() |> Oban.insert()

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"sandbox_id" => sandbox_id}, priority: priority}) do
    case Ash.get(SandboxRecord, sandbox_id, authorize?: false) do
      {:ok, %{state: state} = record} when state in [:running, :starting] ->
        Lagrange.Hosting.StartGate.run(priority, :sandbox, fn -> stop_and_start(record) end)

      _stopped_or_gone ->
        :ok
    end
  end

  defp stop_and_start(record) do
    with {:ok, stopped} <- stop(record),
         {:ok, started} <- Lifecycle.start_sandbox(stopped) do
      Lagrange.Hosting.Routing.EdgePush.push(started.environment_ref)
      Lagrange.Hosting.StatusWatcher.invalidate(started.environment_ref)
      :ok
    end
  end

  defp stop(record) do
    case Lifecycle.stop_sandbox(record) do
      {:ok, stopped} ->
        {:ok, stopped}

      {:error, reason} ->
        Logger.warning(
          "sandbox #{record.id}: its lost gateway's stop failed (#{inspect(reason)}); " <>
            "recording it stopped"
        )

        record
        |> Ash.Changeset.for_update(:mark_stopped, %{}, authorize?: false)
        |> Ash.update()
    end
  end
end
