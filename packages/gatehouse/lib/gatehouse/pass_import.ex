defmodule Gatehouse.PassImport do
  @moduledoc """
  Copies a gate's recorded pass for a commit from another checkout into
  this one's `_build/<gate>.passed` (`testing/FR-1111`), so a pass proven on
  a loop host lets the push hook accept the same commit.

  The remote ledger is read with `ssh <target> cat <path>`; `runner:` replaces
  that call with a `(target, path -> {:ok, text} | {:error, message})`.
  """

  alias Gatehouse.Gates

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
    runner = Keyword.get(opts, :runner, &ssh_cat/2)

    with :ok <- check_gate(gate),
         {:ok, sha, tree} <- local_commit(commit, root),
         :ok <- check_clean(root, sha, commit),
         {:ok, text} <- read_remote(runner, remote, gate),
         :ok <- check_row(text, gate, sha, tree, remote) do
      line = "#{gate}\t#{sha}\t#{tree}\tfrom:#{remote.target}\n"
      File.mkdir_p!(Path.dirname(Gates.ledger(gate, root)))
      File.write!(Gates.ledger(gate, root), line, [:append])
      {:ok, "#{gate}: recorded the pass of #{sha} proven on #{remote.target}"}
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
    rows =
      for line <- String.split(text, "\n", trim: true),
          [^gate, ^sha | rest] <- [String.split(line, "\t")],
          do: List.first(rest)

    cond do
      rows == [] ->
        {:error, "#{remote.target} records no #{gate} pass for #{sha}"}

      tree in rows ->
        :ok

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
