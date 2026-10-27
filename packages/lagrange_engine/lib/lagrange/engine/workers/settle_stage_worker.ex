defmodule Lagrange.Engine.Workers.SettleStageWorker do
  @moduledoc """
  Settles a stage that ended after its start job had returned.

  A start job waits on its stage only while the stage is producing output,
  and at most `await_ms` of silence (`Lagrange.Engine.StageRunner.run/3`).
  Past that it returns and frees its queue slot, and the stage's waiter
  settles the stage itself when it ends: it gives the lease back and, in the
  same transaction, inserts this job with what the stage answered.

  The stage's own work (its row, its hand-off) is already done by then; what
  is left is what `StageWorker`'s `settle_ending/5` does with the answer:
  record an ending, or start the stage again. See
  `Lagrange.Engine.Workers.StageWorker.settle/2`.

  No uniqueness: one waiter inserts one of these, once, in the transaction
  that gives its lease back.
  """
  @moduledoc tier: :internal
  use Oban.Worker, queue: :stages, max_attempts: 3

  alias Lagrange.Engine.Workers.StageWorker

  @impl Oban.Worker
  def perform(%Oban.Job{args: args} = job), do: StageWorker.settle(args, job)
end
