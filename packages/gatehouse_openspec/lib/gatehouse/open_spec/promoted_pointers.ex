defmodule Gatehouse.OpenSpec.PromotedPointers do
  @moduledoc """
  The promotion ledger, `<root>/promoted.tsv`: one `change<TAB>test<TAB>live`
  row per archived contract test (`testing/FR-080`). Its rows whose live test
  is gone, and their repair through git's recorded renames (`testing/FR-023`).
  """
  @moduledoc tier: :public

  @type row :: %{change: String.t(), test: String.t(), live: String.t(), line: pos_integer()}

  @doc "The promotion ledger under an OpenSpec `dir`."
  def ledger(dir), do: Path.join(dir, "promoted.tsv")

  @doc """
  The ledger's rows under `root`, in file order, with `{:malformed, line}`
  for a line that is not three tab-separated columns. A missing ledger has
  no rows.
  """
  @spec read(Path.t(), String.t()) :: [row() | {:malformed, pos_integer()}]
  def read(root, dir) do
    case File.read(Path.join(root, ledger(dir))) do
      {:ok, body} ->
        for {text, line} <- body |> String.split("\n") |> Enum.with_index(1),
            text != "" and not String.starts_with?(text, "#") do
          case String.split(text, "\t") do
            [change, test, live] -> %{change: change, test: test, live: live, line: line}
            _ -> {:malformed, line}
          end
        end

      {:error, _} ->
        []
    end
  end

  @doc "Each ledger row under `root` whose live test does not exist."
  @spec stale(Path.t(), String.t() | nil) :: [row()]
  def stale(root, dir \\ nil) do
    dir = dir || Gatehouse.OpenSpec.settings(root)[:root]

    for %{} = row <- read(root, dir),
        not File.exists?(Path.join(root, row.live)),
        do: row
  end

  @doc """
  Rewrites each stale row's live path to its latest name in git's renames,
  and returns the rows it rewrote. A path with no recorded rename, or whose
  last name is gone too, is left as it is.
  """
  @spec fix(Path.t(), String.t() | nil) :: [
          %{change: String.t(), test: String.t(), from: String.t(), to: String.t()}
        ]
  def fix(root, dir \\ nil) do
    dir = dir || Gatehouse.OpenSpec.settings(root)[:root]

    case stale(root, dir) do
      [] ->
        []

      rows ->
        renames = renames(root)

        moved =
          for row <- rows,
              to = follow(renames, row.live, MapSet.new([row.live])),
              to != row.live,
              File.exists?(Path.join(root, to)),
              do: %{change: row.change, test: row.test, from: row.live, to: to, line: row.line}

        if moved != [], do: rewrite(Path.join(root, ledger(dir)), moved)
        Enum.map(moved, &Map.delete(&1, :line))
    end
  end

  defp follow(renames, path, seen) do
    case Map.fetch(renames, path) do
      {:ok, next} ->
        if MapSet.member?(seen, next),
          do: path,
          else: follow(renames, next, MapSet.put(seen, next))

      :error ->
        path
    end
  end

  defp renames(root) do
    {out, 0} =
      System.cmd("git", ~w(log --diff-filter=R --name-status -M --format=), cd: root)

    out
    |> String.split("\n", trim: true)
    |> Enum.reduce(%{}, fn line, acc ->
      case String.split(line, "\t") do
        ["R" <> _, from, to] -> Map.put_new(acc, from, to)
        _ -> acc
      end
    end)
  end

  defp rewrite(file, moved) do
    by_line = Map.new(moved, &{&1.line, &1})

    file
    |> File.read!()
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.map_join("\n", fn {text, line} ->
      case by_line do
        %{^line => row} -> Enum.join([row.change, row.test, row.to], "\t")
        _ -> text
      end
    end)
    |> then(&File.write!(file, &1))
  end
end
