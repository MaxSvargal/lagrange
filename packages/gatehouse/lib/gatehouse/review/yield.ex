defmodule Gatehouse.Review.Yield do
  @moduledoc """
  The yield of each review rule (`verification/FR-908`). Each run of
  `mix gatehouse.review` appends a `run` row (branch, the sources that ran)
  and a `finding` row per finding to a TSV file, `.git/gatehouse/review.tsv`
  unless `review: [yield:]` names another. A finding is keyed by its
  fingerprint, the rule, file and normalized text of its line, so a moved
  line stays the same finding. A firing is a fingerprint on a branch; it
  counts as acted on once a later run on that branch, where its source ran,
  no longer has it.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Review.Finding

  @min_firings 20

  @spec path(Path.t(), keyword()) :: Path.t() | nil
  def path(root, settings) do
    case settings[:yield] do
      nil -> default_path(root)
      path -> Path.expand(path, root)
    end
  end

  defp default_path(root) do
    case System.cmd("git", ~w(rev-parse --git-common-dir), cd: root, stderr_to_stdout: true) do
      {dir, 0} -> Path.join([Path.expand(String.trim(dir), root), "gatehouse", "review.tsv"])
      _ -> nil
    end
  end

  @doc "The rule, file and whitespace-collapsed text of the finding's line, hashed."
  @spec fingerprint(Path.t(), Finding.t()) :: String.t()
  def fingerprint(root, %Finding{} = finding) do
    text =
      with {:ok, body} <- File.read(Path.join(root, finding.file)),
           line when is_binary(line) <- body |> String.split("\n") |> Enum.at(finding.line - 1) do
        line |> String.split(~r/\s+/, trim: true) |> Enum.join(" ")
      else
        _ -> finding.claim
      end

    :sha256
    |> :crypto.hash(Enum.join([finding.rule, finding.file, text], "\n"))
    |> Base.encode16(case: :lower)
    |> binary_part(0, 16)
  end

  @doc "Appends the report's run and finding rows to `path`."
  @spec record(Path.t(), Path.t(), map(), String.t()) :: :ok | {:error, term()}
  def record(path, root, report, branch) do
    id = 6 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)
    ran = for {name, :ran} <- report.sources, do: Atom.to_string(name)

    rows = [
      ["run", id, branch, Enum.join(ran, ",")]
      | for(
          f <- report.findings,
          uniq: true,
          do: ["finding", id, f.rule, Atom.to_string(f.source), fingerprint(root, f)]
        )
    ]

    text = Enum.map_join(rows, &(Enum.join(&1, "\t") <> "\n"))

    with :ok <- File.mkdir_p(Path.dirname(path)), do: File.write(path, text, [:append])
  end

  @doc "The current branch, or `CI_COMMIT_REF_NAME` on a detached head."
  @spec branch(Path.t()) :: String.t()
  def branch(root) do
    case System.cmd("git", ~w(rev-parse --abbrev-ref HEAD), cd: root, stderr_to_stdout: true) do
      {name, 0} when name != "HEAD\n" -> String.trim(name)
      _ -> System.get_env("CI_COMMIT_REF_NAME") || "HEAD"
    end
  end

  @doc "`[%{rule, source, firings, acted, remove?}]` from the rows in `path`, by rule."
  @spec rules(Path.t()) :: [map()]
  def rules(path) do
    {runs, findings} = path |> read() |> Enum.split_with(&(&1.kind == :run))
    runs = Enum.with_index(runs, fn run, index -> Map.put(run, :index, index) end)
    run_of = Map.new(runs, &{&1.id, &1})

    findings
    |> Enum.filter(&Map.has_key?(run_of, &1.id))
    |> Enum.group_by(&{run_of[&1.id].branch, &1.rule, &1.source, &1.fingerprint})
    |> Enum.map(fn {{branch, rule, source, _}, seen} ->
      last = seen |> Enum.map(&run_of[&1.id].index) |> Enum.max()

      acted =
        Enum.any?(
          runs,
          &(&1.branch == branch and &1.index > last and MapSet.member?(&1.sources, source))
        )

      {{rule, source}, acted}
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.map(fn {{rule, source}, acted} ->
      firings = length(acted)
      acted = Enum.count(acted, & &1)

      %{
        rule: rule,
        source: source,
        firings: firings,
        acted: acted,
        remove?: firings >= @min_firings and acted * 2 < firings
      }
    end)
    |> Enum.sort_by(&{not &1.remove?, &1.rule})
  end

  defp read(path) do
    case path && File.read(path) do
      {:ok, body} -> body |> String.split("\n", trim: true) |> Enum.flat_map(&row/1)
      _ -> []
    end
  end

  defp row(line) do
    case String.split(line, "\t") do
      ["run", id, branch, ran] ->
        [
          %{
            kind: :run,
            id: id,
            branch: branch,
            sources: MapSet.new(String.split(ran, ",", trim: true))
          }
        ]

      ["finding", id, rule, source, fingerprint] ->
        [%{kind: :finding, id: id, rule: rule, source: source, fingerprint: fingerprint}]

      _ ->
        []
    end
  end

  @doc "The yield listing in Markdown, the rules to remove first."
  @spec listing([map()]) :: String.t()
  def listing([]), do: "No review runs recorded yet.\n"

  def listing(rules) do
    """
    A firing counts as acted on once a later run on its branch no longer has it, \
    which also counts code removed for another reason.

    | rule | source | firings | acted on | verdict |
    | --- | --- | --- | --- | --- |
    """ <>
      Enum.map_join(rules, fn r ->
        verdict =
          if r.remove?,
            do: "remove: fewer than half of #{@min_firings}+ firings acted on",
            else: "keep"

        "| #{r.rule} | #{r.source} | #{r.firings} | #{r.acted} | #{verdict} |\n"
      end)
  end
end
