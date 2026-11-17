defmodule Lagrange.Engine.Roles.Model.Transcript do
  @moduledoc """
  The one streaming callback a delegated invocation gets, and everything that
  reads it.

  `Lagrange.ModelAccess.Cli` hands the driver a single `opts[:on_event]`, and four
  readers want it: `Lagrange.Engine.Roles.Model.ToolCalls`,
  `Lagrange.Engine.Roles.Model.Prose`, `Lagrange.Engine.Roles.Model.Harness` and
  `Lagrange.Engine.Roles.Model.SubAgents`. The composition lives here so no reader
  owns the seam; it owns the correlation table and decides nothing about any
  payload.

  ## ⚠️ The table lives exactly as long as one invocation

  `streaming/3` creates it and its `after` deletes it; the callback is passed
  to `fun`, never returned, so it cannot outlive the table. `ToolCalls` keys it
  by a binary `tool_use_id` and `Prose` by a `{:prose_buffer, block}` tuple.

  ⚠️ `:public`, not `:private`: the callback runs in whichever process drives
  the port, and a `:private` table would answer `badarg` if that changed.

  ## The `after` flushes before it deletes

  `Prose.flush/3` runs before `:ets.delete/1`, on the crash-unwind path too,
  which is safe because it cannot raise.

  ## ⚠️ `phase` is threaded, not derived

  A role makes two `Lagrange.Engine.Roles.Model.complete/4` calls under one stage,
  and the renderer merges prose on `{run_id, stage_id, phase}`.

  ## ⚠️ It cannot fail the run it is describing

  `Lagrange.ModelAccess.Cli.Stream.emit/2` reaps the child of a raising callback.
  Every absorber rescues and answers `:ok`, and all are called for every event.
  Their warnings are tagged with the run here, once per event and on the
  `after` flush, since `Logger.metadata/1` is process-local.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model.Harness
  alias Lagrange.Engine.Roles.Model.Identity
  alias Lagrange.Engine.Roles.Model.Prose
  alias Lagrange.Engine.Roles.Model.ReplySummary
  alias Lagrange.Engine.Roles.Model.SubAgents
  alias Lagrange.Engine.Roles.Model.ToolCalls

  @doc """
  Runs `fun` with the streaming callback that writes this run's transcript rows.

  The callback is what `Lagrange.Engine.Roles.Model` hands to the delegated driver
  as `opts[:on_event]`. `phase` is the call's phase, which rides on every prose
  payload. `fun`'s return value is passed through untouched.

  ## Options

    * `:reply` -- the call's reply contract, `:prose` (the default) or
      `:structured`. A structured call records no `"text"` block, so the
      envelope its prompt demanded never becomes a transcript row. See
      `Lagrange.Engine.Roles.Model.Prose.carried_blocks/1`.

    * `:withhold_tools` -- tool names whose calls write no `:tool_call` row,
      announcement, completion or result. A design variant's document is the
      argument of `StructuredOutput`, and a row carrying it
      would type the whole page into the chat.

    * `:summary` -- draws the `summary` a schema reply's `StructuredOutput`
      input is writing, as it arrives (`Lagrange.Engine.Roles.Model.ReplySummary`).

  ⚠️ The contract is the caller's declaration about the call, threaded here so
  every consumer of `run_events` inherits the absence of envelope rows without
  judging what a serialization looks like.
  """
  @spec streaming(Context.t(), atom(), keyword(), ((map() -> :ok) -> result)) :: result
        when result: var
  def streaming(context, phase, opts \\ [], fun)

  def streaming(%Context{} = context, phase, opts, fun)
      when is_atom(phase) and is_list(opts) and is_function(fun, 1) do
    stream(Identity.from_context(context), phase, opts, fun)
  end

  @doc """
  The same seam for a producer that is not a role.

  A design variant is one CLI invocation with a run to attribute to and no
  `Lagrange.Engine.Stage` of its own, so it cannot build a
  `Lagrange.Engine.Roles.Context` -- whose `:stage` is an enforced key precisely
  because a role without one is a bug. `Lagrange.Engine.Roles.Model.Identity` is
  the three fields the absorbers actually read, with the stage optional, so the
  variant streams through this module rather than around it.
  """
  @spec stream(Identity.t(), atom(), keyword(), ((map() -> :ok) -> result)) :: result
        when result: var
  def stream(identity, phase, opts \\ [], fun)

  def stream(%Identity{} = identity, phase, opts, fun)
      when is_atom(phase) and is_list(opts) and is_function(fun, 1) do
    state = :ets.new(:lagrange_run_transcript, [:set, :public])
    blocks = Prose.carried_blocks(Keyword.get(opts, :reply, :prose))
    summary? = Keyword.get(opts, :summary, false)
    ToolCalls.withhold(state, Keyword.get(opts, :withhold_tools, []))

    try do
      fun.(fn event -> absorb(event, identity, phase, state, {blocks, summary?}) end)
    after
      tag_logger(identity)
      _ = Prose.flush(identity, phase, state, blocks)
      :ets.delete(state)
    end
  end

  defp absorb(event, identity, phase, state, {blocks, summary?}) do
    tag_logger(identity)

    _ = Prose.absorb(event, identity, phase, state, blocks)
    _ = ToolCalls.absorb(event, identity, state)
    _ = if summary?, do: ReplySummary.absorb(event, identity, phase, state)
    _ = Harness.absorb(event, identity, state)
    _ = SubAgents.absorb(event, identity, phase, state)

    :ok
  end

  defp tag_logger(%Identity{run_id: run_id, stage_id: stage_id}) do
    Logger.metadata(run_id: run_id, stage_id: stage_id)
  end
end
