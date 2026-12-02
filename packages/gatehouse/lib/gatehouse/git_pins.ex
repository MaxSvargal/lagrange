defmodule Gatehouse.GitPins do
  @moduledoc """
  Each git-pinned dependency's locked ref sits on a branch its pin row names
  (`platform/FR-109`). A row is `<dependency><TAB><branch>`; a branch other
  than the dependency's default branch is debt, so the row ends in
  `# owner: <handle or change> until: <date>` (`Gatehouse.Bookkeeping`). The
  remote is fetched into a cache under `_build/git_pins/`.
  """

  alias Gatehouse.Bookkeeping

  @type report :: %{failing: [String.t()], debt: [String.t()]}

  @doc "The gate step: raises with the failing pins, reports the debt rows."
  @spec run(Path.t(), Path.t()) :: :ok | {:warned, String.t()}
  def run(root, table) do
    case check(root, table) do
      %{failing: [], debt: debt} ->
        Mix.shell().info("git_pins: every git pin sits on its named branch")
        Gatehouse.Gates.reported(debt)

      %{failing: failing} ->
        Mix.raise("git_pins:\n" <> Enum.map_join(failing, "\n", &("  " <> &1)))
    end
  end

  @doc "The findings for every git dependency in `root`'s `mix.lock` against the rows of `table`."
  @spec check(Path.t(), Path.t(), Date.t()) :: report()
  def check(root, table, today \\ Date.utc_today()) do
    rows = rows(Path.join(root, table))
    cache = Path.join(root, "_build/git_pins")

    root
    |> Path.join("mix.lock")
    |> Mix.Dep.Lock.read()
    |> Enum.flat_map(fn
      {dep, {:git, url, ref, _opts}} -> [{to_string(dep), url, ref}]
      _ -> []
    end)
    |> Enum.sort()
    |> Enum.map(fn {dep, url, ref} ->
      pin(dep, url, ref, Map.get(rows, dep), Path.join(cache, dep <> ".git"), today)
    end)
    |> Enum.reduce(%{failing: [], debt: []}, fn
      {:fail, line}, acc -> %{acc | failing: acc.failing ++ [line]}
      {:debt, line}, acc -> %{acc | debt: acc.debt ++ [line]}
      :ok, acc -> acc
    end)
  end

  defp rows(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            not blank_or_comment?(line),
            row <- [Bookkeeping.row(:register, line)],
            [dep, branch | _] <- [String.split(row.key, "\t")],
            into: %{},
            do: {dep, %{branch: branch, owner: row.owner, until: row.until}}

      {:error, _} ->
        %{}
    end
  end

  defp blank_or_comment?(line), do: String.trim(line) == "" or String.starts_with?(line, "#")

  defp pin(dep, _url, ref, nil, _cache, _today),
    do: {:fail, "#{dep}: #{short(ref)} has no pin row: add `#{dep}<TAB><branch>`"}

  defp pin(dep, url, ref, row, cache, today) do
    with :ok <- fetch(cache, url),
         {:ok, default} <- default_branch(cache, url) do
      holders = branches(cache, ref)

      cond do
        row.branch not in holders ->
          {:fail,
           "#{dep}: #{short(ref)} sits on no branch the row names (#{row.branch}); held by: #{held(holders)}"}

        row.branch == default ->
          :ok

        true ->
          debt(dep, "#{short(ref)} sits on #{row.branch}, not #{default}", row, today)
      end
    else
      {:fail, why} -> {:fail, "#{dep}: #{why}"}
    end
  end

  defp debt(dep, what, row, today) do
    case row.until && Date.from_iso8601(row.until) do
      {:ok, until} when is_binary(row.owner) ->
        if Date.before?(until, today),
          do: {:fail, "#{dep}: #{what}; the debt of #{row.owner} ended on #{row.until}"},
          else: {:debt, "#{dep}: #{what}, debt of #{row.owner} until #{row.until}"}

      _ ->
        {:fail,
         "#{dep}: #{what}; the row names no owner and end date: end it with `# owner: <handle or change> until: <date>`"}
    end
  end

  defp fetch(cache, url) do
    unless File.dir?(cache), do: git(File.cwd!(), ["init", "-q", "--bare", cache])

    case git(cache, [
           "fetch",
           "-q",
           "--prune",
           "--prune-tags",
           "--filter=tree:0",
           url,
           "+refs/heads/*:refs/remotes/origin/*",
           "+refs/tags/*:refs/tags/*"
         ]) do
      {_, 0} -> :ok
      {out, _} -> {:fail, "cannot fetch #{url}: #{String.trim(out)}"}
    end
  end

  defp default_branch(cache, url) do
    case git(cache, ["ls-remote", "--symref", url, "HEAD"]) do
      {out, 0} ->
        case Regex.run(~r{^ref: refs/heads/(\S+)\s+HEAD}m, out) do
          [_, branch] -> {:ok, branch}
          nil -> {:fail, "#{url} names no default branch"}
        end

      {out, _} ->
        {:fail, "cannot read #{url}: #{String.trim(out)}"}
    end
  end

  defp branches(cache, ref) do
    case git(cache, ["branch", "-r", "--contains", ref, "--format=%(refname:short)"]) do
      {out, 0} -> for line <- String.split(out, "\n", trim: true), do: strip_remote(line)
      _ -> []
    end
  end

  defp strip_remote("origin/" <> branch), do: branch
  defp strip_remote(branch), do: branch

  defp held([]), do: "no branch"
  defp held(branches), do: Enum.join(branches, ", ")

  defp short(ref), do: String.slice(ref, 0, 8)

  defp git(dir, args), do: System.cmd("git", args, cd: dir, stderr_to_stdout: true)
end
