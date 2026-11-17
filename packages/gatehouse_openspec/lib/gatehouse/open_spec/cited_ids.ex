defmodule Gatehouse.OpenSpec.CitedIds do
  @moduledoc """
  Requirement ids that files git does not ignore under the `trees:`, outside
  the OpenSpec root, cite while no living spec, active change or upstream
  spec holds them, counted per namespace against the `cited:` ceiling (`testing/FR-298`). A
  namespace over its row fails, naming each of its citations in the files
  changed since `HEAD`, or every one when none changed; `Lowered` reports a
  namespace under its row. A `fixture-*` id is never counted and fails
  outside a `test/` directory (`verification/FR-1030`). Rows are
  `<namespace>\\t<count>`; with no `cited:` setting the check finds nothing.
  """

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.ScenarioLinks

  @pattern "(^|[^A-Za-z0-9_/.-])[a-z][a-z0-9-]*/FR-[0-9]+"
  @id ~r{([a-z][a-z0-9-]*)/FR-([0-9]+)$}
  @escape ~r{^\\[nrt]}

  @type citation :: %{
          id: String.t(),
          namespace: String.t(),
          number: non_neg_integer(),
          file: String.t(),
          line: pos_integer()
        }

  @doc "Every requirement id the files git does not ignore under the `trees:` cite, outside the OpenSpec root."
  @spec cited(Path.t()) :: [citation()]
  def cited(root),
    do: Gatehouse.SourceCache.once({__MODULE__, :cited, root}, fn _ -> grep(root) end)

  # One `git grep` per run for both cited-id checks (`gates/FR-028`).
  defp grep(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    paths = settings[:trees] ++ [":(exclude)#{settings[:root]}"]
    args = ["grep", "--untracked", "-n", "-o", "-I", "-E", @pattern, "--" | paths]

    case System.cmd("git", args, cd: root) do
      {out, 0} -> out |> String.split("\n", trim: true) |> Enum.flat_map(&citation/1)
      {_out, 1} -> []
      {out, code} -> raise "git grep exited #{code}\n#{out}"
    end
  end

  defp citation(row) do
    with [file, line, match] <- String.split(row, ":", parts: 3),
         [id, namespace, number] <- Regex.run(@id, String.replace(match, @escape, "")) do
      [
        %{
          id: id,
          namespace: namespace,
          number: String.to_integer(number),
          file: file,
          line: String.to_integer(line)
        }
      ]
    else
      _ -> []
    end
  end

  @doc "The citations, fixture ids aside, whose id no living spec, active change or upstream spec holds."
  @spec unheld(Path.t()) :: [citation()]
  def unheld(root), do: unheld(root, cited(root))

  defp unheld(root, citations) do
    held =
      for id <- ScenarioLinks.requirements(root),
          [_, namespace, number] <- [Regex.run(@id, id)],
          into: MapSet.new(),
          do: {namespace, String.to_integer(number)}

    Enum.reject(citations, &(fixture?(&1) or MapSet.member?(held, {&1.namespace, &1.number})))
  end

  defp fixture?(citation), do: String.starts_with?(citation.namespace, "fixture-")

  defp under_test?(file), do: "test" in (file |> Path.dirname() |> Path.split())

  @doc "Unheld citations per namespace."
  @spec counts(Path.t()) :: %{String.t() => pos_integer()}
  def counts(root), do: root |> unheld() |> Enum.frequencies_by(& &1.namespace)

  @impl true
  def findings(root) do
    with file when is_binary(file) <- Gatehouse.OpenSpec.settings(root)[:cited] do
      ceilings = read(root, file)
      changed = changed(root)
      citations = cited(root)

      stray_fixtures(citations) ++
        for {namespace, list} <-
              root |> unheld(citations) |> Enum.group_by(& &1.namespace) |> Enum.sort(),
            row = Map.get(ceilings, namespace, 0),
            length(list) > row,
            citation <- named(list, changed) do
          %Finding{
            rule: "cited ids",
            file: citation.file,
            line: citation.line,
            message:
              "#{citation.id} is held by no spec; #{namespace} cites #{length(list)}, over its row of #{row} in #{file}"
          }
        end
    else
      nil -> []
    end
  end

  defp stray_fixtures(citations) do
    for citation <- citations, fixture?(citation), not under_test?(citation.file) do
      %Finding{
        rule: "cited ids",
        file: citation.file,
        line: citation.line,
        message: "#{citation.id} is a fixture id outside a test/ directory",
        blocking: true
      }
    end
  end

  defp named(list, changed) do
    case Enum.filter(list, &MapSet.member?(changed, &1.file)) do
      [] -> list
      touched -> touched
    end
  end

  defp changed(root) do
    with {diff, 0} <-
           System.cmd("git", ~w(diff --name-only --relative HEAD),
             cd: root,
             stderr_to_stdout: true
           ),
         {new, 0} <- System.cmd("git", ~w(ls-files --others --exclude-standard), cd: root) do
      MapSet.new(String.split(diff <> new, "\n", trim: true))
    else
      _ -> MapSet.new()
    end
  end

  @doc "The `cited:` rows under `root`."
  @spec read(Path.t(), Path.t()) :: %{String.t() => non_neg_integer()}
  def read(root, file) do
    path = Path.join(root, file)

    for line <- if(File.regular?(path), do: path |> File.read!() |> String.split("\n"), else: []),
        not String.starts_with?(line, "#"),
        [namespace, count] <- [String.split(line, "\t")],
        into: %{},
        do: {namespace, String.to_integer(String.trim(count))}
  end

  @doc """
  Lowers each `cited:` row to its namespace's count and drops a row whose
  count is 0 (`testing/FR-298`). It never raises a row or adds one: it
  returns `{:ok, kept}`, the `{namespace, count, row}` of each namespace
  left as it is (`row` is `nil` when it has none).
  """
  @spec write(Path.t()) :: {:ok, [{String.t(), pos_integer(), non_neg_integer() | nil}]}
  def write(root) do
    file = Gatehouse.OpenSpec.settings(root)[:cited] || raise "no `openspec: [cited: path]`"
    counts = counts(root)
    current = read(root, file)

    written =
      for {ns, count} <- counts, row = Map.get(current, ns), row != nil, into: %{} do
        {ns, min(row, count)}
      end

    rows = written |> Enum.sort() |> Enum.map_join(fn {ns, n} -> "#{ns}\t#{n}\n" end)

    File.write!(
      Path.join(root, file),
      "# Requirement ids cited outside openspec/ that no spec holds, per namespace (testing/FR-298).\n" <>
        "# `mix openspec.check` fails a rise; `mix gatehouse.openspec.cited --write` rewrites the rows.\n" <>
        rows
    )

    {:ok,
     for({ns, count} <- counts, count > Map.get(current, ns, -1), do: {ns, count, current[ns]})}
  end

  defmodule Lowered do
    @moduledoc """
    Reports each namespace citing fewer unheld ids than its `cited:` row,
    with the row to lower it to (`testing/FR-298`); it never blocks.
    """

    @behaviour Gatehouse.Check

    alias Gatehouse.OpenSpec.CitedIds

    @impl true
    def blocking?, do: false

    @impl true
    def findings(root) do
      with file when is_binary(file) <- Gatehouse.OpenSpec.settings(root)[:cited] do
        counts = CitedIds.counts(root)

        for {namespace, row} <- root |> CitedIds.read(file) |> Enum.sort(),
            count = Map.get(counts, namespace, 0),
            count < row do
          %Finding{
            rule: "cited ids",
            file: file,
            message:
              "#{namespace} cites #{count} ids no spec holds, under its row of #{row}; lower it to #{count}"
          }
        end
      else
        nil -> []
      end
    end
  end
end
