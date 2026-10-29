defmodule Lagrange.Hosting.Publish.Redaction do
  @moduledoc """
  Removes the destructive operations from a migration rather than refusing the
  publish that carries it.

  The destructive operations of a mixed migration are cut from the copy that
  runs and returned as withheld operations for the caller to record. The
  **redacted source** is committed into the target workspace, so the applied
  schema and the migration history agree. A publish never refuses over a
  destructive operation: one renamed column would otherwise block every later
  publish with a message the person cannot act on.

  ## This function writes nothing

  It returns the redacted source and the withheld operations. Recording the
  `Lagrange.Hosting.PendingContraction` rows and committing the file belong to the
  deployment worker, which alone knows the deployment id and is the workspace
  session's only writer. Staying pure lets it be graded on a source string.

  ## What is cut, exactly

  A destructive top-level statement is cut whole. A destructive statement inside
  an `alter table` block is cut on its own, so the block's additive half still
  runs; a block left with nothing additive is cut entirely. The cut is a
  source-range patch, so every other byte survives as the agent wrote it and the
  committed diff stays readable.

  ## `down/0` is not redacted, and that is a debt

  ⚠️ A `down/0` that reverses a withheld operation will fail if
  `Schema.rollback/5` ever reaches it.

  Pairing an `up` statement with its reversing `down` is a judgment about
  intent, which these classifiers stay out of. The two workspaces' migration
  files may also diverge under the same version number; nothing here acts on it.
  """

  alias Lagrange.Hosting.Publish.MigrationClassifier
  alias Lagrange.Hosting.Publish.MigrationClassifier.Operation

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

  # An `alter` block is emptied when nothing additive survives in it. Computed
  # from what was KEPT rather than from a count of what was withheld: the two
  # agree only as long as every entry carries a category, and the day one does
  # not, a count would leave an empty `alter` behind while the kept list would
  # not.
  defp emptied_containers(withheld, kept) do
    surviving = kept |> Enum.map(& &1.container) |> Enum.reject(&is_nil/1)

    withheld
    |> Enum.map(& &1.container)
    |> Enum.reject(fn container ->
      is_nil(container) or
        Enum.any?(surviving, &(node_identity(&1) == node_identity(container)))
    end)
  end

  # Where the node starts, which is unique within one file and cheap. Comparing
  # the nodes themselves compares their metadata too, and two identical `remove`
  # lines in one migration are different operations.
  defp node_identity(nil), do: nil

  defp node_identity(node) do
    range = Sourceror.get_range(node)
    {range.start[:line], range.start[:column]}
  end

  # A cut leaves the whitespace that surrounded what it removed. The redacted
  # file is committed and read by people, so runs of blank lines are collapsed
  # and trailing whitespace dropped -- nothing that changes what the file does,
  # and it keeps the committed artifact something `mix format --check-formatted`
  # would not immediately object to.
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

  # A cut at the bottom of a block leaves a blank line hanging above its `end`,
  # which is the one whitespace artefact a reader of the committed file would
  # read as sloppiness rather than as redaction.
  defp drop_blanks_before_end(lines) do
    lines
    |> Enum.zip(Enum.drop(lines, 1) ++ [nil])
    |> Enum.reject(fn {line, next} -> line == "" and is_binary(next) and closing?(next) end)
    |> Enum.map(&elem(&1, 0))
  end

  defp closing?(line), do: String.trim(line) in ["end", "end)", "}"]
end
