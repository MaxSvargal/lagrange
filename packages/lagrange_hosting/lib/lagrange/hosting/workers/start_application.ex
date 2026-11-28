defmodule Lagrange.Hosting.Workers.StartApplication do
  @moduledoc """
  Starts a running sandbox's application on the bounded `hosting_app_start`
  queue and holds the slot until it answers, its compile fails, or the hold
  ends (`sandbox/FR-285`), within `Lagrange.Hosting.StartGate`
  (`sandbox/FR-313`). A visitor's wake runs at priority 1, a boot recovery's
  at 3.
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :hosting_app_start,
    max_attempts: 1,
    unique: [keys: [:sandbox_id], period: :infinity, states: :incomplete]

  require Logger

  alias Lagrange.Hosting.ApplicationLiveness
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Wakes

  @doc "Queues the start; `wake` is the `Lagrange.Hosting.Wakes` a request's cold start carries."
  @spec request(String.t(), non_neg_integer(), Wakes.wake() | nil) ::
          {:ok, Oban.Job.t()} | {:error, term()}
  def request(sandbox_id, priority, wake \\ nil) do
    %{"sandbox_id" => sandbox_id, "wake" => wake}
    |> Map.reject(fn {_key, value} -> is_nil(value) end)
    |> new(priority: priority)
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"sandbox_id" => sandbox_id}} = job) do
    case Ash.get(SandboxRecord, sandbox_id, authorize?: false) do
      {:ok, %{state: :running} = record} ->
        Lagrange.Hosting.StartGate.run(job, :application, fn -> start(record, job) end)

      _stopped_or_gone ->
        :ok
    end
  end

  defp start(record, job) do
    case ApplicationLiveness.start(record) do
      :ok ->
        Wakes.ready(record, job.args["wake"], job.attempt)

      {:error, reason} ->
        Logger.warning("sandbox #{record.id}: the application start failed: #{inspect(reason)}")

      _nothing_built ->
        :ok
    end

    :ok
  end
end
