defmodule Gatehouse.Handback.Host do
  @moduledoc """
  The heavy tiers of a hand-back on the loop host (`testing/FR-1211`). For
  the lane's head on its branch it checks that the host's mirror, the
  `remote:` of `handback:`, holds the commit, starts `lagrange-prepush
  BRANCH SHA` on the host over ssh, blocks on `lagrange-prepush --wait
  SHORTSHA` until the host writes its exit file, and imports the pass with
  `Gatehouse.PassImport` (`testing/FR-1111`). When the host's derive phase
  left a records patch beside the log the wait names (`coding-loop/FR-389`),
  the patch is fetched and the import commits it on the lane as the records
  commit whose tree the host proved.

  An unreachable host, a refused start, a mirror without the commit or a
  pass that does not import is `{:pending, reason, commands}`, with the
  commands that finish the run later; a prepush that ends red on the host
  is `{:failed, finding, output}`.
  """

  alias Gatehouse.PassImport

  # ssh's own exit status when it cannot connect or the connection drops.
  @unreachable 255

  @type host :: %{host: String.t(), path: String.t(), remote: String.t()}
  @type outcome ::
          :ok | {:pending, String.t(), [String.t()]} | {:failed, String.t(), String.t()}

  @doc """
  Runs the heavy tiers of `sha`, the head of the lane at `root`, on `host`.
  `host_cmd:` replaces `System.cmd/3` for every command it runs, a
  `(command, args -> {output, status})`.
  """
  @spec run(Path.t(), String.t(), host, keyword()) :: outcome
  def run(root, sha, host, opts \\ []) do
    cmd = Keyword.get(opts, :host_cmd, &cmd/2)

    case branch(root) do
      nil -> {:pending, "the lane is on no branch", commands(host, "BRANCH", sha)}
      branch -> heavy(cmd, root, sha, branch, host)
    end
  end

  defp heavy(cmd, root, sha, branch, host) do
    with :ok <- mirrored(cmd, root, host.remote, branch, sha),
         :ok <- start(cmd, host.host, branch, sha),
         {:ok, waited} <- wait(cmd, host.host, sha) do
      import_pass(cmd, root, host, sha, records_path(waited))
    end
    |> case do
      :ok -> :ok
      {:pending, reason} -> {:pending, reason, commands(host, branch, sha)}
      {:push, reason} -> {:pending, reason, push(host, branch) ++ commands(host, branch, sha)}
      {:failed, finding, out} -> {:failed, finding, out}
    end
  end

  defp commands(host, branch, sha) do
    [
      "ssh #{host.host} #{start_line(branch, sha)}",
      "ssh #{host.host} #{wait_line(sha)}",
      "mix gatehouse.passed.import prepush #{sha} --from #{host.host}:#{host.path}"
    ]
  end

  defp push(host, branch), do: ["git push #{host.remote} #{branch}"]

  defp branch(root) do
    case System.cmd("git", ["symbolic-ref", "-q", "--short", "HEAD"], cd: root) do
      {name, 0} -> String.trim(name)
      _detached -> nil
    end
  end

  defp mirrored(cmd, root, remote, branch, sha) do
    case cmd.("git", ["-C", root, "ls-remote", remote, "refs/heads/" <> branch]) do
      {out, 0} ->
        if String.starts_with?(out, sha <> "\t"),
          do: :ok,
          else: {:push, "the mirror #{remote} does not hold #{sha} on #{branch}"}

      {out, _status} ->
        {:pending, "could not read the mirror #{remote}: #{first_line(out)}"}
    end
  end

  defp start(cmd, host, branch, sha) do
    case ssh(cmd, host, start_line(branch, sha)) do
      {_out, 0} -> :ok
      {out, _status} -> {:pending, "#{host} did not start the prepush: #{first_line(out)}"}
    end
  end

  defp wait(cmd, host, sha) do
    case ssh(cmd, host, wait_line(sha)) do
      {out, 0} ->
        {:ok, out}

      {out, @unreachable} ->
        {:pending, "lost #{host} while waiting on the prepush: #{first_line(out)}"}

      {out, status} ->
        {:failed, "the prepush of #{short(sha)} on #{host} exited #{status}", out}
    end
  end

  defp import_pass(cmd, root, host, sha, records) do
    runner = reader(cmd)

    remote = %{target: host.host, path: host.path}

    with {:ok, patch} <- fetch_records(cmd, host.host, records) do
      try do
        case PassImport.import_pass("prepush", sha, remote, root, runner: runner, patch: patch) do
          {:ok, line} ->
            if patch, do: Mix.shell().info("hand-back: " <> line)
            :ok

          {:error, message} ->
            {:pending, "the host's pass did not import: #{message}"}
        end
      after
        if patch, do: File.rm(patch)
      end
    end
  end

  @doc """
  The `Gatehouse.PassImport` runner that reads a file on the host with
  `ssh TARGET cat -- PATH` through `cmd`, the `host_cmd` of `run/4`
  (`coding-loop/FR-649` reuses it).
  """
  @spec reader((String.t(), [String.t()] -> {String.t(), integer()})) ::
          (String.t(), String.t() -> {:ok, String.t()} | {:error, String.t()})
  def reader(cmd \\ &cmd/2) do
    fn target, path ->
      case ssh(cmd, target, "cat -- " <> shell_word(path)) do
        {out, 0} -> {:ok, out}
        {out, status} -> {:error, "ssh exited #{status}: #{first_line(out)}"}
      end
    end
  end

  @doc """
  The records patch beside the log a passed wait names
  (`prepush S passed; log STEM.log` gives `STEM.records.patch`), or nil.
  """
  @spec records_path(String.t()) :: String.t() | nil
  def records_path(waited) do
    case Regex.run(~r/^prepush \S+ passed; log (\S+)\.log$/m, waited) do
      [_, stem] -> stem <> ".records.patch"
      nil -> nil
    end
  end

  @doc """
  Copies the records patch `path` from `host` through `cmd` to a temporary
  file: `{:ok, file}`, `{:ok, nil}` when there is none, else
  `{:pending, reason}`. The caller removes the file.
  """
  @spec fetch_records(
          (String.t(), [String.t()] -> {String.t(), integer()}),
          String.t(),
          String.t() | nil
        ) ::
          {:ok, Path.t() | nil} | {:pending, String.t()}
  def fetch_records(_cmd, _host, nil), do: {:ok, nil}

  def fetch_records(cmd, host, path) do
    word = shell_word(path)

    case ssh(cmd, host, "if test -e #{word}; then cat -- #{word}; fi") do
      {"", 0} ->
        {:ok, nil}

      {text, 0} ->
        file =
          Path.join(
            System.tmp_dir!(),
            "gatehouse-handback-#{System.unique_integer([:positive])}.records.patch"
          )

        File.write!(file, text)
        {:ok, file}

      {out, status} ->
        {:pending, "could not read #{path} on #{host}: ssh exited #{status}: #{first_line(out)}"}
    end
  end

  defp ssh(cmd, host, line), do: cmd.("ssh", ["-o", "BatchMode=yes", host, line])

  defp start_line(branch, sha), do: "lagrange-prepush #{shell_word(branch)} #{sha}"
  defp wait_line(sha), do: "lagrange-prepush --wait #{short(sha)}"

  defp short(sha), do: String.slice(sha, 0, 8)

  defp shell_word(word) do
    if word =~ ~r/\A[A-Za-z0-9._\/@:=+-]+\z/,
      do: word,
      else: "'" <> String.replace(word, "'", "'\\''") <> "'"
  end

  defp first_line(out) do
    out |> String.split("\n", trim: true) |> List.first("no output") |> String.trim()
  end

  defp cmd(command, args) do
    System.cmd(command, args, stderr_to_stdout: true)
  rescue
    error in ErlangError -> {Exception.message(error), @unreachable}
  end
end
