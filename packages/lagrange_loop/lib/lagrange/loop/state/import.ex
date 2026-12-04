defmodule Lagrange.Loop.State.Import do
  @moduledoc """
  The one-time import of a decision log file into the ledger
  (`coding-loop/FR-232`): one `decision` per row not yet imported, keyed
  by the hash of the row, at the row's date, with its fields fitted to
  `coding-loop/FR-229`. The source file is only read.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Decision, Orchestrator}

  @short 140
  @references 5
  @zero %{imported: 0, skipped: 0, cut: 0, dropped: 0}

  @doc """
  Imports the rows of `path` into the ledger of `root`, and returns the
  counts `imported`, `skipped` (already present), `cut` (fields cut to
  their limit) and `dropped` (evidence that is not a reference).
  """
  @spec decisions(Path.t(), Path.t(), keyword()) :: {:ok, map()} | {:error, String.t()}
  def decisions(root, path, opts \\ []) do
    with {:ok, text} <- File.read(path) do
      present = MapSet.new(Orchestrator.list(root, kind: "decision"), & &1.key)

      text
      |> String.split("\n", trim: true)
      |> Enum.reject(&(String.starts_with?(&1, "#") or String.starts_with?(&1, "date\t")))
      |> Enum.reduce_while({:ok, @zero}, &row(root, present, opts, &1, &2))
    else
      {:error, reason} -> {:error, "#{path}: #{:file.format_error(reason)}"}
    end
  end

  defp row(root, present, opts, row, {:ok, counts}) do
    key = "import:" <> hash(row)

    if MapSet.member?(present, key),
      do: {:cont, {:ok, %{counts | skipped: counts.skipped + 1}}},
      else: import(root, key, row, counts, opts)
  end

  defp import(root, key, row, counts, opts) do
    [date, session, repo, what, why, evidence, undo] =
      (String.split(row, "\t") ++ List.duplicate("", 7)) |> Enum.take(7)

    {what, cut_what} = cut(what)
    {why, cut_why} = cut(why)
    {references, dropped} = references(evidence)

    data =
      %{
        "what" => what,
        "why" => why,
        "evidence" => references,
        "undo" => if(String.trim(undo) == "", do: "none", else: undo)
      }
      |> put_present("repo", repo)

    opts = opts |> Keyword.merge(at: at(date), data: data) |> put_session(session)

    case Orchestrator.put(root, "decision", key, what, opts) do
      {:ok, _} ->
        {:cont,
         {:ok,
          %{
            counts
            | imported: counts.imported + 1,
              cut: counts.cut + cut_what + cut_why,
              dropped: counts.dropped + dropped
          }}}

      {:error, reason} ->
        {:halt, {:error, "row #{inspect(String.slice(row, 0, 60))}: #{reason}"}}
    end
  end

  defp cut(text) do
    if String.length(text) > @short, do: {String.slice(text, 0, @short), 1}, else: {text, 0}
  end

  defp references(evidence) do
    parts = String.split(evidence, ~r/[\s,]+/, trim: true)
    {kept, rejected} = Enum.split_with(parts, &Decision.reference?/1)
    {Enum.take(kept, @references), length(rejected) + max(length(kept) - @references, 0)}
  end

  defp at(date) do
    case DateTime.from_iso8601(String.trim(date)) do
      {:ok, at, _} ->
        at

      _ ->
        case Date.from_iso8601(String.slice(String.trim(date), 0, 10)) do
          {:ok, day} -> DateTime.new!(day, ~T[00:00:00.000000])
          _ -> DateTime.utc_now()
        end
    end
  end

  defp put_present(map, _key, ""), do: map
  defp put_present(map, key, value), do: Map.put(map, key, value)

  defp put_session(opts, ""), do: opts
  defp put_session(opts, session), do: Keyword.put_new(opts, :session, session)

  defp hash(row),
    do: :crypto.hash(:sha256, row) |> Base.encode16(case: :lower) |> binary_part(0, 12)
end
