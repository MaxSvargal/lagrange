defmodule Lagrange.Engine.RunEvent.Validations.TranscriptPayload do
  @moduledoc """
  What the transcript kinds must carry. The reasoning is in
  `Lagrange.Engine.RunEvent`'s moduledoc; this module refuses:

  1. **A `:tool_call` with no `status`.** A failed call must stay
     distinguishable from a successful empty one.
  2. **A `:model_output` whose `block` is not one the harness has**
     (`Lagrange.Engine.Harness.blocks/0`), so the transcript compares to the
     raw stream without translating. An absent key reads as text.
  3. **A `:harness_event` with no `subtype`.** The subtype is the whole content
     of the row.
  4. **A `:model_output` with empty text.** An event carrying `""` would count as
     model prose while carrying nothing.

  Keys are accepted in either form: `payload` is `jsonb`, so stored rows come back
  with string keys while emitters write atoms.

  ⚠️ This validates shape, not truthfulness. Nothing here can know whether a
  tool actually failed; what it can do is refuse a row that does not say.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Engine.Harness

  @statuses ~w(invoked ok error)

  @doc "The closed set of `:tool_call` outcome states."
  @spec statuses() :: [String.t()]
  def statuses, do: @statuses

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def validate(changeset, _opts, _context) do
    payload = Ash.Changeset.get_attribute(changeset, :payload) || %{}

    case Ash.Changeset.get_attribute(changeset, :kind) do
      :model_output -> model_output(payload)
      :tool_call -> tool_call(payload)
      :harness_event -> harness_event(payload)
      _other_kind -> :ok
    end
  end

  defp model_output(payload) do
    with :ok <- model_output_text(payload) do
      model_output_block(payload)
    end
  end

  defp model_output_text(payload) do
    case fetch(payload, "text") do
      {:ok, text} when is_binary(text) and text != "" ->
        :ok

      _absent_or_empty ->
        error(
          "a :model_output event must carry a non-empty `text` (028 FR-025): " <>
            "an empty one satisfies SC-002 while carrying no model output at all"
        )
    end
  end

  # ⚠️ An ABSENT key is accepted and reads as text: older rows carry none, and
  # stored data is never rewritten.
  defp model_output_block(payload) do
    case fetch(payload, "block") do
      :error ->
        :ok

      {:ok, block} when is_binary(block) ->
        if block in Harness.blocks() do
          :ok
        else
          error(
            "a :model_output event's `block` was #{inspect(block)}; the block " <>
              "names are the harness's own and the set is closed: " <>
              "#{inspect(Harness.blocks())}. A name outside it is a decoder " <>
              "inventing vocabulary a reader cannot compare against the stream."
          )
        end

      {:ok, other} ->
        error(
          "a :model_output event's `block` was #{inspect(other)}, which is not a " <>
            "block name. It must be one of #{inspect(Harness.blocks())}."
        )
    end
  end

  defp harness_event(payload) do
    case fetch(payload, "subtype") do
      {:ok, subtype} when is_binary(subtype) and subtype != "" ->
        :ok

      _absent_or_empty ->
        error(
          "a :harness_event must carry a non-empty `subtype`: the subtype is " <>
            "what the row says -- a session opened, a retry waited out, a " <>
            "context compacted -- and without it the event records only that " <>
            "something happened"
        )
    end
  end

  defp tool_call(payload) do
    with :ok <- named(payload, "tool_use_id"),
         :ok <- named(payload, "name") do
      status(payload)
    end
  end

  defp named(payload, key) do
    case fetch(payload, key) do
      {:ok, value} when is_binary(value) and value != "" ->
        :ok

      _absent_or_empty ->
        error(
          "a :tool_call event must carry a non-empty `#{key}` (028 FR-026): " <>
            "a result cannot be correlated to the call that produced it without one"
        )
    end
  end

  defp status(payload) do
    case fetch(payload, "status") do
      {:ok, "invoked"} ->
        :ok

      {:ok, status} when status in @statuses ->
        resolved(payload, status)

      {:ok, other} ->
        error(
          "a :tool_call event's `status` was #{inspect(other)}; " <>
            "it must be one of #{inspect(@statuses)} (028 FR-026)"
        )

      :error ->
        error(
          "a :tool_call event must carry a `status` of #{inspect(@statuses)} " <>
            "(028 FR-026): without it a call that failed and one that succeeded " <>
            "returning nothing are the same row"
        )
    end
  end

  # ⚠️ Presence of the key, not truthiness: a tool that returned `""`, `null` or
  # `[]` has a result, and demanding a non-empty one pushes callers to omit it.
  defp resolved(payload, status) do
    if has_key?(payload, "result") do
      :ok
    else
      error(
        "a :tool_call event with `status` #{inspect(status)} must carry a " <>
          "`result` key (028 FR-026), even when the tool returned nothing"
      )
    end
  end

  # ⚠️ Written out, not derived with `String.to_existing_atom/1`: that raises on a
  # key no loaded module has, turning a shape check on caller or JSON input into a
  # crash. These seven are the only keys read here.
  @keys %{
    "text" => :text,
    "block" => :block,
    "subtype" => :subtype,
    "tool_use_id" => :tool_use_id,
    "name" => :name,
    "status" => :status,
    "result" => :result
  }

  defp fetch(payload, key) when is_map(payload) do
    case Map.fetch(payload, key) do
      {:ok, value} -> {:ok, value}
      :error -> Map.fetch(payload, Map.fetch!(@keys, key))
    end
  end

  defp fetch(_payload, _key), do: :error

  defp has_key?(payload, key) when is_map(payload) do
    Map.has_key?(payload, key) or Map.has_key?(payload, Map.fetch!(@keys, key))
  end

  defp has_key?(_payload, _key), do: false

  defp error(message), do: {:error, field: :payload, message: message}
end
