defmodule Lagrange.Effects.Outbox do
  @moduledoc """
  `Lagrange.Outbox` under its old name for one pin (`platform/FR-021`), so a
  product's `effects_outbox: Lagrange.Effects.Outbox` still records effects.
  """
  @moduledoc deprecated: "Use Lagrange.Outbox. Removed after 2026-12-31."
  @behaviour Lagrange.Resource.Effects.Outbox

  @impl true
  @deprecated "Use Lagrange.Outbox.record/1. Removed after 2026-12-31."
  defdelegate record(entry), to: Lagrange.Outbox

  @impl true
  @deprecated "Use Lagrange.Outbox.recorded?/2. Removed after 2026-12-31."
  defdelegate recorded?(effect, key), to: Lagrange.Outbox

  @impl true
  @deprecated "Use Lagrange.Outbox.run_due/0. Removed after 2026-12-31."
  defdelegate run_due, to: Lagrange.Outbox

  @deprecated "Use Lagrange.Outbox.enqueue/2. Removed after 2026-12-31."
  defdelegate enqueue(run, retry), to: Lagrange.Outbox
end
