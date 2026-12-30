defmodule Gatehouse.Tests.Unrecorded do
  @moduledoc """
  Carries a pass over the moment its test file gets a compiler record
  (`testing/FR-12205`). A file with no record is keyed over its module closure,
  and the run that passes it writes its record, so its next key is narrower and
  has no pass. The selection notes which files had no record; the next lookup
  builds that wider graph once over the same tree and records each pass and skip
  it finds there under the key of now.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Store

  @doc "The directory of the notes beside `store`, one for each tree."
  def dir(store), do: Store.beside(store, "unrecorded")

  @doc "Notes the files of `graph` with no record, before a run records them."
  def note(%{links: %{unrecorded: unrecorded}} = graph, store) do
    if MapSet.size(unrecorded) > 0,
      do: Gatehouse.AtomicFile.write!(path(graph, store), :erlang.term_to_binary(unrecorded))

    :ok
  end

  def note(_graph, _store), do: :ok

  @doc "Records under its key of now each pass and skip a test got before its record, once for a note."
  def carry(%{links: %{unrecorded: unrecorded}} = graph, store) do
    with {:ok, noted} <- File.read(path(graph, store)),
         [_ | _] = without <-
           noted |> :erlang.binary_to_term() |> MapSet.difference(unrecorded) |> Enum.to_list() do
      opts =
        graph.opts |> Keyword.delete(:compile) |> Keyword.merge(mode: :node, without: without)

      before = graph.root |> Closure.build(opts) |> Closure.keys_in(graph.tests)

      for {test, key} <- Closure.keys_in(graph, graph.tests), before[test] != key do
        if Store.passed?(store, before[test]), do: Store.record(store, key)
        if Store.skipped?(store, before[test]), do: Store.record_skip(store, key)
      end

      File.rm(path(graph, store))
    end

    :ok
  end

  def carry(_graph, _store), do: :ok

  defp path(graph, store) do
    root = :crypto.hash(:sha256, Path.expand(graph.root))
    Path.join(dir(store), Base.encode16(root, case: :lower))
  end
end
