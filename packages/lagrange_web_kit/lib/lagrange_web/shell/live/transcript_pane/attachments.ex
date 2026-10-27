defmodule LagrangeWeb.Shell.Live.TranscriptPane.Attachments do
  @moduledoc """
  The files the person's turns carried, read from their messages, each marked
  `"removed"` once the project no longer holds it (`studio/FR-028`).
  """
  @moduledoc tier: :internal

  alias LagrangeWeb.Shell.Live.TranscriptPane.Host

  @doc "A message's files, from its options."
  @spec of(map() | nil) :: [map()]
  def of(%{"attachments" => [_ | _] = attachments}), do: attachments
  def of(_options), do: []

  @doc "The messages, their files marked against what the project holds, in one read."
  @spec mark([map()], term()) :: [map()]
  def mark(messages, scope) do
    held = held(scope, Enum.flat_map(messages, &of(&1.options)))

    Enum.map(messages, fn message ->
      case of(message.options) do
        [] ->
          message

        files ->
          %{message | options: Map.put(message.options, "attachments", marked(files, held))}
      end
    end)
  end

  @doc "Puts on each run of a thread's history the files its brief carried."
  @spec of_runs([map()], term(), String.t()) :: [map()]
  def of_runs(runs, scope, thread_id) do
    ids = for %{message_id: id} <- runs, is_binary(id), do: id
    options = options(scope, thread_id, Enum.uniq(ids))

    Enum.map(runs, fn entry ->
      case options |> Map.get(Map.get(entry, :message_id)) |> of() do
        [] -> entry
        attachments -> Map.put(entry, :attachments, attachments)
      end
    end)
  end

  defp options(_scope, _thread_id, []), do: %{}

  defp options(scope, thread_id, ids) do
    query = [filter: [id: [in: ids]], select: [:id, :options]]

    case Lagrange.Engine.list_messages_for_thread(thread_id, scope: scope, query: query) do
      {:ok, messages} -> messages |> mark(scope) |> Map.new(&{&1.id, &1.options})
      {:error, _refused} -> %{}
    end
  end

  defp held(_scope, []), do: MapSet.new()

  defp held(scope, files) do
    ids = files |> Enum.map(& &1["id"]) |> Enum.filter(&is_binary/1) |> Enum.uniq()
    MapSet.new(Host.configured().held_assets(scope, ids))
  end

  defp marked(files, held) do
    Enum.map(files, fn file ->
      if MapSet.member?(held, file["id"]), do: file, else: Map.put(file, "removed", true)
    end)
  end
end
