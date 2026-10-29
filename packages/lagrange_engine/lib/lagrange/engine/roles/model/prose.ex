defmodule Lagrange.Engine.Roles.Model.Prose do
  @moduledoc """
  The chat's half of the delta source: `stream_event` text deltas in,
  `:model_output` rows out.

  `Lagrange.Engine.Harness.block_deltas/1` also feeds
  a product's fan-out port. The transcript is built from the deltas, never from
  a whole-message reply.

  ## Buffered, because a row per delta is a row per token

  Deltas accumulate in the port-driving process and flush on whichever comes
  first: `flush_bytes/0` bytes buffered, or `flush_after_ms/0` milliseconds
  since the last flush. The clock is `Lagrange.Engine.Clock.monotonic_time/1` compared
  inline, so there is no timer to leak.

  ## Every streaming producer writes through this buffer (`agents/FR-432`)

  `buffer_text/5` holds another producer's text under its own key, on the same
  flush rule, and `flush/4` writes its tail with the rest.

  ## The tail is flushed when the invocation ends

  ⚠️ `flush/3` runs from `Lagrange.Engine.Roles.Model.Transcript.streaming/3`'s
  `after`, and nothing else completes a row, so it runs on the crash-unwind
  path too and must not raise.

  ## ⚠️ An empty buffer emits nothing, and whitespace is not empty

  `Lagrange.Engine.RunEvent.Validations.TranscriptPayload` refuses an empty
  `text`, so the producer emits nothing for an empty buffer.
  The test is `buffer != ""`, never a trim: a newline is content.

  ## A label line is held until the next block says what it is

  A `"text"` block's unfinished last line, when it starts `"» "`, is held back. If the next
  block is a `tool_use`, the line is that call's label (`agents/FR-308`): it is
  dropped from the prose and left as `:pending_label` for
  `Lagrange.Engine.Roles.Model.ToolCalls`. Any other next block, or the end of the
  invocation, releases it as prose. Text is followed even when the call carries
  no `"text"` block, so a structured call's labels are read too. Every block
  start, and every whole `assistant` message, flushes every block's buffer
  before the rows that event writes: a backend that streams no block starts
  still ends its prose before its tool calls. For such a backend a delta whose
  `index` differs from the last one's starts a block, as a block start would.

  ## ⚠️ This accumulates no usage, and reads nothing but the deltas

  `message_delta` usage is a running total, so a callback summing it
  double-counts; usage stays `Lagrange.ModelAccess.Cli`'s to read.

  ## ⚠️ It cannot fail the run it is describing

  `Lagrange.ModelAccess.Cli.Stream.emit/2` reaps the child of a raising callback,
  so every path here ends `:ok` and logs, as
  `Lagrange.Engine.Roles.Model.ToolCalls.absorb/3` does.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model.Identity
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Engine.Harness

  # ⚠️ One buffer per block, in the table `Lagrange.Engine.Roles.Model.Transcript`
  # creates per invocation: prose and reasoning stream interleaved. Tool calls
  # key the same table by a binary `tool_use_id`, so the shapes cannot collide.
  @state_key :prose_buffer

  defp state_key(block), do: {@state_key, block}

  @text_keys [:summary]

  @line_start_key :prose_line_start
  @opens_key :prose_opens
  @index_key :prose_index
  @held_line_bytes 1024

  @flush_bytes 512
  @flush_after_ms 200

  @doc "Bytes buffered before a flush is due."
  @spec flush_bytes() :: pos_integer()
  def flush_bytes, do: @flush_bytes

  @doc "Milliseconds since the last flush before another is due."
  @spec flush_after_ms() :: pos_integer()
  def flush_after_ms, do: @flush_after_ms

  @doc """
  The content blocks a call replying under `contract` puts in the transcript.

  A call whose reply is a structured document carries no `"text"` block into
  the transcript at all: its raw text is notation, not speech, and the absence
  is recorded rather than filtered at the surface.

  ⚠️ **`"thinking"` and `"redacted_thinking"` are carried either way**: only the
  text of a notation reply is withheld, and reasoning is `:model_output` too.

  An unrecognised contract reads as `:prose`, the safe direction.
  """
  @spec carried_blocks(atom()) :: [binary()]
  def carried_blocks(:structured), do: Harness.blocks() -- ["text"]
  def carried_blocks(_prose), do: Harness.blocks()

  @doc """
  The `:model_output` payload for one flushed buffer of `phase`'s prose.

  ⚠️ `"streaming" => true` is what tells the renderer this text is a
  **fragment** to concatenate rather than a whole message to show. The settling
  event carries no such key, which is how "final wins" is decided without either
  producer knowing the other ran.

  ⚠️ `"phase"` separates a stage's `:plan` and `:execute` calls, which would
  otherwise concatenate into one row under `{run_id, stage_id}`. A payload with
  no `"phase"` reads as `"execute"`.

  String keys, matching `Lagrange.Engine.Roles.Base.emit_statement/2`'s: `payload`
  is `jsonb`, so atom keys would come back as strings.
  """
  @spec payload(binary(), atom(), binary()) :: map()
  def payload(text, phase, block \\ "text")
      when is_binary(text) and text != "" and is_atom(phase) and is_binary(block) do
    %{
      "text" => text,
      "streaming" => true,
      "phase" => Atom.to_string(phase),
      "block" => block
    }
  end

  @doc """
  `payload/3` for the first flush of a content block the harness announced.

  ⚠️ `"opens" => true` is what lets the renderer keep two blocks of one turn
  apart: deltas of one block concatenate byte for byte, and a block that opens
  after another is a new paragraph, never a continuation of the last sentence.
  """
  @spec opening_payload(binary(), atom(), binary()) :: map()
  def opening_payload(text, phase, block), do: Map.put(payload(text, phase, block), "opens", true)

  @doc """
  Absorbs one parsed harness event into `state`, flushing when a flush is due.

  Returns `:ok` however it goes -- see the moduledoc. `state` is the table
  `Lagrange.Engine.Roles.Model.Transcript.streaming/3` creates and deletes, so
  there is no buffer between two model calls and none to leak if a run dies
  mid-stream.
  """
  @spec absorb(map(), Identity.t() | Context.t(), atom(), :ets.tid(), [binary()]) :: :ok
  def absorb(event, identity_or_context, phase, state, blocks \\ Harness.blocks())

  def absorb(event, %Context{} = context, phase, state, blocks),
    do: absorb(event, Identity.from_context(context), phase, state, blocks)

  def absorb(event, %Identity{} = identity, phase, state, blocks) do
    raw = Wire.raw(event)
    boundary(raw, identity, phase, state, blocks)

    raw
    |> Harness.block_deltas()
    |> by_block(Enum.uniq(["text" | blocks]))
    |> Enum.each(fn {block, deltas} -> buffer(deltas, block, identity, phase, state, blocks) end)

    :ok
  rescue
    error ->
      Logger.warning(
        "agents: run #{identity.run_id} could not record model prose from a " <>
          "harness event: " <> Exception.message(error)
      )

      :ok
  catch
    # ⚠️ Throws and exits too, for `flush/3`'s reason one step earlier: the
    # driver reaps the child for any of the three, so containing two of them
    # contains none of them on the day the third arrives.
    kind, reason ->
      Logger.warning(
        "agents: run #{identity.run_id} could not record model prose from a " <>
          "harness event: #{inspect(kind)} #{inspect(reason)}"
      )

      :ok
  end

  @doc """
  Emits whatever is still buffered, so an invocation's last words are not lost.

  Called from `Lagrange.Engine.Roles.Model.Transcript.streaming/3`'s `after`, so it
  also runs while an exception is unwinding, and catches throws and exits too:
  a raising flush would replace the real error with its own. The buffer is
  cleared **before** the emission, so no failure can flush the same bytes twice.
  """
  @spec flush(Identity.t() | Context.t(), atom(), :ets.tid(), [binary()]) :: :ok
  def flush(identity_or_context, phase, state, blocks \\ Harness.blocks())

  def flush(%Context{} = context, phase, state, blocks),
    do: flush(Identity.from_context(context), phase, state, blocks)

  def flush(%Identity{} = identity, phase, state, blocks) do
    Enum.each(blocks, &flush_block(&1, identity, phase, state))
    Enum.each(@text_keys, &flush_text(&1, identity, phase, state))
  rescue
    error ->
      Logger.warning(
        "agents: run #{identity.run_id} could not flush the last of its model " <>
          "prose: " <> Exception.message(error)
      )

      :ok
  catch
    kind, reason ->
      Logger.warning(
        "agents: run #{identity.run_id} could not flush the last of its model " <>
          "prose: #{inspect(kind)} #{inspect(reason)}"
      )

      :ok
  end

  @doc """
  Buffers `text` another producer drew under `key`, writing it as streaming
  `"text"` rows of `phase` on the rule prose follows.
  """
  @spec buffer_text(binary(), atom(), Identity.t(), atom(), :ets.tid()) :: :ok
  def buffer_text(text, key, %Identity{} = identity, phase, state)
      when key in @text_keys and is_binary(text) do
    now = Lagrange.Engine.Clock.monotonic_time(:millisecond)
    {buffered, last_flush} = read(state, state_key(key), now)
    pending = buffered <> text

    if pending != "" and due?(pending, now, last_flush) do
      :ets.insert(state, {state_key(key), "", now})
      emit_text(identity, pending, phase)
    else
      :ets.insert(state, {state_key(key), pending, last_flush})
    end

    :ok
  end

  @doc "Writes what `buffer_text/5` holds under `key`."
  @spec flush_text(atom(), Identity.t(), atom(), :ets.tid()) :: :ok
  def flush_text(key, %Identity{} = identity, phase, state) when key in @text_keys do
    case :ets.lookup(state, state_key(key)) do
      [{_key, pending, _last_flush}] when is_binary(pending) and pending != "" ->
        :ets.insert(
          state,
          {state_key(key), "", Lagrange.Engine.Clock.monotonic_time(:millisecond)}
        )

        emit_text(identity, pending, phase)

      _empty_or_absent ->
        :ok
    end

    :ok
  end

  # ⚠️ `IO.iodata_to_binary/1` and `<>`, never a separator or a trim: the deltas
  # must concatenate to the message byte for byte.
  defp by_block(deltas, blocks) do
    deltas
    |> Enum.filter(fn {block, _text} -> block in blocks end)
    |> Enum.group_by(fn {block, _text} -> block end, fn {_block, text} -> text end)
    |> Enum.reject(fn {_block, texts} -> texts == [] end)
  end

  # Every block gets its own key, so a flush that finds nothing for one block
  # says nothing about the others.
  defp flush_block(block, identity, phase, state) do
    key = state_key(block)

    case :ets.lookup(state, key) do
      [{^key, pending, _last_flush}] when is_binary(pending) and pending != "" ->
        :ets.insert(state, {key, "", Lagrange.Engine.Clock.monotonic_time(:millisecond)})
        emit(identity, pending, phase, block, state)

      _empty_or_absent ->
        :ok
    end
  end

  defp boundary(
         %{"type" => "stream_event", "event" => %{"type" => "content_block_start"} = start},
         identity,
         phase,
         state,
         blocks
       ) do
    tool? = match?(%{"content_block" => %{"type" => "tool_use"}}, start)
    close(identity, phase, state, blocks, tool?, true)
    :ets.insert(state, {@index_key, start["index"]})
    mark_opened(start, state)
  end

  defp boundary(
         %{"type" => "stream_event", "event" => %{"type" => "content_block_delta"} = delta},
         identity,
         phase,
         state,
         blocks
       ) do
    index = delta["index"]

    case {:ets.lookup(state, @index_key), delta_block(delta)} do
      {_seen, nil} ->
        :ok

      {[{_key, ^index}], _block} ->
        :ok

      {[], _block} ->
        :ets.insert(state, {@index_key, index})

      {[_other], block} ->
        close(identity, phase, state, blocks, false, true)
        :ets.insert(state, {@index_key, index})
        mark_opened(%{"content_block" => %{"type" => block}}, state)
    end
  end

  defp boundary(
         %{"type" => "assistant", "message" => %{"content" => content}},
         identity,
         phase,
         state,
         blocks
       )
       when is_list(content) do
    tool? = Enum.any?(content, &match?(%{"type" => "tool_use"}, &1))
    close(identity, phase, state, blocks, tool?, tool?)
    :ets.delete(state, @index_key)
  end

  defp boundary(_event, _identity, _phase, _state, _blocks), do: :ok

  defp close(identity, phase, state, blocks, tool?, release_held?) do
    now = Lagrange.Engine.Clock.monotonic_time(:millisecond)
    key = state_key("text")
    {pending, _last_flush} = read(state, key, now)
    {kept, held} = split_held(pending, line_start?(state))
    label = (held != "" and tool?) && Harness.tool_label(held)

    Enum.each(blocks -- ["text"], &flush_block(&1, identity, phase, state))

    cond do
      label ->
        :ets.insert(state, {key, "", now})
        :ets.insert(state, {@line_start_key, true})
        :ets.insert(state, {:pending_label, label})
        emit(identity, kept, phase, "text", blocks, state)

      release_held? ->
        :ets.insert(state, {key, "", now})
        :ets.insert(state, {@line_start_key, true})
        emit(identity, pending, phase, "text", blocks, state)

      true ->
        :ets.insert(state, {key, held, now})
        if kept != "", do: :ets.insert(state, {@line_start_key, String.ends_with?(kept, "\n")})
        emit(identity, kept, phase, "text", blocks, state)
    end
  end

  defp buffer(deltas, block, identity, phase, state, blocks) do
    now = Lagrange.Engine.Clock.monotonic_time(:millisecond)
    key = state_key(block)
    {buffered, last_flush} = read(state, key, now)
    pending = buffered <> IO.iodata_to_binary(deltas)

    cond do
      pending == "" ->
        :ets.insert(state, {key, pending, last_flush})

      due?(pending, now, last_flush) ->
        {text, held} = release(block, pending, state)
        :ets.insert(state, {key, held, now})
        _ = emit(identity, text, phase, block, blocks, state)
        true

      true ->
        :ets.insert(state, {key, pending, last_flush})
    end

    :ok
  end

  defp release("text", pending, state) do
    {kept, held} = split_held(pending, line_start?(state))
    if kept != "", do: :ets.insert(state, {@line_start_key, String.ends_with?(kept, "\n")})
    {kept, held}
  end

  defp release(_block, pending, _state), do: {pending, ""}

  defp line_start?(state) do
    case :ets.lookup(state, @line_start_key) do
      [{_key, line_start?}] -> line_start?
      [] -> true
    end
  end

  defp split_held(pending, line_start?) do
    prefix = if line_start?, do: "\n", else: ""

    case Regex.run(~r/\n(»[^\n]*)\z/u, prefix <> pending, return: :index, capture: :all_but_first) do
      [{at, length}] when length <= @held_line_bytes ->
        at = at - byte_size(prefix)
        {binary_part(pending, 0, at), binary_part(pending, at, byte_size(pending) - at)}

      _none ->
        {pending, ""}
    end
  end

  # ⚠️ The first delta seeds `last_flush` with its own arrival: seeded at zero,
  # every widely spaced delta would flush alone.
  defp read(state, key, now) do
    case :ets.lookup(state, key) do
      [{^key, buffered, last_flush}] -> {buffered, last_flush}
      [] -> {"", now}
    end
  end

  defp due?(pending, now, last_flush) do
    byte_size(pending) >= @flush_bytes or now - last_flush >= @flush_after_ms
  end

  defp emit(identity, text, phase, block, blocks, state) do
    if text != "" and block in blocks, do: emit(identity, text, phase, block, state), else: :ok
  end

  defp emit(%Identity{} = identity, text, phase, block, state) do
    payload =
      case :ets.take(state, {@opens_key, block}) do
        [_opened] -> opening_payload(text, phase, block)
        [] -> payload(text, phase, block)
      end

    Identity.emit(
      identity,
      :model_output,
      payload,
      "produced #{byte_size(text)} bytes of model prose but could not emit the row"
    )
  end

  defp emit_text(identity, text, phase) do
    Identity.emit(
      identity,
      :model_output,
      payload(text, phase),
      "drew #{byte_size(text)} bytes of streaming text but could not emit the row"
    )
  end

  defp delta_block(%{"delta" => %{"type" => "text_delta"}}), do: "text"
  defp delta_block(%{"delta" => %{"type" => "thinking_delta"}}), do: "thinking"
  defp delta_block(_delta), do: nil

  defp mark_opened(%{"content_block" => %{"type" => type}}, state) when is_binary(type),
    do: :ets.insert(state, {{@opens_key, type}, true})

  defp mark_opened(_start, _state), do: :ok
end
