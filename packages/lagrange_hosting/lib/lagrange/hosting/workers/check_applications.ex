defmodule Lagrange.Hosting.Workers.CheckApplications do
  @moduledoc """
  Every minute, connects to the address the edge dials for each running
  sandbox and queues a `RestartApplication` for each one that does not
  answer (`sandbox/FR-284`), then moves the stranded sandboxes' alert
  (`sandbox/FR-305`) and resolves the sent back notices.
  `sandbox_id` checks one sandbox, for the edge's fallback
  (`routing/FR-058`), and leaves the alerts alone.
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :hosting_reconcile,
    max_attempts: 1,
    unique: [keys: [:sandbox_id], period: 30, states: [:available, :scheduled]]

  require Ash.Query

  alias Lagrange.Hosting.ApplicationLiveness
  alias Lagrange.Hosting.OutageNotice
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.StrandedSandboxes
  alias Lagrange.Hosting.Workers.RestartApplication

  @max_concurrency 20

  @spec request(String.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def request(sandbox_id), do: %{"sandbox_id" => sandbox_id} |> new() |> Oban.insert()

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    args
    |> running()
    |> Task.async_stream(&{&1, ApplicationLiveness.answers?(&1)},
      max_concurrency: @max_concurrency,
      timeout: :infinity
    )
    |> Enum.each(fn {:ok, {record, answers?}} -> checked(record, answers?) end)

    unless args["sandbox_id"] do
      StrandedSandboxes.evaluate()
      OutageNotice.settle(DateTime.utc_now())
    end

    :ok
  end

  defp running(args) do
    SandboxRecord
    |> Ash.Query.filter(state == :running)
    |> only(args["sandbox_id"])
    |> Ash.read!(authorize?: false)
  end

  defp only(query, nil), do: query
  defp only(query, sandbox_id), do: Ash.Query.filter(query, id == ^sandbox_id)

  defp checked(record, true), do: OutageNotice.recovered(record)
  defp checked(record, false), do: {:ok, _job} = RestartApplication.request(record.id)
end
