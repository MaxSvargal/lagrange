defmodule Lagrange.Engine.Roles.Model.Harness do
  @moduledoc """
  The harness's own lifecycle in, `:harness_event` rows out (`agents`: *"The
  harness's own lifecycle is part of the transcript"*).

  A credential that can never succeed produces a long silence and then a
  terminal claiming success; the harness announces its retries, with reasons,
  the whole time, and this module reads them.

  ## ⚠️ Written while the invocation is still open

  The callback runs in the process driving the port, once per decoded event,
  so an operator watching a live run can tell "waiting" from "stuck".

  ## ⚠️ These are records. Nothing branches on one

  A retry does not extend `no_output_deadline_ms/0`, and the version floor is
  `Cli.Provenance.child_meets_version_floor?/1`'s, checked before launch.

  ## Not buffered, unlike prose

  Lifecycle announcements are few and distinct, so there is nothing to
  coalesce and no flush to owe. `thinking_tokens` is the exception: it carries
  a running total, so the first per `deliberation_interval_ms/0` is emitted
  and the rest are discarded.

  ## ⚠️ It cannot fail the run it is describing

  `Lagrange.ModelAccess.Cli.Stream.emit/2` reaps the child of a raising callback,
  so every path here ends `:ok` and logs.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Engine.Harness, as: Port
  alias Lagrange.Engine.Roles.Model.Identity

  @deliberation_interval_ms 15_000

  # ⚠️ Namespaced, because the table is shared with every other absorber
  # `Lagrange.Engine.Roles.Model.Transcript.stream/4` hands it to.
  @deliberation_key {__MODULE__, :deliberation_at}

  @doc """
  The `:harness_event` payload for one announcement.

  The harness's own fields are carried verbatim beside the subtype rather than
  nested under a key of this platform's invention: a reader comparing the
  transcript against the harness's output should not have to translate. The
  subtype is written last so a harness field named `"subtype"` cannot displace
  the one the validation requires.

  ⚠️ String keys, for `ToolCalls.payload/2`'s reason: `payload` is a `:map`
  column stored as `jsonb`, so an atom-keyed payload comes back from PostgreSQL
  with string keys and a reader comparing the live copy with the reloaded one
  would find two different maps.
  """
  @spec payload(binary(), map()) :: map()
  def payload(subtype, fields) when is_binary(subtype) and subtype != "" and is_map(fields) do
    fields
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
    |> Map.put("subtype", subtype)
  end

  @doc """
  Absorbs one parsed harness event, emitting a row for each lifecycle
  announcement it carries.

  Returns `:ok` however it goes, and rescues rather than propagating -- see the
  moduledoc.
  """
  @spec absorb(Wire.line(), Identity.t() | Context.t(), :ets.tid()) :: :ok
  def absorb(event, %Context{} = context, state),
    do: absorb(event, Identity.from_context(context), state)

  def absorb(event, %Identity{} = identity, state) do
    event
    |> Wire.raw()
    |> Port.lifecycle()
    |> Enum.filter(&due?(&1, state))
    |> Enum.each(fn {:harness_event, subtype, fields} ->
      emit(identity, payload(subtype, fields))
    end)

    :ok
  rescue
    error ->
      Logger.warning(
        "agents: run #{identity.run_id} could not record a harness lifecycle " <>
          "event: " <> Exception.message(error)
      )

      :ok
  catch
    # See `ToolCalls.absorb/3`: all three of raise, throw and exit, because the
    # driver reaps the child for any of them.
    kind, reason ->
      Logger.warning(
        "agents: run #{identity.run_id} could not record a harness lifecycle " <>
          "event: #{inspect(kind)} #{inspect(reason)}"
      )

      :ok
  end

  @doc """
  How often a deliberating child is allowed to say so, in milliseconds.

  ⚠️ **A cadence for a reader, not a bound on anything.** Nothing branches on a
  deliberation row --- the no-output deadline is unchanged by the invocation
  becoming audible, exactly as it is for a retry --- so this number decides only
  how often the transcript repeats a fact that is already true. Fifteen seconds
  is short enough that a reader watching a stall sees it move, and long enough
  that a ten-minute deliberation is forty rows rather than four thousand.
  `LagrangeWeb.Shell.Transcript` folds a contiguous run of lifecycle
  rows into one showing the latest, so what a person actually sees is a single
  row counting up.
  """
  @spec deliberation_interval_ms() :: pos_integer()
  def deliberation_interval_ms, do: @deliberation_interval_ms

  # ⚠️ Every announcement but one is due the moment it arrives, and the clause
  # order says which: a subtype that is not throttled never reaches the table
  # at all, so no future lifecycle subtype inherits a rate limit by accident.
  defp due?({:harness_event, "thinking_tokens", _fields}, state) do
    now = Lagrange.Engine.Clock.monotonic_time(:millisecond)

    case :ets.lookup(state, @deliberation_key) do
      [{@deliberation_key, last}] when now - last < @deliberation_interval_ms ->
        false

      _due_or_first ->
        :ets.insert(state, {@deliberation_key, now})
        true
    end
  end

  defp due?({:harness_event, _subtype, _fields}, _state), do: true

  @doc """
  Records one lifecycle fact this platform observed, rather than one the
  harness announced.

  The product's fan-out is the caller: an item's ending is
  known to the product's port from the verdict it already computed, and it
  is a `:harness_event` rather than a `:terminal` for a hard reason --
  `Lagrange.Engine.RunEvent` carries a unique index admitting exactly **one**
  `:terminal` row per run, and a fan-out of six endings under one run would
  refuse five of them and the run's own.

  Returns `:ok` however it goes, on the same terms as `absorb/3`.
  """
  @spec note(Identity.t(), map()) :: :ok
  def note(%Identity{} = identity, payload) when is_map(payload) do
    emit(identity, payload)
  rescue
    error ->
      Logger.warning(
        "agents: run #{identity.run_id} could not record a lifecycle note: " <>
          Exception.message(error)
      )

      :ok
  catch
    kind, reason ->
      Logger.warning(
        "agents: run #{identity.run_id} could not record a lifecycle note: " <>
          "#{inspect(kind)} #{inspect(reason)}"
      )

      :ok
  end

  defp emit(%Identity{} = identity, payload) do
    Identity.emit(
      identity,
      :harness_event,
      payload,
      "heard the harness announce #{inspect(Wire.subtype(payload))} but could not emit the row"
    )
  end
end
