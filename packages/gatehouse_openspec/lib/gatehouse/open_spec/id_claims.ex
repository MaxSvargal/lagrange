defmodule Gatehouse.OpenSpec.IdClaims do
  @moduledoc """
  The ids claimed on the shared remote (`verification/FR-1158`): one ref,
  `refs/ids/<capability>/<FR-n>`, per id. A claim pushes a blob that names
  its claimant, without force, so a second claimant's push is rejected.
  Every function takes an optional ref `prefix` for other claims kept the
  same way, such as `refs/claims/` (`coding-loop/FR-241`).
  Every git call gives up after #{div(10_000, 1000)} s.
  """
  @moduledoc tier: :public

  @timeout 10_000
  @prefix "refs/ids/"

  @doc "The remote named by the `id_remote:` setting under `root`, or nil when the clone has none."
  @spec remote(Path.t()) :: String.t() | nil
  def remote(root) do
    name = Gatehouse.OpenSpec.settings(root)[:id_remote]

    if name &&
         match?(
           {_, 0},
           System.cmd("git", ["remote", "get-url", name], cd: root, stderr_to_stdout: true)
         ),
       do: name
  end

  @doc "The ids claimed on `remote`, as `{:ok, ids}`, or `:error` when it does not answer."
  @spec list(Path.t(), String.t(), String.t()) :: {:ok, [String.t()]} | :error
  def list(root, remote, prefix \\ @prefix) do
    case git(root, ["ls-remote", remote, prefix <> "*"]) do
      {:ok, out} ->
        ids =
          for line <- String.split(out, "\n", trim: true),
              [_sha, ref] <- [String.split(line, "\t")],
              String.starts_with?(ref, prefix),
              do: String.replace_prefix(ref, prefix, "")

        {:ok, ids}

      :error ->
        :error
    end
  end

  @doc """
  Claims `id` for `branch` on `remote`: `:ok`, `:taken` when a ref already
  holds it, or `:error` when the remote does not answer.
  """
  @spec claim(Path.t(), String.t(), String.t(), String.t(), String.t()) :: :ok | :taken | :error
  def claim(root, remote, id, branch, prefix \\ @prefix) do
    with {:ok, sha} <- blob(root, branch),
         {:ok, _} <- git(root, ["push", "-q", remote, "#{sha}:#{prefix}#{id}"]) do
      :ok
    else
      _ ->
        case list(root, remote, prefix) do
          {:ok, ids} -> if id in ids, do: :taken, else: :error
          :error -> :error
        end
    end
  end

  @doc "Who holds `id` on `remote`, as `branch on host`, or nil."
  @spec holder(Path.t(), String.t(), String.t(), String.t()) :: String.t() | nil
  def holder(root, remote, id, prefix \\ @prefix) do
    with {:ok, _} <- git(root, ["fetch", "-q", "--no-tags", remote, prefix <> id]),
         {:ok, text} <- git(root, ["cat-file", "-p", "FETCH_HEAD"]),
         [branch, host | _] <- String.split(text, "\n") do
      "#{branch} on #{host}"
    else
      _ -> nil
    end
  end

  @doc "The branch that holds `id`, or nil."
  @spec holder_branch(Path.t(), String.t(), String.t()) :: String.t() | nil
  def holder_branch(root, remote, id) do
    case holder(root, remote, id) do
      nil -> nil
      text -> text |> String.split(" on ") |> hd()
    end
  end

  @doc "Deletes the claim on `id`; best effort."
  @spec release(Path.t(), String.t(), String.t(), String.t()) :: :ok
  def release(root, remote, id, prefix \\ @prefix) do
    git(root, ["push", "-q", remote, ":" <> prefix <> id])
    :ok
  end

  # A blob that differs per claimant: pushing one object twice would
  # succeed twice.
  defp blob(root, branch) do
    {host, _} = System.cmd("hostname", [])
    nonce = Base.encode16(:crypto.strong_rand_bytes(8))
    time = DateTime.utc_now() |> DateTime.to_iso8601()
    text = Enum.join([branch, String.trim(host), Path.expand(root), time, nonce], "\n") <> "\n"
    file = Path.join(System.tmp_dir!(), "id-claim-#{nonce}")

    try do
      File.write!(file, text)
      git(root, ["hash-object", "-w", file])
    after
      File.rm(file)
    end
  end

  defp git(root, args) do
    task =
      Task.async(fn ->
        System.cmd("git", args,
          cd: root,
          stderr_to_stdout: true,
          env: [
            {"GIT_TERMINAL_PROMPT", "0"},
            {"GIT_SSH_COMMAND", "ssh -o BatchMode=yes -o ConnectTimeout=8"}
          ]
        )
      end)

    case Task.yield(task, @timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, {out, 0}} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
