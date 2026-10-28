defmodule Lagrange.Effects.Workers.RunEffect do
  @moduledoc """
  Runs a job stored under this old worker name, which an older node enqueues
  during a rolling deploy, as `Lagrange.Outbox.Workers.RunEffect` does
  (`platform/FR-021`).
  """
  @moduledoc tier: :internal
  use Oban.Worker, queue: :effects

  @impl Oban.Worker
  @deprecated "Use Lagrange.Outbox.Workers.RunEffect. Removed after 2026-12-31."
  defdelegate perform(job), to: Lagrange.Outbox.Workers.RunEffect
end
