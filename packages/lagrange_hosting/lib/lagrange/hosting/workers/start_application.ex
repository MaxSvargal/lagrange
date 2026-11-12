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

  @spec request(String.t(), non_neg_integer()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def request(sandbox_id, priority) do
    %{"sandbox_id" => sandbox_id}
    |> new(priority: priority)
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"sandbox_id" => sandbox_id}, priority: priority}) do
    case Ash.get(SandboxRecord, sandbox_id, authorize?: false) do
      {:ok, %{state: :running} = record} ->
        Lagrange.Hosting.StartGate.run(priority, :application, fn -> start(record) end)

      _stopped_or_gone ->
        :ok
    end
  end

  defp start(record) do
    with {:error, reason} <- ApplicationLiveness.start(record) do
      Logger.warning("sandbox #{record.id}: the application start failed: #{inspect(reason)}")
    end

    :ok
  end
end
