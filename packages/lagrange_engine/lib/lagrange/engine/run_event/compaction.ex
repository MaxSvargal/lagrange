defmodule Lagrange.Engine.RunEvent.Compaction do
  @moduledoc """
  What a compacted run's event keeps (`agents/FR-431`): every row and every
  field the transcript draws. A write's file body moves to the run's archive
  and the place it held says `"archived" => true`.

  | Kind | Cut |
  |---|---|
  | `:tool_call` named Write, Edit or MultiEdit | `input`'s `content`, `contents`, `old_string`, `new_string`, and each of `edits`' |
  | `:handoff` | `content` and `contents` of each of `input.handoff.output.files` |
  | any other | nothing |
  """
  @moduledoc tier: :internal

  @writes ~w(write edit multiedit)
  @bodies ~w(content contents old_string new_string)

  @doc "The payload `event` keeps once its run is compacted."
  @spec payload(%{kind: atom(), payload: map()}) :: map()
  def payload(%{kind: :tool_call, payload: %{"name" => name, "input" => input} = payload})
      when is_binary(name) and is_map(input) do
    if String.downcase(name) in @writes,
      do: Map.put(payload, "input", write_input(input)),
      else: payload
  end

  def payload(%{
        kind: :handoff,
        payload: %{"input" => %{"handoff" => %{"output" => %{"files" => files}}}} = payload
      })
      when is_list(files) do
    put_in(payload, ["input", "handoff", "output", "files"], Enum.map(files, &cut/1))
  end

  def payload(%{payload: payload}), do: payload

  @doc "Whether compacting `event` changes its row."
  @spec cuts?(%{kind: atom(), payload: map()}) :: boolean()
  def cuts?(event), do: payload(event) != event.payload

  defp write_input(%{"edits" => edits} = input) when is_list(edits),
    do: cut(%{input | "edits" => Enum.map(edits, &cut/1)})

  defp write_input(input), do: cut(input)

  defp cut(map) when is_map(map) do
    case Map.take(map, @bodies) do
      empty when map_size(empty) == 0 -> map
      _bodies -> map |> Map.drop(@bodies) |> Map.put("archived", true)
    end
  end

  defp cut(other), do: other
end
