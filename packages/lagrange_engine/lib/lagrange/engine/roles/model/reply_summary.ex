defmodule Lagrange.Engine.Roles.Model.ReplySummary do
  @moduledoc """
  A schema reply's `summary`, drawn while the model writes it
  (`agents/FR-281`, `studio/FR-016/S4`).

  A schema role answers through the `StructuredOutput` tool, whose input
  arrives as `input_json_delta` fragments of one JSON object. `feed/2` follows
  that object's top level fragment by fragment and answers the decoded bytes
  its `summary` string gained, which `absorb/4` writes through
  `Lagrange.Engine.Roles.Model.Prose`'s buffer (`agents/FR-432`). The notation itself is never a transcript row
  (`studio/FR-016/S6`): only the decoded sentence is.

  A second `StructuredOutput` call in one invocation, after the harness
  refused the first input, contributes only what extends the sentence
  already drawn.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Roles.Model.Identity
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Engine.Roles.Model.Prose

  @tool "StructuredOutput"
  @key "summary"
  @state_key {__MODULE__, :scan}

  @opaque t :: %__MODULE__{
            index: non_neg_integer() | nil,
            depth: non_neg_integer(),
            expect: :key | :colon | :value | :comma,
            string: :key | :summary | :skip | nil,
            escape?: boolean(),
            key: binary(),
            summary: binary() | nil,
            said: binary()
          }

  defstruct index: nil,
            depth: 0,
            expect: :value,
            string: nil,
            escape?: false,
            key: "",
            summary: nil,
            said: ""

  @doc "The state before any event."
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc "Feeds one parsed harness event; answers the state and the summary bytes it added."
  @spec feed(t(), Wire.line()) :: {t(), binary()}
  def feed(state, event) do
    case Wire.raw(event) do
      %{"type" => "stream_event", "event" => event} when is_map(event) ->
        stream_event(state, event)

      _other ->
        {state, ""}
    end
  end

  @doc """
  Absorbs one harness event into `table`, buffering the summary bytes it added
  as streaming `:model_output` text of `phase`. Answers `:ok` however it
  goes, as every transcript absorber does.
  """
  @spec absorb(map(), Identity.t(), atom(), :ets.tid()) :: :ok
  def absorb(event, %Identity{} = identity, phase, table) do
    state =
      case :ets.lookup(table, @state_key) do
        [{@state_key, state}] -> state
        [] -> new()
      end

    if block_start?(event), do: Prose.flush_text(:summary, identity, phase, table)

    {state, said} = feed(state, event)
    :ets.insert(table, {@state_key, state})
    Prose.buffer_text(said, :summary, identity, phase, table)
  rescue
    error ->
      Logger.warning(
        "agents: run #{identity.run_id} could not draw a schema reply's summary: " <>
          Exception.message(error)
      )

      :ok
  catch
    kind, reason ->
      Logger.warning(
        "agents: run #{identity.run_id} could not draw a schema reply's summary: " <>
          "#{inspect(kind)} #{inspect(reason)}"
      )

      :ok
  end

  defp block_start?(event),
    do:
      match?(
        %{"type" => "stream_event", "event" => %{"type" => "content_block_start"}},
        Wire.raw(event)
      )

  defp stream_event(state, %{
         "type" => "content_block_start",
         "index" => index,
         "content_block" => %{"type" => "tool_use", "name" => @tool}
       }),
       do: {%__MODULE__{said: state.said, index: index}, ""}

  defp stream_event(%{index: index} = state, %{
         "type" => "content_block_delta",
         "index" => index,
         "delta" => %{"type" => "input_json_delta", "partial_json" => json}
       })
       when is_binary(json) and not is_nil(index) do
    state |> scan(json) |> said()
  end

  defp stream_event(%{index: index} = state, %{"type" => "content_block_stop", "index" => index})
       when not is_nil(index),
       do: {%{state | index: nil}, ""}

  defp stream_event(state, _event), do: {state, ""}

  defp said(%{summary: nil} = state), do: {state, ""}

  defp said(%{summary: raw, said: said} = state) do
    decoded = decoded(raw)

    if byte_size(decoded) > byte_size(said) and String.starts_with?(decoded, said) do
      {%{state | said: decoded},
       binary_part(decoded, byte_size(said), byte_size(decoded) - byte_size(said))}
    else
      {state, ""}
    end
  end

  defp decoded(raw) do
    case Jason.decode(~s(") <> raw <> ~s(")) do
      {:ok, text} when is_binary(text) -> text
      _cut_inside_an_escape -> raw |> before_last_escape() |> decoded()
    end
  end

  defp before_last_escape(raw) do
    case :binary.matches(raw, "\\") do
      [] -> ""
      matches -> binary_part(raw, 0, matches |> List.last() |> elem(0))
    end
  end

  defp scan(state, ""), do: state

  defp scan(%{string: nil} = state, <<char, rest::binary>>),
    do: state |> token(char) |> scan(rest)

  defp scan(%{escape?: true} = state, <<char, rest::binary>>),
    do: %{state | escape?: false} |> keep(<<char>>) |> scan(rest)

  defp scan(state, json) do
    case :binary.match(json, ["\"", "\\"]) do
      :nomatch ->
        keep(state, json)

      {at, 1} ->
        state = keep(state, binary_part(json, 0, at))
        rest = binary_part(json, at + 1, byte_size(json) - at - 1)

        case binary_part(json, at, 1) do
          "\\" -> %{state | escape?: true} |> keep("\\") |> scan(rest)
          "\"" -> state |> close() |> scan(rest)
        end
    end
  end

  defp token(%{depth: 1, expect: :key} = state, ?"), do: %{state | string: :key, key: ""}

  defp token(%{depth: 1, expect: :value, key: @key} = state, ?"),
    do: %{state | string: :summary, summary: "", expect: :comma}

  defp token(%{depth: 1, expect: :value} = state, ?"),
    do: %{state | string: :skip, expect: :comma}

  defp token(state, ?"), do: %{state | string: :skip}

  defp token(%{depth: 0} = state, ?{), do: %{state | depth: 1, expect: :key}

  defp token(%{depth: 1, expect: :value} = state, char) when char in [?{, ?[],
    do: %{state | depth: 2, expect: :comma}

  defp token(%{depth: depth} = state, char) when char in [?{, ?[], do: %{state | depth: depth + 1}

  defp token(%{depth: depth} = state, char) when char in [?}, ?]] and depth > 0,
    do: %{state | depth: depth - 1}

  defp token(%{depth: 1, expect: :colon} = state, ?:), do: %{state | expect: :value}
  defp token(%{depth: 1} = state, ?,), do: %{state | expect: :key}

  defp token(%{depth: 1, expect: :value} = state, char) when char not in ~c" \t\r\n",
    do: %{state | expect: :comma}

  defp token(state, _char), do: state

  defp keep(%{string: :key, key: key} = state, bytes), do: %{state | key: key <> bytes}

  defp keep(%{string: :summary, summary: raw} = state, bytes),
    do: %{state | summary: raw <> bytes}

  defp keep(state, _bytes), do: state

  defp close(%{string: :key} = state), do: %{state | string: nil, expect: :colon}
  defp close(state), do: %{state | string: nil}
end
