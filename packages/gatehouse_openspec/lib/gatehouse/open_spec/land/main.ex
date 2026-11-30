defmodule Gatehouse.OpenSpec.Land.Main do
  @moduledoc """
  The one record of a repository's `main` (`coding-loop/FR-1968`, design D3
  of `make-the-land-queue-the-one-landing-path`): `main.json` in the land
  queue's directory holds the last full prove of `main`, its `"sha"`,
  `"state"` (`"green"` or `"red"`), the red `"steps"`, the failing `"tests"`,
  the `"log"` and the `"green_sha"`, the last sha proved green. Only the prove
  of `main` writes it (`write/2`), which says whether the write opened,
  kept or closed the repository's `main-red` item. `base/1` turns it into
  the verdict fields `Gatehouse.OpenSpec.Land.Split.red/4` reads.
  """
  @moduledoc tier: :internal

  @file_name "main.json"

  @type main_record :: %{optional(String.t()) => term()}

  @doc "The record's path in the queue directory `dir`."
  @spec path(Path.t()) :: Path.t()
  def path(dir), do: Path.join(dir, @file_name)

  @doc "The record in `dir`, or nil when none is written or it does not parse."
  @spec read(Path.t()) :: main_record() | nil
  def read(dir) do
    with {:ok, text} <- File.read(path(dir)),
         {:ok, %{} = record} <- JSON.decode(text) do
      record
    else
      _ -> nil
    end
  end

  @doc """
  Writes the prove of `main` at `prove["sha"]` (`"state"`, `"steps"`,
  `"tests"`, `"log"` and, once `culprit/3` named it, the `"culprit"` row)
  as the record of `dir`, carrying the last green sha and, while red, the
  culprit.
  Returns `:opened` when it turns the record red or adds a red step or test,
  `:closed` when it turns a red record green, and `:kept` otherwise.
  """
  @spec write(Path.t(), main_record()) :: :opened | :kept | :closed
  def write(dir, prove) do
    old = read(dir)
    red? = prove["state"] == "red"

    record = %{
      "sha" => prove["sha"],
      "state" => if(red?, do: "red", else: "green"),
      "steps" => if(red?, do: prove["steps"] || [], else: []),
      "tests" => if(red?, do: prove["tests"] || [], else: []),
      "log" => prove["log"],
      "green_sha" => if(red?, do: old && old["green_sha"], else: prove["sha"]),
      "culprit" => if(red?, do: prove["culprit"] || (old && old["culprit"]))
    }

    File.mkdir_p!(dir)
    temporary = path(dir) <> ".#{System.pid()}.tmp"
    File.write!(temporary, JSON.encode!(record))
    File.rename!(temporary, path(dir))
    change(old, record)
  end

  defp change(old, %{"state" => "green"}), do: if(red?(old), do: :closed, else: :kept)

  defp change(old, record),
    do: if(red?(old) and new_red(old, record) == [], do: :kept, else: :opened)

  defp red?(record), do: match?(%{"state" => "red"}, record)

  defp new_red(old, record),
    do: (record["steps"] -- old["steps"]) ++ (record["tests"] -- old["tests"])

  @doc """
  The verdict fields of a red record: `"base_red"`, `"base_tests"` and
  `"base_sha"`; an empty map for a green or missing one.
  """
  @spec base(main_record() | nil) :: map()
  def base(%{"state" => "red"} = record),
    do: %{
      "base_red" => record["steps"],
      "base_tests" => record["tests"],
      "base_sha" => record["sha"]
    }

  def base(_record), do: %{}

  @doc """
  The suspect batches of a red `record` (`coding-loop/FR-1969`, design D4):
  the landed rows of `rows` (oldest first) after the one that landed the
  record's last green sha, or all of them when none did, grouped in landing
  order by their `"batch"` (a row without one is a batch of its own).
  """
  @spec suspects([map()], main_record()) :: [[map()]]
  def suspects(rows, record) do
    landed = Enum.filter(rows, &(&1["outcome"] == "landed"))
    green = record["green_sha"]

    landed
    |> Enum.find_index(&(green != nil and &1["merge"] == green))
    |> case do
      nil -> landed
      i -> Enum.drop(landed, i + 1)
    end
    |> Enum.chunk_by(&(&1["batch"] || &1["merge"]))
  end

  @doc """
  The culprit among the suspect `batches` of a red `record`: one batch of one
  entry is it at once. Otherwise `run.(sha, tests)` (`:green` or `:red`) runs
  the record's failing tests alone on each batch's landed `main`, oldest
  first, and then on halves of the first red batch's entries; the last
  suspect, the `main` the record proved red, is never run again.
  `{:culprit, row}`, or `:none` when there is no suspect.
  """
  @spec culprit([[map()]], main_record(), (String.t(), [String.t()] -> :green | :red)) ::
          {:culprit, map()} | :none
  def culprit([], _record, _run), do: :none
  def culprit([[row]], _record, _run), do: {:culprit, row}

  def culprit(batches, record, run) do
    {last, earlier} = List.pop_at(batches, -1)
    red? = &(run.(&1, record["tests"] || []) == :red)
    batch = Enum.find(earlier, last, &red?.(List.last(&1)["merge"]))
    {:culprit, bisect(batch, red?)}
  end

  # The first entry of `rows` whose landed `main` is red, the last one known red.
  defp bisect([row], _red?), do: row

  defp bisect(rows, red?) do
    {left, right} = Enum.split(rows, div(length(rows), 2))
    if red?.(List.last(left)["merge"]), do: bisect(left, red?), else: bisect(right, red?)
  end

  @doc """
  The fix-forward item of the culprit `row` of a red `record` in repository
  `repo`: keyed `fixforward:REPO:BRANCH`, naming the steps, the tests and the
  log. `main` is never reverted (`coding-loop/FR-1969`).
  """
  @spec fixforward(String.t(), map(), main_record()) :: map()
  def fixforward(repo, row, record) do
    %{
      key: "fixforward:#{repo}:#{row["branch"]}",
      branch: row["branch"],
      change: row["change"],
      steps: record["steps"] || [],
      tests: record["tests"] || [],
      log: record["log"],
      sha: record["sha"]
    }
  end
end
