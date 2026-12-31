defmodule Gatehouse.Worktrees do
  @moduledoc """
  Which linked worktrees are finished (`testing/FR-1060`): the base holds
  their work and git sees them clean. The base is the remote-tracking ref
  of the base branch (its upstream, else `origin/<branch>`) when one exists,
  else the local branch. A slot of a loop's pool (a sibling file `POOL`) is never
  finished (`coding-loop/FR-12300`). `plan/1` judges each worktree of the
  repository around `root`; `remove/2` takes one away with `git worktree
  remove` and `git branch -d`, never `--force` and never `-D`. Untracked
  build output (`_build`, `deps`, `node_modules`) is not work
  (`testing/FR-12283`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Base, Config, WorktreeRemoval}

  @build ~w(_build deps node_modules)

  @type entry :: %{
          required(:path) => Path.t(),
          required(:branch) => String.t() | nil,
          required(:verdict) => :remove | {:keep, String.t()},
          optional(:build) => [String.t()]
        }

  @doc """
  The main checkout, the number of linked worktrees to judge and a stream
  that judges one when it is taken: the verdict to remove it or the reason to
  keep it. `order` narrows and orders the linked worktrees, each a
  `%{path:, branch:}`, before any is judged.
  """
  @spec plan(Path.t(), ([map()] -> [map()])) :: {entry(), non_neg_integer(), Enumerable.t()}
  def plan(root, order \\ & &1) do
    [main | linked] = listing(root)
    kept = %{path: main.path, branch: main.branch, verdict: {:keep, "the main checkout"}}

    case order.(linked) do
      [] ->
        {kept, 0, []}

      wanted ->
        facts = facts(root)
        {kept, length(wanted), Stream.map(wanted, &judge(root, facts, &1))}
    end
  end

  # One listing of the base and of the branches it holds serves every worktree.
  defp facts(root) do
    base = tracking(root, Base.ref(root))

    %{
      base: base,
      current: toplevel(root),
      first_parent: MapSet.new(lines!(root, ["rev-list", "--first-parent", base])),
      merged:
        MapSet.new(
          lines!(root, [
            "for-each-ref",
            "--format=%(objectname)",
            "--merged=" <> base,
            "refs/heads"
          ])
        )
    }
  end

  defp lines!(root, args) do
    {out, 0} = git(root, args)
    String.split(out, "\n", trim: true)
  end

  @doc "The main checkout's path of the repository of `root`."
  @spec main(Path.t()) :: Path.t()
  def main(root), do: root |> listing() |> hd() |> Map.fetch!(:path)

  @doc "The git directory the worktrees of the repository of `root` share."
  @spec common_dir(Path.t()) :: Path.t()
  def common_dir(root),
    do: root |> lines!(["rev-parse", "--path-format=absolute", "--git-common-dir"]) |> hd()

  @doc """
  Removes the worktree and its branch; `{:refused, message}` when git will
  not. Build output this account may not delete goes first, as the account
  that owns its directory (`landing/FR-007`, `testing/FR-12283`,
  `Gatehouse.WorktreeRemoval.unblock/3`); `removal` holds that function's
  options.
  """
  @spec remove(Path.t(), entry(), keyword()) ::
          {:ok, :branch_deleted | :branch_kept} | {:refused, String.t()}
  def remove(root, %{path: path, branch: branch} = entry, removal \\ []) do
    cfg = Keyword.merge(Application.get_env(:gatehouse, :worktree_removal, []), removal)
    build = Map.get(entry, :build, [])

    with :ok <- WorktreeRemoval.unblock(path, fn -> build ++ ignored(path) end, cfg),
         :ok <- drop_build(path, build),
         {_out, 0} <- git(root, ["worktree", "remove", path]) do
      {:ok, delete_branch(main(root), branch)}
    else
      {:error, files} ->
        {:refused, "files of other accounts: " <> Enum.map_join(files, ", ", &elem(&1, 0))}

      {out, _} ->
        {:refused, String.trim(out)}
    end
  end

  defp ignored(path) do
    case git(path, ~w(ls-files -z --others --ignored --exclude-standard --directory)) do
      {out, 0} -> String.split(out, <<0>>, trim: true)
      _ -> []
    end
  end

  # Git refuses a worktree with untracked files, build output included.
  defp drop_build(path, build) do
    Enum.each(build, &File.rm_rf(Path.join(path, &1)))
  end

  defp delete_branch(_main, nil), do: :branch_kept

  defp delete_branch(main, branch) do
    case git(main, ["branch", "-d", branch]) do
      {_out, 0} -> :branch_deleted
      {_out, _} -> :branch_kept
    end
  end

  defp listing(root) do
    {out, 0} = git(root, ["worktree", "list", "--porcelain"])

    for block <- String.split(out, "\n\n", trim: true) do
      lines = String.split(block, "\n", trim: true)
      field = fn key -> Enum.find_value(lines, &(String.starts_with?(&1, key) && &1)) end

      %{
        path: String.replace_prefix(field.("worktree "), "worktree ", ""),
        head: String.replace_prefix(field.("HEAD ") || "", "HEAD ", ""),
        branch: branch(field.("branch ")),
        locked: field.("locked") != nil,
        prunable: field.("prunable") != nil
      }
    end
  end

  defp branch("branch refs/heads/" <> branch), do: branch
  defp branch(_detached), do: nil

  defp tracking(root, base) do
    [base <> "@{upstream}", "refs/remotes/origin/" <> base]
    |> Enum.find_value(base, fn ref ->
      match?({_, 0}, git(root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"])) && ref
    end)
  end

  defp judge(root, facts, wt) do
    verdict =
      cond do
        wt.path == facts.current ->
          {:keep, "the current directory"}

        wt.locked ->
          {:keep, "locked"}

        File.exists?(Path.join(Path.dirname(wt.path), "POOL")) ->
          {:keep, "a slot of a loop's pool"}

        wt.prunable or not File.dir?(wt.path) ->
          {:keep, "its directory is gone"}

        true ->
          held_and_clean(root, facts, wt)
      end

    entry = %{path: wt.path, branch: wt.branch}

    case verdict do
      {:remove, build} -> Map.merge(entry, %{verdict: :remove, build: build})
      keep -> Map.put(entry, :verdict, keep)
    end
  end

  defp held_and_clean(root, facts, wt) do
    case held(root, facts, wt) do
      :held -> clean(wt.path)
      {:no_work, reason} -> {:keep, reason}
    end
  end

  # A detached head is in no branch listing, so git is asked about it alone.
  defp held(root, facts, %{head: head} = wt) do
    ancestor? =
      MapSet.member?(facts.merged, head) or
        (wt.branch == nil and
           elem(git(root, ["merge-base", "--is-ancestor", head, facts.base]), 1) == 0)

    cond do
      ancestor? and MapSet.member?(facts.first_parent, head) ->
        {:no_work, "no work of its own yet"}

      ancestor? ->
        :held

      cherried?(root, facts.base, head) ->
        :held

      true ->
        {:no_work, "not on the base"}
    end
  end

  defp cherried?(root, base, head) do
    case git(root, ["cherry", base, head]) do
      {out, 0} ->
        marks = out |> String.split("\n", trim: true) |> Enum.map(&String.first/1)
        "-" in marks and "+" not in marks

      _ ->
        false
    end
  end

  defp clean(path) do
    case git(path, ["status", "--porcelain"]) do
      {out, 0} ->
        {build, work} = out |> String.split("\n", trim: true) |> Enum.split_with(&build?/1)

        if work == [],
          do: {:remove, Enum.map(build, &file/1)},
          else: {:keep, "unclean: " <> Enum.map_join(work, ", ", &file/1)}

      {_out, _} ->
        {:keep, "unclean: git cannot read its status"}
    end
  end

  defp file(status_line), do: String.slice(status_line, 3..-1//1)

  defp build?("?? " <> path), do: Path.basename(path) in @build
  defp build?(_line), do: false

  defp toplevel(root) do
    case git(root, ["rev-parse", "--show-toplevel"]) do
      {out, 0} -> String.trim(out)
      _ -> root
    end
  end

  defp git(dir, args),
    do: System.cmd(Config.override(:git) || "git", args, cd: dir, stderr_to_stdout: true)
end
