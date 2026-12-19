defmodule Gatehouse.PassImport do
  @moduledoc """
  Copies a gate's recorded pass for a commit from another checkout into
  this one's `_build/<gate>.passed` (`testing/FR-1111`), so a pass proven on
  a loop host lets the push hook accept the same commit.

  The remote ledger is read with `ssh <target> cat <path>`; `runner:` replaces
  that call with a `(target, path -> {:ok, text} | {:error, message})`.

  `patch:` names the records patch a host prepush wrote beside its pass
  (`coding-loop/FR-389`): the pass is of SHA with the patch applied. The
  patch may touch only rehearsal records and the bookkeeping files of
  `Gatehouse.Bookkeeping`; it is checked before anything is written, then
  committed alone on SHA as `Derive gate records for <short>` with a
  `Records-For: <sha>` trailer, and the pass is imported for that commit.
  """

  alias Gatehouse.{Bookkeeping, Gates}

  @records [
    ~r{\Aopenspec/changes/[^/]+/rehearsal\.txt\z},
    ~r{\Aopenspec/changes/archive/[^/]+/rehearsal\.txt\z}
  ]

  @type remote :: %{target: String.t(), path: String.t()}

  @doc "Splits `<ssh-target>:<checkout-path>` at its first colon."
  @spec parse_remote(String.t()) :: {:ok, remote} | :error
  def parse_remote(spec) do
    case String.split(spec, ":", parts: 2) do
      [target, path] when target != "" and path != "" ->
        if String.starts_with?(target, "-"),
          do: :error,
          else: {:ok, %{target: target, path: path}}

      _ ->
        :error
    end
  end

  @doc """
  Records the remote pass of `gate` for `commit` locally when the remote row's
  tree equals `commit^{tree}` (`testing/FR-1233`); a checkout elsewhere is not
  read, one at `commit` must be clean there (`testing/FR-1111`).
  """
  @spec import_pass(String.t(), String.t(), remote, Path.t(), keyword()) ::
          {:ok, String.t()} | {:error, String.t()}
  def import_pass(gate, commit, remote, root, opts \\ []) do
    case Keyword.get(opts, :patch) do
      nil -> import_plain(gate, commit, remote, root, opts)
      patch -> import_patched(gate, commit, remote, root, patch, opts)
    end
  end

  defp import_patched(gate, commit, remote, root, patch, opts) do
    runner = Keyword.get(opts, :runner, &ssh_cat/2)

    with :ok <- check_gate(gate),
         {:ok, sha, _tree} <- local_commit(commit, root),
         {:ok, text} <- read_patch(patch),
         :ok <- check_paths(text, root),
         :ok <- check_at(root, sha, commit),
         {:ok, proved} <- patched_tree(root, sha, patch),
         {:ok, ledger} <- read_remote(runner, remote, gate),
         :ok <- check_row(ledger, gate, sha, proved, remote),
         {:ok, new} <- commit_records(root, sha, patch, proved) do
      record(gate, new, proved, remote, root)

      {:ok,
       "#{gate}: committed the records of #{sha} as #{new} and recorded its pass proven on #{remote.target}"}
    end
  end

  defp import_plain(gate, commit, remote, root, opts) do
    runner = Keyword.get(opts, :runner, &ssh_cat/2)

    with :ok <- check_gate(gate),
         {:ok, sha, tree} <- local_commit(commit, root),
         :ok <- check_clean(root, sha, commit),
         {:ok, text} <- read_remote(runner, remote, gate),
         :ok <- check_row(text, gate, sha, tree, remote) do
      record(gate, sha, tree, remote, root)
      {:ok, "#{gate}: recorded the pass of #{sha} proven on #{remote.target}"}
    end
  end

  @doc """
  The other worktree of `root`'s repository whose `_build/<gate>.passed` holds
  a row for `commit` with `commit`'s tree here, when this checkout is clean at
  it (`testing/FR-1411`). The error names a sibling row of another tree, or is
  `nil` when no sibling records `commit`.
  """
  @spec sibling(String.t(), String.t(), Path.t()) :: {:ok, Path.t()} | {:error, String.t() | nil}
  def sibling(gate, commit, root) do
    with {:ok, sha, tree} <- local_commit(commit, root),
         :ok <- check_clean(root, sha, commit),
         {:ok, own, rel} <- toplevel(root) do
      checked =
        for path <- worktrees(own),
            path != own,
            {:ok, text} <- [File.read(Gates.ledger(gate, Path.join(path, rel)))],
            do: {path, check_row(text, gate, sha, tree, %{target: path})}

      case Enum.find(checked, &match?({_path, :ok}, &1)) do
        {path, :ok} ->
          {:ok, path}

        nil ->
          {:error,
           Enum.find_value(checked, fn
             {_path, {:error, message}} -> if message =~ "another tree", do: message
           end)}
      end
    else
      {:error, _message} -> {:error, nil}
    end
  end

  defp toplevel(root) do
    case System.cmd("git", ["rev-parse", "--show-toplevel"], cd: root, stderr_to_stdout: true) do
      {top, 0} ->
        top = String.trim(top)
        {:ok, top, Path.relative_to(real(root), real(top))}

      _not_a_repo ->
        {:error, nil}
    end
  end

  defp real(path) do
    case System.cmd("pwd", ["-P"], cd: path) do
      {dir, 0} -> String.trim(dir)
      _gone -> Path.expand(path)
    end
  end

  defp worktrees(top) do
    case System.cmd("git", ["worktree", "list", "--porcelain"], cd: top, stderr_to_stdout: true) do
      {out, 0} -> for "worktree " <> path <- String.split(out, "\n"), do: path
      _none -> []
    end
  end

  defp record(gate, sha, tree, remote, root) do
    line = "#{gate}\t#{sha}\t#{tree}\tfrom:#{remote.target}\n"
    File.mkdir_p!(Path.dirname(Gates.ledger(gate, root)))
    File.write!(Gates.ledger(gate, root), line, [:append])
  end

  defp read_patch(patch) do
    case File.read(patch) do
      {:ok, text} -> {:ok, text}
      {:error, reason} -> {:error, "could not read the records patch #{patch}: #{reason}"}
    end
  end

  # Every path the patch names, both sides of each `diff --git` header, is a record
  # (`coding-loop/FR-389`).
  defp check_paths(text, root) do
    settings = Bookkeeping.settings(root)

    paths =
      for [_, a, b] <- Regex.scan(~r{^diff --git a/(\S+) b/(\S+)$}m, text),
          path <- [a, b],
          uniq: true,
          do: path

    case Enum.reject(paths, &record?(&1, settings)) do
      [] when paths == [] ->
        {:error, "the records patch names no file"}

      [] ->
        :ok

      outside ->
        {:error,
         "the records patch touches #{Enum.join(outside, ", ")}, which is no rehearsal record, " <>
           "baseline or ceiling: nothing was committed or imported"}
    end
  end

  defp record?(path, settings),
    do: Enum.any?(@records, &Regex.match?(&1, path)) or Bookkeeping.kind(path, settings) != nil

  defp check_at(root, sha, commit) do
    if Gates.clean_head(root) == sha,
      do: :ok,
      else:
        {:error,
         "this checkout is not clean at #{commit}: check it out with no tracked change, then import again"}
  end

  defp patched_tree(root, sha, patch) do
    index =
      Path.join(System.tmp_dir!(), "gatehouse-records-#{System.unique_integer([:positive])}")

    env = [{"GIT_INDEX_FILE", index}]

    try do
      with {:ok, _} <- git(root, ["read-tree", sha], env),
           {:ok, _} <- git(root, ["apply", "--cached", "--binary", Path.expand(patch)], env),
           {:ok, tree} <- git(root, ["write-tree"], env) do
        {:ok, tree}
      else
        {:error, out} -> {:error, "the records patch does not apply on #{sha}: #{out}"}
      end
    after
      File.rm(index)
    end
  end

  defp commit_records(root, sha, patch, proved) do
    message = "Derive gate records for #{String.slice(sha, 0, 9)}\n\nRecords-For: #{sha}\n"

    with {:ok, _} <- git(root, ["apply", "--index", "--binary", Path.expand(patch)]),
         {:ok, _} <- git(root, ["commit", "-q", "-m", message]),
         {:ok, new} <- git(root, ["rev-parse", "HEAD"]),
         {:ok, ^proved} <- git(root, ["rev-parse", "HEAD^{tree}"]) do
      {:ok, new}
    else
      {:ok, other} -> {:error, "the records commit has tree #{other}, not the proved #{proved}"}
      {:error, out} -> {:error, "could not commit the records patch: #{out}"}
    end
  end

  defp git(root, args, env \\ []) do
    case System.cmd("git", args, cd: root, env: env, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, String.trim(out)}
    end
  end

  defp check_gate(gate) do
    if gate =~ ~r/\A[a-z][a-z0-9_]*\z/,
      do: :ok,
      else: {:error, "#{inspect(gate)} is not a gate name"}
  end

  defp local_commit(commit, root) do
    with {sha, 0} <-
           System.cmd("git", ["rev-parse", "--verify", "-q", commit <> "^{commit}"],
             cd: root,
             stderr_to_stdout: true
           ),
         {tree, 0} <- System.cmd("git", ["rev-parse", String.trim(sha) <> "^{tree}"], cd: root) do
      {:ok, String.trim(sha), String.trim(tree)}
    else
      _ -> {:error, "#{commit} is not a commit in this checkout"}
    end
  end

  defp check_clean(root, sha, commit) do
    {head, _} = System.cmd("git", ["rev-parse", "--verify", "-q", "HEAD"], cd: root)

    if String.trim(head) != sha or Gates.clean_head(root) == sha,
      do: :ok,
      else:
        {:error,
         "this checkout is not clean at #{commit}: check it out with no tracked change, then import again"}
  end

  defp read_remote(runner, remote, gate) do
    path = Path.join(remote.path, "_build/#{gate}.passed")

    case runner.(remote.target, path) do
      {:ok, text} -> {:ok, text}
      {:error, message} -> {:error, "could not read #{path} on #{remote.target}: #{message}"}
    end
  end

  defp check_row(text, gate, sha, tree, remote) do
    entries =
      for line <- String.split(text, "\n", trim: true),
          [^gate, commit, recorded | _] <- [String.split(line, "\t", parts: 4)],
          do: {commit, recorded}

    rows = for {^sha, recorded} <- entries, do: recorded

    cond do
      Enum.any?(entries, fn {_, recorded} -> recorded == tree end) ->
        :ok

      rows == [] ->
        {:error, "#{remote.target} records no #{gate} pass for #{sha}"}

      true ->
        {:error,
         "#{remote.target} recorded #{sha} with another tree (#{Enum.join(Enum.uniq(rows), ", ")}) " <>
           "than its tree here, #{tree}; run `mix #{gate}` here"}
    end
  end

  defp ssh_cat(target, path) do
    cmd = "cat -- '" <> String.replace(path, "'", "'\\''") <> "'"

    case System.cmd("ssh", ["-o", "BatchMode=yes", target, cmd], stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {out, status} -> {:error, "ssh exited #{status}: #{String.trim(out)}"}
    end
  rescue
    e in ErlangError -> {:error, Exception.message(e)}
  end
end
