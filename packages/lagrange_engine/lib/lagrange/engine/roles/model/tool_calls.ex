defmodule Lagrange.Engine.Roles.Model.ToolCalls do
  @moduledoc """
  Harness tool events in, `:tool_call` rows out.

  `Lagrange.Engine.Harness.tool_events/1` reads the calls out of the
  stream; this module writes them as the rows
  `LagrangeWeb.Shell.Transcript` renders and
  `Lagrange.Engine.RunEvent.Validations.TranscriptPayload` validates.

  ## Two emissions per call, because a result is not a kind

  Per `Lagrange.Engine.RunEvent`, one call produces `status: "invoked"` when the
  harness issues it and a second row, `"ok"` or `"error"` with a `result`,
  under the same `tool_use_id` when it resolves.

  ## ⚠️ The correlation table

  A `tool_result` names only its `tool_use_id`, so the name is remembered from
  the opening `tool_use` in an ETS table that lives for one invocation.

  The table belongs to `Lagrange.Engine.Roles.Model.Transcript.streaming/3`,
  which creates and deletes it; `Lagrange.Engine.Roles.Model.Prose` shares it.

  ⚠️ An uncorrelated result is dropped and logged, never given an invented
  name: a missing row is recoverable, a row asserting a tool ran is not.

  Each row carries `"root"`, the working directory the harness's init line
  reports, so the studio can show paths from the workspace (`studio/FR-067`),
  and both rows of a labelled call carry its `"label"` (`agents/FR-308`): the
  invoke's own, else the one `Lagrange.Engine.Roles.Model.Prose` held back from the
  text before it.

  ## A large result is kept whole outside the row (`agents/FR-433`)

  A result that encodes to more than `offload_above/0` bytes is written to the
  object store under `Lagrange.Engine.Store.transcript_key/3`; the row keeps its
  first `kept_bytes/0` bytes, `result_bytes`, `result_ref` and
  `result_encoding`. A store that refuses leaves the result inline and logs.

  ## ⚠️ This accumulates no usage

  It reads `message.content` and never `message.usage`: usage is
  `Cli.Events.extract_usage/1`'s, read from the terminal event.

  ## ⚠️ It cannot fail the run it is describing

  `Lagrange.ModelAccess.Cli.Stream.emit/2` reaps the child of a raising callback,
  so every path here ends `:ok` and logs. The bytes are acknowledged before
  the callback runs, so a slow write delays the next decode, not flow control.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model.Identity
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Engine.Harness
  alias Lagrange.Engine.Store

  @offload_above 8_192
  @kept_bytes 4_096
  @offload_timeout_ms 5_000

  @doc "Encoded result bytes above which a result leaves the row."
  @spec offload_above() :: pos_integer()
  def offload_above, do: @offload_above

  @doc "Bytes of an offloaded result the row keeps."
  @spec kept_bytes() :: pos_integer()
  def kept_bytes, do: @kept_bytes

  @doc """
  The `:tool_call` payload for one parsed tool event, under `name`.

  `name` is an argument rather than a field read off `event` because a
  **resolved** event does not carry one -- see the moduledoc. Public because
  it is the single definition of what a parsed harness event becomes, and a
  test proving the renderer can draw what the parser produces has to build it
  the same way production does or it is proving nothing.

  ⚠️ String keys, matching every role's `:model_output`.
  `payload` is a `:map` column stored as `jsonb`, so an atom-keyed payload
  comes back from PostgreSQL as string keys and a reader comparing the live
  copy with the reloaded one would find two different maps.
  """
  @spec payload(map(), String.t()) :: map()
  # ⚠️ The announcement carries no `input` key, and neither does its row: the
  # renderer merges by overwrite, so `"input" => nil` would blank the
  # arguments the completing emission carries.
  def payload(%{status: "invoked", tool_use_id: id} = event, name)
      when not is_map_key(event, :input) and is_binary(id) and id != "" and is_binary(name) and
             name != "" do
    %{"tool_use_id" => id, "name" => name, "status" => "invoked"}
  end

  def payload(%{status: "invoked", tool_use_id: id, input: input}, name)
      when is_binary(id) and id != "" and is_binary(name) and name != "" do
    %{"tool_use_id" => id, "name" => name, "status" => "invoked", "input" => input}
  end

  def payload(%{status: status, tool_use_id: id, result: result} = event, name)
      when status in ["ok", "error"] and is_binary(id) and id != "" and is_binary(name) and
             name != "" do
    # ⚠️ `"result"` is written even when `nil`: `TranscriptPayload` requires the
    # key, so success-with-nothing and failure stay different rows.
    %{"tool_use_id" => id, "name" => name, "status" => status, "result" => result}
    |> denial(event)
  end

  # A call the confinement refused carries the name of
  # the boundary that refused it, beside the tool's own words rather than
  # instead of them. Absent on every other call, so nothing older changes and a
  # reader can tell "denied" from "no denial recorded" -- not from an empty one.
  #
  # ⚠️ String keys throughout, for the reason the moduledoc gives: the payload
  # is `jsonb` and comes back string-keyed, so an atom-keyed sub-map would make
  # the live copy and the reloaded copy two different maps.
  defp denial(payload, %{denial: detail}) when is_map(detail) do
    Map.put(
      payload,
      "denial",
      Map.new(detail, fn {key, value} -> {to_string(key), value} end)
    )
  end

  defp denial(payload, _event), do: payload

  # --- the callback ----------------------------------------------------------

  @doc """
  Marks `tools` as withheld in `names`: their calls, announced, completed or
  resolved, emit no row. See `Lagrange.Engine.Roles.Model.Transcript.stream/4`.
  """
  @spec withhold(:ets.tid(), [String.t()]) :: :ok
  def withhold(names, tools) when is_list(tools) do
    :ets.insert(names, {:withheld_tools, tools})
    :ok
  end

  @doc """
  Absorbs one parsed harness event into `names`, emitting any `:tool_call` rows
  it describes.

  `names` is the correlation table
  `Lagrange.Engine.Roles.Model.Transcript.streaming/2` owns for the length of one
  invocation.

  ⚠️ Returns `:ok` however it goes, and rescues rather than propagating. See
  the moduledoc: a raise here is `{:error, {:on_event_raised, _}}` from the
  driver and a reaped child, which is the run broken by its own transcript.
  """
  @spec absorb(Wire.line(), Identity.t() | Context.t(), :ets.tid()) :: :ok
  def absorb(event, %Context{} = context, names),
    do: absorb(event, Identity.from_context(context), names)

  def absorb(event, %Identity{} = identity, names) do
    remember_root(event, names)

    event
    |> Wire.raw()
    |> Harness.tool_events()
    |> Enum.each(&record(&1, identity, names))

    :ets.delete(names, :pending_label)
    :ok
  rescue
    error ->
      Logger.warning(
        "agents: run #{identity.run_id} could not record a tool call from a " <>
          "harness event: " <> Exception.message(error)
      )

      :ok
  catch
    # ⚠️ Throws and exits too, not only raises: `Lagrange.ModelAccess.Cli.Stream.emit/2`
    # reaps the child for any of the three.
    kind, reason ->
      Logger.warning(
        "agents: run #{identity.run_id} could not record a tool call from a " <>
          "harness event: #{inspect(kind)} #{inspect(reason)}"
      )

      :ok
  end

  defp record(%{status: "invoked", name: name, tool_use_id: id} = event, identity, names) do
    if withheld?(names, name) do
      :ets.insert(names, {id, :withheld})
      :ok
    else
      :ets.insert(names, {id, name})
      emit(identity, event |> payload(name) |> labelled(label(event, id, names)), names)
    end
  end

  defp record(%{tool_use_id: id} = event, identity, names) do
    case :ets.lookup(names, id) do
      [{^id, :withheld}] ->
        :ok

      [{^id, name}] ->
        emit(identity, event |> payload(name) |> labelled(stored_label(names, id)), names)

      [] ->
        # See the moduledoc on why this is a drop and not a placeholder name.
        Logger.warning(
          "agents: run #{identity.run_id} saw a tool result for #{inspect(id)}, " <>
            "which this invocation never saw invoked; the outcome is not in the " <>
            "transcript because nothing here knows which tool it belongs to"
        )

        :ok
    end
  end

  defp withheld?(names, name) do
    case :ets.lookup(names, :withheld_tools) do
      [{:withheld_tools, tools}] -> name in tools
      [] -> false
    end
  end

  defp label(event, id, names) do
    label = Map.get(event, :label) || stored_label(names, id) || pending_label(names)
    if label, do: :ets.insert(names, {{:tool_label, id}, label})
    label
  end

  defp stored_label(names, id) do
    case :ets.lookup(names, {:tool_label, id}) do
      [{_key, label}] -> label
      [] -> nil
    end
  end

  defp pending_label(names) do
    case :ets.take(names, :pending_label) do
      [{:pending_label, label}] -> label
      [] -> nil
    end
  end

  defp labelled(payload, nil), do: payload
  defp labelled(payload, label), do: Map.put(payload, "label", label)

  defp remember_root(event, names) do
    with true <- Wire.init?(event),
         cwd when is_binary(cwd) and cwd != "" <- Map.get(Wire.raw(event), "cwd") do
      :ets.insert(names, {:workspace_root, cwd})
    end
  end

  defp rooted(payload, names) do
    case :ets.lookup(names, :workspace_root) do
      [{:workspace_root, root}] -> Map.put(payload, "root", root)
      [] -> payload
    end
  end

  defp emit(%Identity{} = identity, payload, names) do
    payload = payload |> rooted(names) |> offloaded(identity)

    Identity.emit(
      identity,
      :tool_call,
      payload,
      "invoked #{inspect(payload["name"])} but could not emit the row"
    )
  end

  defp offloaded(%{"status" => status, "result" => result} = payload, identity)
       when status in ["ok", "error"] and not is_nil(result) do
    {bytes, encoding, content_type} = encoded(result)

    if byte_size(bytes) > @offload_above do
      offload(payload, bytes, encoding, content_type, identity)
    else
      payload
    end
  end

  defp offloaded(payload, _identity), do: payload

  defp offload(payload, bytes, encoding, content_type, identity) do
    with {:ok, key} <-
           Store.transcript_key(
             identity.scope.tenant.id,
             identity.run_id,
             payload["tool_use_id"]
           ),
         :ok <- Store.put(key, bytes, content_type, receive_timeout: @offload_timeout_ms) do
      Map.merge(payload, %{
        "result" => prefix(bytes),
        "result_bytes" => byte_size(bytes),
        "result_ref" => key,
        "result_encoding" => encoding
      })
    else
      refusal -> kept_inline(payload, identity, inspect(refusal))
    end
  rescue
    error -> kept_inline(payload, identity, Exception.message(error))
  end

  defp kept_inline(payload, identity, reason) do
    Logger.warning(
      "agents: run #{identity.run_id} kept tool call #{inspect(payload["tool_use_id"])}'s " <>
        "result inline; the object store refused it: #{reason}"
    )

    payload
  end

  defp encoded(result) when is_binary(result), do: {result, "text", "text/plain; charset=utf-8"}
  defp encoded(result), do: {Jason.encode!(result), "json", "application/json"}

  defp prefix(bytes), do: bytes |> binary_part(0, @kept_bytes) |> whole_characters()

  defp whole_characters(bytes) do
    if String.valid?(bytes) or byte_size(bytes) <= @kept_bytes - 3,
      do: bytes,
      else: whole_characters(binary_part(bytes, 0, byte_size(bytes) - 1))
  end
end
