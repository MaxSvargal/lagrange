defmodule Gatehouse.OpenSpec.PromotedPointers do
  @moduledoc """
  Archived `# promoted-to:` pointers whose target is gone, and their repair
  through git's recorded renames (`testing/FR-023`).
  """

  @marker "# promoted-to:"

  @doc "The glob of archived scenario tests under an OpenSpec `dir`."
  def pattern(dir), do: Path.join(dir, "changes/archive/*/contract/*_test.exs")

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

  @type pointer :: %{file: String.t(), target: String.t()}

  @doc "Each archived pointer under `root` whose target does not exist."
  @spec stale(Path.t(), String.t() | nil) :: [pointer()]
  def stale(root, dir \\ nil) do
    dir = dir || Gatehouse.OpenSpec.settings(root)[:root]

    for file <- root |> Path.join(pattern(dir)) |> Path.wildcard() |> Enum.sort(),
        target = target(file),
        target != nil,
        not File.exists?(Path.join(root, target)),
        do: %{file: Path.relative_to(file, root), target: target}
  end

  @doc """
  Rewrites each stale pointer to its target's latest name in git's renames,
  and returns the pointers it rewrote. A target with no recorded rename, or
  whose last name is gone too, is left as it is.
  """
  @spec fix(Path.t(), String.t() | nil) :: [%{file: String.t(), from: String.t(), to: String.t()}]
  def fix(root, dir \\ nil) do
    case stale(root, dir) do
      [] ->
        []

      pointers ->
        renames = renames(root)

        for %{file: file, target: target} <- pointers,
            to = follow(renames, target, MapSet.new([target])),
            to != target,
            File.exists?(Path.join(root, to)) do
          rewrite(Path.join(root, file), to)
          %{file: file, from: target, to: to}
        end
    end
  end

  @doc "The path an archived contract test's first line promotes it to, or `nil`."
  @spec target(Path.t()) :: String.t() | nil
  def target(path) do
    case path |> File.read!() |> String.split("\n", parts: 2) |> hd() do
      @marker <> target -> String.trim(target)
      _no_marker -> nil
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

  defp rewrite(file, to) do
    [_first | rest] = file |> File.read!() |> String.split("\n")
    File.write!(file, Enum.join(["#{@marker} #{to}" | rest], "\n"))
  end
end
