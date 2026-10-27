defmodule Lagrange.Observability.QueueDepth do
  @moduledoc """
  The queue-depth measurement `telemetry_poller` runs
  (`observability/FR-001`): one grouped count of Oban jobs, emitted per
  configured queue as
  `[:lagrange, :queue, queue]` with `available`, `scheduled` and `retryable`.
  """
  @moduledoc tier: :internal

  import Ecto.Query

  @states ~w(available scheduled retryable)

  @doc "Counts each configured queue's waiting jobs and emits them; answers the counts."
  @spec measure() :: %{atom() => %{atom() => non_neg_integer()}}
  def measure do
    counts = counts()

    for queue <- queues(), into: %{} do
      figures =
        Map.new(@states, fn state ->
          {String.to_existing_atom(state), Map.get(counts, {Atom.to_string(queue), state}, 0)}
        end)

      :telemetry.execute([:lagrange, :queue, queue], figures, %{})
      {queue, figures}
    end
  end

  defp counts do
    from(job in Oban.Job,
      where: job.state in @states,
      group_by: [job.queue, job.state],
      select: {{job.queue, job.state}, count(job.id)}
    )
    |> then(&Oban.Repo.all(Oban.config(), &1))
    |> Map.new()
  end

  defp queues do
    case Lagrange.Config.get_env(Lagrange.Config.product_app(), Oban, [])[:queues] do
      queues when is_list(queues) -> Keyword.keys(queues)
      _none -> []
    end
  end
end
