defmodule Lagrange.Engine.Roles.Model.SubAgents do
  @moduledoc """
  Forwarded sub-agent turns in, `:model_output` rows out (`agents`: *"A
  sub-agent's work is attributed to the call that spawned it"*).

  Before this, a delegating run's transcript showed the tool call and nothing
  inside it, and that emptiness was indistinguishable from a sub-agent that did
  nothing. Three things had to be true at once for a turn to arrive: the child
  had to be asked (`--forward-subagent-text`, pinned in `invocation_args/2`), it
  had to be new enough to know the flag (`child_reported_version/1`), and
  something had to read the envelope. This module is the third.

  ## ⚠️ The row is not streaming, and that is not a detail

  A forwarded turn arrives whole. It carries no `"streaming"` key, which the
  renderer reads as a finished message -- so it never concatenates onto anything
  and nothing concatenates onto it.

  ## ⚠️ Nesting costs one lookup and no new state

  `Lagrange.Engine.Roles.Model.ToolCalls` already put `tool_use_id -> name` in the
  table `Lagrange.Engine.Roles.Model.Transcript.streaming/3` owns, when the
  spawning call was announced. A turn names its parent, so correlation is that
  lookup: a parent whose name is one of
  `Lagrange.Engine.Harness.spawning_tools/0` is a
  spawn, and the turn is nested under it.

  The sub-agent's own name is **not** re-derived here. It is already in the
  spawning call's recorded `"input"` as `subagent_type`, and `agents` requires
  it not be guessed anywhere else -- a second derivation is a second answer that
  can disagree with the first.

  ⚠️ An uncorrelated turn is dropped and logged, never nested under an
  invented parent: a missing row is recoverable from the log, a fabricated
  attribution is not.

  ## ⚠️ It cannot fail the run it is describing

  `Lagrange.ModelAccess.Cli.Stream.emit/2` turns a raising callback into
  `{:error, {:on_event_raised, _}}` **and reaps the child**, so
  every path here ends in `:ok` and says so in the log.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Engine.Harness
  alias Lagrange.Engine.Roles.Model.Identity

  @doc """
  The `:model_output` payload for one forwarded turn.

  Public because it is the single definition of what a forwarded turn becomes,
  and a test proving the renderer can draw one has to build it the way
  production does or it is proving nothing.

  ⚠️ `"block"` is `"text"`: a forwarded turn is the sub-agent's prose, and the
  block names are the harness's own closed set. ⚠️ No `"streaming"` key -- see
  the moduledoc.
  """
  @spec payload(binary(), binary(), binary(), atom()) :: map()
  def payload(text, parent, role, phase)
      when is_binary(text) and text != "" and is_binary(parent) and parent != "" and
             is_binary(role) and is_atom(phase) do
    %{
      "text" => text,
      "block" => "text",
      "phase" => Atom.to_string(phase),
      "parent_tool_use_id" => parent,
      "role" => role
    }
  end

  @doc """
  Absorbs one parsed event, emitting a row for any sub-agent turn it carries.

  `names` is the correlation table `Transcript.streaming/3` owns for the length
  of one invocation, keyed by `tool_use_id` by `ToolCalls`.

  ⚠️ Returns `:ok` however it goes, and rescues rather than propagating. See
  the moduledoc.
  """
  @spec absorb(Wire.line(), Identity.t() | Context.t(), atom(), :ets.tid()) :: :ok
  def absorb(event, %Context{} = context, phase, names),
    do: absorb(event, Identity.from_context(context), phase, names)

  def absorb(event, %Identity{} = identity, phase, names) when is_atom(phase) do
    event
    |> Wire.raw()
    |> Harness.sub_agent_turns()
    |> Enum.each(fn {parent, role, text} ->
      record(parent, role, text, identity, phase, names)
    end)

    :ok
  rescue
    error ->
      Logger.warning(
        "agents: run #{identity.run_id} could not record a sub-agent turn: " <>
          Exception.message(error)
      )

      :ok
  catch
    # See `ToolCalls.absorb/3`: all three of raise, throw and exit, because the
    # driver reaps the child for any of them.
    kind, reason ->
      Logger.warning(
        "agents: run #{identity.run_id} could not record a sub-agent turn: " <>
          "#{inspect(kind)} #{inspect(reason)}"
      )

      :ok
  end

  defp record(parent, role, text, identity, phase, names) do
    spawning_tools = Harness.spawning_tools()

    case :ets.lookup(names, parent) do
      [{^parent, name}] when is_binary(name) ->
        if name in spawning_tools do
          emit(identity, payload(text, parent, role, phase))
        else
          dropped(parent, identity)
        end

      _uncorrelated ->
        dropped(parent, identity)
    end
  end

  # See the moduledoc on why this is a drop and not an adoption.
  defp dropped(parent, identity) do
    Logger.warning(
      "agents: run #{identity.run_id} saw a sub-agent turn under " <>
        "#{inspect(parent)}, which this invocation never saw spawn one; the " <>
        "turn is not in the transcript because nothing here knows which call " <>
        "it belongs to"
    )

    :ok
  end

  defp emit(%Identity{} = identity, payload) do
    Identity.emit(
      identity,
      :model_output,
      payload,
      "could not emit a sub-agent turn under #{inspect(payload["parent_tool_use_id"])}"
    )
  end
end
