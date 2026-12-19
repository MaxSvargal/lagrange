defmodule Lagrange.Loop.BaseRule do
  @moduledoc """
  The platform's answer to a base-conflict ask a tool already resolves
  (`coding-loop/FR-364`). Every conflicted path must qualify, or the rule
  answers nothing:

    * `git check-attr merge` names a driver for it, under the branch's
      `.gitattributes` and the base's (a base that brought the attribute
      is why the plain merge conflicted): `union`, or a driver git config
      defines;
    * it is a lock file (`mix.lock`, `package-lock.json`): the base's is
      taken and the refetch writes the branch's own entries back into it
      (`coding-loop/FR-1941`);
    * it is a `tasks.md` or `measurements.md`: both sides' lines are kept
      (`coding-loop/FR-1941`);
    * a writer regenerates it (`:writers`, path to shell command).

  The merge, the refetch and the commit gate run in a throwaway worktree;
  only a green gate fast-forwards the branch, so a failure leaves it as is.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Git

  @locks ~w(mix.lock package-lock.json)
  @both ~w(tasks.md measurements.md)
  @unset ~w(unspecified set unset)

  @typedoc "What `attempt/2` answers: the rule, each path's rule and the merge commit."
  @type answer :: %{rule: String.t(), rules: %{String.t() => String.t()}, merge: String.t()}

  @doc """
  Tries the rule on the conflicted `paths` of merging `base` into the
  branch checked out at the clean worktree `wt`. Options: `:gate` (a
  function of the merged tree's path, returning a check map with
  `:passed`, `:failing` and `:log`), `:refetch` (a function of that path:
  `:ok` or `{:error, reason}`) and `:writers`. `{:answered, answer}` with
  the branch on the merge commit, or `{:left, note}` naming why.
  """
  @spec attempt(Path.t(), String.t(), [String.t()], keyword()) ::
          {:answered, answer()} | {:left, String.t()}
  def attempt(wt, base, paths, opts) do
    attrs = attributes(wt, base)

    try do
      rules = Map.new(paths, &{&1, rule(wt, attrs, &1, opts[:writers] || %{})})

      case for({path, nil} <- rules, do: path) do
        [] -> merge(wt, base, attrs, rules, opts)
        uncovered -> {:left, "no rule covers " <> Enum.join(uncovered, ", ")}
      end
    after
      File.rm(attrs)
    end
  end

  # The base's `.gitattributes` as a file git reads beside the branch's own.
  defp attributes(wt, base) do
    file = Path.join(System.tmp_dir!(), "loop-rule-attrs-#{System.unique_integer([:positive])}")

    body =
      case Git.run(wt, ["show", base <> ":.gitattributes"]) do
        {:ok, text} -> text <> "\n"
        {:error, _} -> ""
      end

    File.write!(file, body)
    file
  end

  defp rule(wt, attrs, path, writers) do
    cond do
      driver = driver(wt, attrs, path) -> driver
      Path.basename(path) in @locks -> "lock"
      Path.basename(path) in @both -> "both"
      Map.has_key?(writers, path) -> "writer"
      true -> nil
    end
  end

  defp driver(wt, attrs, path) do
    with {:ok, out} <- Git.run(wt, attr(attrs) ++ ["check-attr", "merge", "--", path]),
         [_, value] <- Regex.run(~r/: merge: (\S+)$/, out),
         false <- value in @unset,
         true <- value == "union" or defined?(wt, value) do
      value
    else
      _ -> nil
    end
  end

  defp defined?(wt, driver),
    do: match?({:ok, _}, Git.run(wt, ["config", "merge.#{driver}.driver"]))

  defp attr(attrs), do: ["-c", "core.attributesFile=#{attrs}"]

  defp merge(wt, base, attrs, rules, opts) do
    tmp = Path.join(System.tmp_dir!(), "loop-rule-#{System.unique_integer([:positive])}")
    _ = Git.run(wt, ["worktree", "prune"])
    Git.run!(wt, ["worktree", "add", "-q", "--detach", tmp, "HEAD"])

    try do
      with :ok <- merged(tmp, base, attrs, rules, opts[:writers] || %{}),
           merge = Git.run!(tmp, ["rev-parse", "HEAD"]),
           :ok <- refetch(opts[:refetch], tmp, merge),
           merge = relocked(tmp, rules, merge),
           :ok <- gate(opts[:gate], tmp, merge, rules),
           {:ok, _} <- Git.run(wt, ["merge", "--ff-only", "-q", merge]) do
        {:answered, %{rule: name(rules), rules: rules, merge: merge}}
      else
        {:left, note} -> {:left, note}
        {:error, {_, out}} -> {:left, "the branch did not fast-forward to the rule merge: #{out}"}
      end
    after
      _ = Git.run(wt, ["worktree", "remove", "--force", tmp])
      File.rm_rf(tmp)
    end
  end

  defp merged(tmp, base, attrs, rules, writers) do
    case Git.run(tmp, attr(attrs) ++ ["merge", "-q", "--no-edit", base], env: Git.runner_env()) do
      {:ok, _} ->
        :ok

      {:error, _} ->
        for {path, "lock"} <- rules, conflicted?(tmp, path) do
          Git.run!(tmp, ["checkout", "--theirs", "--", path])
          Git.run!(tmp, ["add", "--", path])
        end

        for {path, "both"} <- rules, conflicted?(tmp, path), do: both(tmp, path)

        for {path, "writer"} <- rules do
          {_, _} =
            Lagrange.Loop.Spawn.cmd("sh", ["-c", writers[path]],
              deadline: 300_000,
              cd: tmp,
              stderr_to_stdout: true
            )

          Git.run!(tmp, ["add", "--", path])
        end

        case conflicted(tmp) do
          [] ->
            Git.run!(tmp, ["commit", "-q", "--no-edit"], env: Git.runner_env())
            :ok

          left ->
            {:left, "the rule merge left #{Enum.join(left, ", ")} conflicted"}
        end
    end
  end

  # Both sides' lines of a conflicted `path`, from the index's stages.
  # A side that deleted the path leaves its conflict.
  defp both(tmp, path) do
    out = Git.run!(tmp, ["checkout-index", "--stage=all", "--temp", "--", path])
    [stages | _] = String.split(out, "\t")
    files = for name <- String.split(stages, " "), do: if(name != ".", do: Path.join(tmp, name))

    with [base, ours, theirs] when is_binary(ours) and is_binary(theirs) <- files do
      empty = Path.join(tmp, ".loop-rule-empty")
      File.write!(empty, "")
      Git.run!(tmp, ["merge-file", "--union", ours, base || empty, theirs])
      File.cp!(ours, Path.join(tmp, path))
      Git.run!(tmp, ["add", "--", path])
      File.rm(empty)
    end

    for file <- files, file, do: File.rm(file)
  end

  # What the refetch wrote to a lock taken from the base goes into the merge commit.
  defp relocked(tmp, rules, merge) do
    locks = for {path, "lock"} <- rules, do: path

    with [_ | _] <- locks,
         {:ok, _} <- Git.run(tmp, ["add", "--" | locks]),
         {:error, _} <- Git.run(tmp, ["diff", "--cached", "--quiet"]) do
      Git.run!(tmp, ["commit", "-q", "--amend", "--no-edit"], env: Git.runner_env())
      Git.run!(tmp, ["rev-parse", "HEAD"])
    else
      _ -> merge
    end
  end

  defp conflicted(tmp),
    do:
      tmp
      |> Git.run!(["diff", "--name-only", "--diff-filter=U"])
      |> String.split("\n", trim: true)

  defp conflicted?(tmp, path), do: path in conflicted(tmp)

  defp refetch(nil, _tmp, _merge), do: :ok

  defp refetch(fun, tmp, merge) do
    case fun.(tmp) do
      :ok ->
        :ok

      {:error, reason} ->
        {:left,
         "the rule merge at #{short(merge)} could not refetch dependencies: #{inspect(reason)}"}
    end
  end

  defp gate(nil, _tmp, _merge, _rules), do: :ok

  defp gate(fun, tmp, merge, rules) do
    check = fun.(tmp)

    if check.passed do
      :ok
    else
      steps = check |> Map.get(:failing, []) |> Enum.map_join(", ", &to_string/1)
      log = if check[:log], do: " (log: #{check.log})", else: ""

      {:left,
       "rule #{name(rules)} merged the base at #{short(merge)} in a throwaway worktree; " <>
         "the gate failed in #{if steps == "", do: "an unnamed step", else: steps}#{log}; " <>
         "the branch is unchanged"}
    end
  end

  defp name(rules), do: rules |> Map.values() |> Enum.uniq() |> Enum.sort() |> Enum.join("+")

  defp short(sha), do: String.slice(sha, 0, 12)
end
