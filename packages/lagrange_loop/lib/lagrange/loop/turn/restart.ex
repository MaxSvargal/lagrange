defmodule Lagrange.Loop.Turn.Restart do
  @moduledoc """
  The restart after the repairs: a new session on the fallback entry with the
  failure summary only (`coding-loop/FR-004`).
  """
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :restart

  @impl true
  def entry(_task, _ctx), do: :fallback

  @impl true
  def prompt(_task, %{ctx: ctx, failure: failure}), do: Lagrange.Loop.Prompt.restart(ctx, failure)

  @impl true
  def next(:findings, _ctx), do: {:park, "the check failed after the repairs and the restart"}
  def next(_outcome, _ctx), do: :tick
end
