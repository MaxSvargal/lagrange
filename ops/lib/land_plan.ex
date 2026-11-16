defmodule Ops.Land.Plan do
  @moduledoc """
  The conflict forecast and batch packing of a landing (`coding-loop/FR-357`).
  `git merge-tree --write-tree` tests each lane against the base and each
  pair of lanes under the base's `.gitattributes`, writing no ref and no work
  tree. A lane that conflicts with the base leaves every batch. Each other
  lane joins, in the order given, the first batch where it conflicts with no
  member and shares with none a path that has no merge driver; else it opens
  a new batch.
  """

  @type lane :: %{branch: String.t(), paths: [String.t()]}
  @type t :: %{
          base: String.t(),
          lanes: [lane()],
          batches: [[String.t()]],
          conflicts: [{String.t(), String.t(), [String.t()]}],
          refused: [{String.t(), [String.t()]}]
        }

  @doc """
  Fetches `origin` in checkout `root` and plans `branches` over the fetched
  `origin/main`. Options: `:env` (the environment of every git step).
  """
  @spec run(Path.t(), [String.t()], keyword()) :: {:ok, t()} | {:error, String.t()}
  def run(root, branches, opts \\ []) do
    fetch = ["fetch", "--prune", "origin", "+refs/heads/*:refs/remotes/origin/*"]

    with {_, 0} <- git(root, fetch, opts[:env] || []),
         [] <-
           Enum.reject(
             branches,
             &match?({_, 0}, git(root, ["rev-parse", "--verify", "-q", &1 <> "^{commit}"]))
           ) do
      {:ok, make(root, branches)}
    else
      {out, _status} -> {:error, "fetch origin failed in #{root}:\n" <> String.trim(out)}
      missing -> {:error, "no such branch: #{Enum.join(missing, ", ")}; nothing created"}
    end
  end

  @doc "The plan of `branches` over `base` (default `origin/main`) in the repository at `root`."
  @spec make(Path.t(), [String.t()], String.t()) :: t()
  def make(root, branches, base \\ "origin/main") do
    lanes = Enum.map(branches, &%{branch: &1, paths: paths(root, base, &1)})
    drivers = drivers(root, base, Enum.flat_map(lanes, & &1.paths))

    refused =
      for %{branch: branch} <- lanes,
          paths = conflicts(root, base, base, branch),
          paths != [],
          do: {branch, paths}

    kept = Enum.reject(lanes, fn lane -> List.keymember?(refused, lane.branch, 0) end)

    conflicts =
      for {a, i} <- Enum.with_index(kept),
          b <- Enum.drop(kept, i + 1),
          paths = conflicts(root, base, a.branch, b.branch),
          paths != [],
          do: {a.branch, b.branch, paths}

    %{
      base: base,
      lanes: lanes,
      batches: pack(kept, conflicts, drivers),
      conflicts: conflicts,
      refused: refused
    }
  end

  @doc "The plan as text: the batches, each lane's paths, each conflict, each shared path and each refused lane with its fix."
  @spec format(t(), Path.t()) :: String.t()
  def format(plan, root) do
    batches =
      for {lanes, n} <- Enum.with_index(plan.batches, 1),
          do: "batch #{n}: #{Enum.join(lanes, " ")}"

    lanes =
      for %{branch: branch, paths: paths} <- plan.lanes,
          do: Enum.join(["#{branch}:" | Enum.map(paths, &("  " <> &1))], "\n")

    conflicts =
      for {a, b, paths} <- plan.conflicts,
          do: "conflict: #{a} with #{b} in #{Enum.join(paths, ", ")}"

    shared =
      for {a, i} <- Enum.with_index(plan.lanes),
          b <- Enum.drop(plan.lanes, i + 1),
          paths = a.paths -- (a.paths -- b.paths),
          paths != [],
          do: "shared: #{a.branch} and #{b.branch} edit #{Enum.join(paths, ", ")}"

    refused =
      for {branch, paths} <- plan.refused do
        "refused: #{branch} conflicts with #{plan.base} in #{Enum.join(paths, ", ")}\n" <>
          "  fix: #{merge_fix(root, branch, plan.base)}, resolve, commit, then land it again"
      end

    Enum.join(batches ++ lanes ++ conflicts ++ shared ++ refused, "\n")
  end

  defp merge_fix(root, branch, base) do
    case worktree(root, branch) do
      nil -> "in a worktree on #{branch}, `git merge --no-edit #{base}`"
      dir -> "`git -C #{dir} merge --no-edit #{base}`"
    end
  end

  defp pack(lanes, conflicts, drivers) do
    lanes
    |> Enum.reduce([], fn lane, batches ->
      fits? = fn batch -> Enum.all?(batch, &apart?(lane, &1, conflicts, drivers)) end

      case Enum.find_index(batches, fits?) do
        nil -> batches ++ [[lane]]
        i -> List.update_at(batches, i, &(&1 ++ [lane]))
      end
    end)
    |> Enum.map(fn batch -> Enum.map(batch, & &1.branch) end)
  end

  defp apart?(lane, other, conflicts, drivers) do
    conflict? =
      Enum.any?(conflicts, fn {a, b, _} ->
        {a, b} in [{lane.branch, other.branch}, {other.branch, lane.branch}]
      end)

    not conflict? and
      Enum.all?(lane.paths -- (lane.paths -- other.paths), &MapSet.member?(drivers, &1))
  end

  defp paths(root, base, branch) do
    {out, 0} = git(root, ["diff", "--name-only", "#{base}...#{branch}"])
    String.split(out, "\n", trim: true)
  end

  defp drivers(_root, _base, []), do: MapSet.new()

  defp drivers(root, base, paths) do
    {out, 0} = git(root, ["check-attr", "--source=#{base}", "merge", "--" | Enum.uniq(paths)])

    for line <- String.split(out, "\n", trim: true),
        [path, "merge", value] <- [String.split(line, ": ")],
        value not in ~w(unspecified unset set text binary),
        into: MapSet.new(),
        do: path
  end

  defp conflicts(root, base, a, b) do
    args = [
      "--attr-source=#{base}",
      "merge-tree",
      "--write-tree",
      "--name-only",
      "--no-messages",
      a,
      b
    ]

    case git(root, args) do
      {_, 0} -> []
      {out, 1} -> out |> String.split("\n", trim: true) |> tl() |> Enum.uniq()
      {out, status} -> raise "git merge-tree #{a} #{b} exited #{status}: #{String.trim(out)}"
    end
  end

  defp worktree(root, branch) do
    {out, _} = git(root, ["worktree", "list", "--porcelain"])

    out
    |> String.split("\n\n", trim: true)
    |> Enum.find_value(fn block ->
      ["worktree " <> dir | lines] = String.split(block, "\n")
      if "branch refs/heads/#{branch}" in lines, do: dir
    end)
  end

  defp git(root, args, env \\ []),
    do: System.cmd("git", ["-C", root | args], env: env, stderr_to_stdout: true)
end
