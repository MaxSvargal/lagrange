defmodule Lagrange.Loop.VerdictClass do
  @moduledoc """
  The class of each `red` or `lost` row of the host's verdict stream
  (`coding-loop/FR-354`, design D5 and D6):

    * `lost` for a `lost` row;
    * `env` when the run exited 75 (`EX_TEMPFAIL`, the preflight's refusal)
      or 127, or a failure is of class `environment` or names a dependency
      that is not available; the evidence names the missing input and the
      command that provides it;
    * `load` when every failed step failed only by timeouts, the load at the
      end exceeded the host's heavy-run turns, and the run is the first of
      that commit and gate (no earlier finished row, not a rerun);
    * `code` in every other case, a run whose failures cannot be read
      included.

  The failures of a run are the `failures` of the report its row names
  (`gates/FR-020`): each with `step`, `class`, `message` and, where known,
  `kind` (`timeout`), `evidence` and `repair`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Verdicts

  @type class :: String.t()
  @type failures :: {:ok, [map()]} | :error

  @evidence_bytes 1000

  @doc """
  The `{class, evidence}` of finished `row`, read among the stream's
  `rows`, with the run's `failures`. `opts[:turns]` is the host's
  heavy-run turns when the row names none.
  """
  @spec classify(map(), [map()], failures(), keyword()) :: {class(), String.t()}
  def classify(row, rows, failures, opts \\ [])

  def classify(%{"status" => "lost"} = row, _rows, _failures, _opts),
    do: {"lost", "the run #{row["run"]} never ended; boot #{row["boot"]}"}

  def classify(row, rows, failures, opts) do
    listed = if match?({:ok, _}, failures), do: elem(failures, 1), else: []

    cond do
      env = env(row, listed) -> {"env", env}
      load = load(row, rows, failures, opts) -> {"load", load}
      true -> {"code", code(row, failures)}
    end
  end

  @doc """
  Classifies each `red` or `lost` row of the stream at `path` that has no
  `classified` row yet and appends one naming its class and evidence; the
  rows appended. `opts[:failures]` reads a row's failures (default: the
  report its `failures` field names).
  """
  @spec classify_new(Path.t(), keyword()) :: [map()]
  def classify_new(path, opts \\ []) do
    rows = Verdicts.read(path)
    done = MapSet.new(for r <- rows, r["row"] == "classified", do: r["of"])
    read = Keyword.get(opts, :failures, &failures/1)

    for row <- Verdicts.finished(rows),
        row["status"] in ["red", "lost"],
        row["id"] not in done do
      {class, evidence} = classify(row, rows, read.(row), opts)

      classified =
        row
        |> Map.take(~w(run repo gate commit base failed exit log load turns rerun_of))
        |> Map.merge(%{
          "row" => "classified",
          "id" => row["id"] <> "/classified",
          "of" => row["id"],
          "class" => class,
          "evidence" => clip(evidence),
          "at" => DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
        })

      :ok = Verdicts.append(path, classified)
      classified
    end
  end

  @doc "The failures of `row`'s report (`gates/FR-020`), or `:error` when it names none or it does not read."
  @spec failures(map()) :: failures()
  def failures(%{"failures" => path}) when is_binary(path) and path != "" do
    with {:ok, text} <- File.read(path),
         {:ok, %{"failures" => list}} when is_list(list) <- JSON.decode(text) do
      {:ok, list}
    else
      _ -> :error
    end
  end

  def failures(_row), do: :error

  defp env(row, listed) do
    missing =
      Enum.filter(listed, fn f ->
        f["class"] == "environment" or text(f) =~ "dependency is not available"
      end)

    cond do
      missing != [] ->
        Enum.map_join(missing, "; ", fn f ->
          what = f["evidence"] || f["message"] || "a missing input"
          "#{f["step"]}: #{what}" <> if(f["repair"], do: "; repair: #{f["repair"]}", else: "")
        end)

      row["exit"] in [75, 127] ->
        "exit #{row["exit"]}: a missing input; see #{row["log"]}"

      true ->
        nil
    end
  end

  defp load(row, rows, {:ok, [_ | _] = listed}, opts) do
    failed = row["failed"] || []
    turns = row["turns"] || opts[:turns]
    load = row["load"]

    steps_covered? =
      failed != [] and Enum.all?(failed, fn step -> Enum.any?(listed, &(&1["step"] == step)) end)

    if steps_covered? and Enum.all?(listed, &timeout?/1) and is_number(load) and
         is_number(turns) and load > turns and first?(row, rows) do
      "#{length(listed)} timeouts (#{Enum.map_join(listed, ", ", &name/1)}) at load #{load} over #{turns} turns"
    end
  end

  defp load(_row, _rows, _failures, _opts), do: nil

  # The first finished run of this commit and gate: no earlier row, not a rerun.
  defp first?(row, rows) do
    row["rerun_of"] in [nil, ""] and
      rows
      |> Verdicts.finished()
      |> Enum.take_while(&(&1["id"] != row["id"]))
      |> Enum.all?(&(&1["commit"] != row["commit"] or &1["gate"] != row["gate"]))
  end

  defp code(row, :error),
    do: "failed #{Enum.join(row["failed"] || [], ", ")}; failures unreadable; log #{row["log"]}"

  defp code(row, {:ok, listed}) do
    again = if row["rerun_of"] in [nil, ""], do: "", else: "a rerun red again; "

    "#{again}failed #{Enum.join(row["failed"] || [], ", ")}: #{Enum.map_join(listed, "; ", &name/1)}; log #{row["log"]}"
  end

  defp timeout?(f),
    do: f["kind"] == "timeout" or text(f) =~ ~r/\btimed? ?out\b|TimeoutError|\btimeout\b/i

  defp name(f), do: Enum.join(Enum.reject([f["step"], f["test"]], &is_nil/1), " ")

  defp text(f), do: "#{f["message"]} #{f["evidence"]}"

  defp clip(text) when byte_size(text) <= @evidence_bytes, do: text
  defp clip(text), do: String.slice(text, 0, @evidence_bytes - 3) <> "..."
end
