defmodule Lagrange.Hosting.Publish.Redaction do
  @moduledoc """
  Removes the destructive operations from a migration rather than refusing the
  publish that carries it.

  The destructive operations of a mixed migration are cut from the copy that runs
  and returned as withheld operations; the redacted source is committed into the
  target workspace. A publish never refuses over a destructive operation.

  It writes nothing: the deployment worker records the
  `Lagrange.Hosting.PendingContraction` rows and commits the file.

  A destructive top-level statement is cut whole; one inside an `alter table` block
  is cut on its own, and a block left with nothing additive is cut entirely. The cut
  is a source-range patch.

  ⚠️ `down/0` is not redacted: one that reverses a withheld operation fails if
  `Schema.rollback/5` ever reaches it.
  """

  alias Lagrange.Platform.MigrationClassifier
  alias Lagrange.Platform.MigrationClassifier.Operation

  @doc """
  The copy of `source` that may be applied, and everything withheld from it.

  `:source` is byte-identical to the input when nothing was withheld.
  `:withheld` carries one `Operation` per ledger row the caller must record,
  each already categorised as `PendingContraction`'s `operation` constraint
  names it.

  Answers `{:error, {:unreadable, reason}}` for a migration with neither a
  readable `up/0` nor a `change/0`. There is no partial answer to give there —
  nothing can be cut from a file whose statements were never found — and the
  caller's answer is to withhold the migration whole rather than to apply an
  unread one.
  """
  @spec redact(String.t()) ::
          {:ok, %{source: String.t(), withheld: [Operation.t()]}}
          | {:error, {:unreadable, String.t()}}
  def redact(source) when is_binary(source) do
    with {:ok, entries} <- MigrationClassifier.analyze(source) do
      {kept, withheld} = Enum.split_with(entries, &(&1.category == :additive))

      {:ok,
       %{
         source: cut(source, withheld, kept),
         withheld: Enum.map(withheld, &%Operation{category: &1.category, statement: &1.statement})
       }}
    end
  end

  defp cut(source, [], _kept), do: source

  defp cut(source, withheld, kept) do
    emptied = emptied_containers(withheld, kept)

    patches =
      withheld
      |> Enum.map(fn entry ->
        if entry.container in emptied, do: entry.container, else: entry.node
      end)
      |> Enum.uniq_by(&node_identity/1)
      |> Enum.map(&Sourceror.Patch.new(Sourceror.get_range(&1), ""))

    source
    |> Sourceror.patch_string(patches)
    |> tidy()
  end

  defp emptied_containers(withheld, kept) do
    surviving = kept |> Enum.map(& &1.container) |> Enum.reject(&is_nil/1)

    withheld
    |> Enum.map(& &1.container)
    |> Enum.reject(fn container ->
      is_nil(container) or
        Enum.any?(surviving, &(node_identity(&1) == node_identity(container)))
    end)
  end

  # ⚠️ Where the node starts: comparing nodes compares metadata, and two identical
  # `remove` lines are different operations.
  defp node_identity(nil), do: nil

  defp node_identity(node) do
    range = Sourceror.get_range(node)
    {range.start[:line], range.start[:column]}
  end

  defp tidy(source) do
    source
    |> String.split("\n")
    |> Enum.map(&String.trim_trailing/1)
    |> Enum.chunk_by(&(&1 == ""))
    |> Enum.flat_map(fn
      ["" | _] = blanks -> Enum.take(blanks, 1)
      chunk -> chunk
    end)
    |> drop_blanks_before_end()
    |> Enum.join("\n")
  end

  defp drop_blanks_before_end(lines) do
    lines
    |> Enum.zip(Enum.drop(lines, 1) ++ [nil])
    |> Enum.reject(fn {line, next} -> line == "" and is_binary(next) and closing?(next) end)
    |> Enum.map(&elem(&1, 0))
  end

  defp closing?(line), do: String.trim(line) in ["end", "end)", "}"]
end
