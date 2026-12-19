defmodule Gatehouse.Mutation.Report do
  @moduledoc """
  The mutation report (`verification/FR-027`): each module's outcome counts
  and its score, caught over scored. The optional evidence check has no score threshold.
  """

  @outcomes ~w(killed timeout survived uncovered invalid)a

  defstruct [:root, :head, scope: [], mutants: []]

  @type t :: %__MODULE__{
          root: Path.t(),
          head: String.t() | nil,
          scope: [String.t()],
          mutants: [Gatehouse.Mutation.Mutant.t()]
        }

  @doc "The run of `mutants` under `root`, as a recorder receives it."
  @spec new(Path.t(), [Gatehouse.Mutation.Mutant.t()], keyword()) :: t()
  def new(root, mutants, opts),
    do: %__MODULE__{root: root, head: head(root), scope: scope(opts), mutants: mutants}

  def write(path, root, mutants, opts) do
    File.mkdir_p!(Path.dirname(path))
    report = build(root, mutants, opts)
    File.write!(path, JSON.encode!(report))
    if opts[:require_score], do: require_score!(path, report), else: :ok
  end

  @doc false
  def require_score!(path, report) do
    with {:ok, bytes} <- File.read(path),
         {:ok, ^report} <- JSON.decode(bytes) do
      unless Enum.any?(report["modules"], fn {_, row} -> is_number(row["score"]) end),
        do: Mix.raise("mutation: nonempty plan has no score in #{path}")

      :ok
    else
      _ -> Mix.raise("mutation: missing or inconsistent report at #{path}")
    end
  end

  def build(root, mutants, opts) do
    %{
      "generated_at" => DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601(),
      "head" => head(root),
      "scope" => scope(opts),
      "modules" =>
        mutants
        |> Enum.group_by(&inspect(&1.module))
        |> Map.new(fn {module, group} -> {module, row(group)} end)
    }
  end

  @doc "`killed + timeout` over `killed + timeout + survived + uncovered`; `nil` when nothing scored."
  def score(row) do
    caught = row["killed"] + row["timeout"]
    scored = caught + row["survived"] + row["uncovered"]
    if scored == 0, do: nil, else: caught / scored
  end

  defp row(mutants) do
    counts =
      Map.new(@outcomes, fn o -> {Atom.to_string(o), Enum.count(mutants, &(&1.outcome == o))} end)

    Map.put(counts, "score", score(counts))
  end

  defp scope(opts) do
    opts
    |> Keyword.take([:base, :module, :file, :function])
    |> Enum.map(fn {k, v} -> "#{k}=#{if is_atom(v), do: inspect(v), else: v}" end)
  end

  defp head(root) do
    case System.cmd("git", ["rev-parse", "HEAD"], cd: root, stderr_to_stdout: true) do
      {sha, 0} -> String.trim(sha)
      _ -> nil
    end
  end
end
