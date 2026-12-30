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
  @group 200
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
    with {:ok, refs} <- refs(root, remote, prefix), do: {:ok, Enum.map(refs, &elem(&1, 0))}
  end

  @doc """
  Every claim under `prefix` on `remote` as `{:ok, %{id => info}}`, each
  `info` as `info/4` gives it, read with one listing, one fetch and one read
  (`coding-loop/FR-509`); `:error` when the remote does not answer.
  """
  @spec infos(Path.t(), String.t(), String.t()) :: {:ok, %{String.t() => map()}} | :error
  def infos(root, remote, prefix \\ @prefix) do
    with {:ok, refs} <- refs(root, remote, prefix) do
      fetch = [
        "fetch",
        "-q",
        "--no-tags",
        "--no-write-fetch-head",
        remote | Enum.map(refs, &(prefix <> elem(&1, 0)))
      ]

      read =
        if refs == [] or match?({:ok, _}, git(root, fetch)),
          do: read(root, refs),
          else: Enum.map(refs, fn {id, _sha} -> {id, info(root, remote, id, prefix)} end)

      {:ok, for({id, %{} = info} <- read, into: %{}, do: {id, info})}
    end
  end

  defp read(_root, []), do: []

  defp read(root, refs) do
    Gatehouse.TempPath.with_path("claims", fn list ->
      File.write!(list, Enum.map(refs, fn {_id, sha} -> [sha, "\n"] end))

      with {:ok, out} <- run(root, "sh", ["-c", ~s(git cat-file --batch < "$1"), "sh", list]),
           {:ok, texts} <- texts(out, []) do
        Enum.zip_with(refs, texts, fn {id, sha}, text -> {id, parse(sha, text)} end)
      else
        :error -> Enum.map(refs, fn {id, sha} -> {id, blob_info(root, sha)} end)
      end
    end)
  end

  # The contents in `git cat-file --batch` output: `<sha> blob <size>\n<content>\n` each.
  defp texts("", acc), do: {:ok, Enum.reverse(acc)}

  defp texts(out, acc) do
    with [header, rest] <- :binary.split(out, "\n"),
         [_sha, "blob", size] <- String.split(header, " "),
         size = String.to_integer(size),
         <<text::binary-size(^size), "\n", more::binary>> <- rest do
      texts(more, [text | acc])
    else
      _ -> :error
    end
  end

  defp refs(root, remote, prefix) do
    with {:ok, out} <- git(root, ["ls-remote", remote, prefix <> "*"]) do
      refs =
        for line <- String.split(out, "\n", trim: true),
            [sha, ref] <- [String.split(line, "\t")],
            String.starts_with?(ref, prefix),
            do: {String.replace_prefix(ref, prefix, ""), sha}

      {:ok, refs}
    end
  end

  @doc """
  Claims `id` for `branch` on `remote`: `:ok`, `:taken` when a ref already
  holds it, or `:error` when the remote does not answer. `fields` may set
  `checkout:` (the claimant checkout recorded, `""` for none), `head:` and
  `base:` (commits recorded with the claim), `locks:` (lines recorded with
  the claim that refuse no start, `coding-loop/FR-403`), and `host:` and `pid:`
  (the holder's, when another refreshes its claim, `coding-loop/FR-344`).
  """
  @spec claim(Path.t(), String.t(), String.t(), String.t(), String.t(), keyword()) ::
          :ok | :taken | :error
  def claim(root, remote, id, branch, prefix \\ @prefix, fields \\ []) do
    with {:ok, sha} <- blob(root, branch, fields),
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
    case info(root, remote, id, prefix) do
      %{branch: branch, host: host} -> "#{branch} on #{host}"
      nil -> nil
    end
  end

  @doc """
  The claim on `id`: its object `sha`, `branch`, `host`, the claimant's
  `root` (nil when it recorded none), `time` (nil when unreadable), OS `pid`
  (nil when the claim predates it), the `head` and `base` commits it
  recorded (nil when none) and its `locks`, or nil when there is none or
  the remote does not answer.
  """
  @spec info(Path.t(), String.t(), String.t(), String.t()) :: map() | nil
  def info(root, remote, id, prefix \\ @prefix) do
    with sha when is_binary(sha) <- fetched(root, remote, prefix <> id),
         do: blob_info(root, sha)
  end

  @doc """
  The object `ref` names on `remote`, fetched into `root` under a ref of
  this call's own, removed after, never through `FETCH_HEAD`, which another
  fetch in `root` may write in between (`coding-loop/FR-10323`); nil when
  the remote does not answer.
  """
  @spec fetched(Path.t(), String.t(), String.t()) :: String.t() | nil
  def fetched(root, remote, ref) do
    own = "refs/gatehouse/fetched/#{System.pid()}-#{System.unique_integer([:positive])}"
    fetch = ["fetch", "-q", "--no-tags", "--no-write-fetch-head", remote, "+#{ref}:#{own}"]

    sha =
      with {:ok, _} <- git(root, fetch),
           {:ok, sha} <- git(root, ["rev-parse", own]),
           do: sha,
           else: (_ -> nil)

    git(root, ["update-ref", "-d", own])
    sha
  end

  defp blob_info(root, sha) do
    with {:ok, text} <- git(root, ["cat-file", "-p", sha]), do: parse(sha, text), else: (_ -> nil)
  end

  defp parse(sha, text) do
    with [branch, host | rest] <- text |> String.trim() |> String.split("\n") do
      # After the pid: up to two commit lines (`head`, `base`, empty when
      # none), then the lock lines; a claim written before either has none.
      {commits, locks} = rest |> Enum.drop(4) |> Enum.split_while(&commit_line?/1)

      %{
        sha: sha,
        branch: branch,
        host: host,
        root: present(Enum.at(rest, 0)),
        time: time(Enum.at(rest, 1)),
        pid: Enum.at(rest, 3),
        head: present(Enum.at(commits, 0)),
        base: present(Enum.at(commits, 1)),
        locks: Enum.reject(locks, &(&1 == ""))
      }
    else
      _ -> nil
    end
  end

  defp commit_line?(line), do: line == "" or Regex.match?(~r/\A[0-9a-f]{40,64}\z/, line)

  defp present(""), do: nil
  defp present(text), do: text

  defp time(text) do
    case DateTime.from_iso8601(text || "") do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  @doc """
  Replaces the claim on `id`, which must still be the object `sha`, with
  one for `branch`: `:ok`, `:taken` when the ref moved, or `:error`.
  `fields` as for `claim/6`.
  """
  @spec replace(Path.t(), String.t(), String.t(), String.t(), String.t(), String.t(), keyword()) ::
          :ok | :taken | :error
  def replace(root, remote, id, branch, sha, prefix \\ @prefix, fields \\ []) do
    ref = prefix <> id

    with {:ok, new} <- blob(root, branch, fields),
         {:ok, _} <-
           git(root, ["push", "-q", "--force-with-lease=#{ref}:#{sha}", remote, "#{new}:#{ref}"]) do
      :ok
    else
      _ ->
        case list(root, remote, prefix) do
          {:ok, _} -> :taken
          :error -> :error
        end
    end
  end

  @doc """
  Replaces each of `claims`, `{id, branch, sha, fields}` as `replace/7`
  takes them, by one push per #{@group} claims (`coding-loop/FR-12410`): each
  ref is under a lease on its `sha`, and one that moved keeps its new object
  while the others are replaced.
  """
  @spec replace_all(
          Path.t(),
          String.t(),
          [{String.t(), String.t(), String.t(), keyword()}],
          String.t()
        ) :: :ok
  def replace_all(root, remote, claims, prefix) do
    for group <- Enum.chunk_every(claims, @group),
        {:ok, blobs} <- [blobs(root, for({_, branch, _, fields} <- group, do: {branch, fields}))] do
      {leases, specs} =
        group
        |> Enum.zip_with(blobs, fn {id, _, sha, _}, new ->
          {"--force-with-lease=#{prefix}#{id}:#{sha}", "#{new}:#{prefix}#{id}"}
        end)
        |> Enum.unzip()

      git(root, ["push", "-q"] ++ leases ++ [remote | specs])
    end

    :ok
  end

  @doc "The branch that holds `id`, or nil."
  @spec holder_branch(Path.t(), String.t(), String.t()) :: String.t() | nil
  def holder_branch(root, remote, id) do
    case holder(root, remote, id) do
      nil -> nil
      text -> text |> String.split(" on ") |> hd()
    end
  end

  @doc """
  Deletes the claim on `id`: `:ok`, or `:error` when the remote does not
  take the push. With `sha`, only while the claim is still that object.
  """
  @spec release(Path.t(), String.t(), String.t(), String.t(), String.t() | nil) :: :ok | :error
  def release(root, remote, id, prefix \\ @prefix, sha \\ nil) do
    lease = if sha, do: ["--force-with-lease=#{prefix}#{id}:#{sha}"], else: []

    case git(root, ["push", "-q"] ++ lease ++ [remote, ":" <> prefix <> id]) do
      {:ok, _} -> :ok
      :error -> :error
    end
  end

  # A blob that differs per claimant: pushing one object twice would
  # succeed twice.
  defp blob(root, branch, fields) do
    with {:ok, [sha]} <- blobs(root, [{branch, fields}]), do: {:ok, sha}
  end

  defp blobs(root, claims) do
    dir = Path.join(System.tmp_dir!(), "id-claims-#{nonce()}")
    File.mkdir_p!(dir)

    try do
      files =
        for {{branch, fields}, n} <- Enum.with_index(claims) do
          file = Path.join(dir, "#{n}")
          File.write!(file, text(root, branch, fields))
          file
        end

      with {:ok, out} <- git(root, ["hash-object", "-w" | files]), do: {:ok, String.split(out)}
    after
      File.rm_rf(dir)
    end
  end

  defp nonce, do: Base.encode16(:crypto.strong_rand_bytes(8))

  defp text(root, branch, fields) do
    host = Keyword.get_lazy(fields, :host, fn -> System.cmd("hostname", []) |> elem(0) end)
    time = DateTime.utc_now() |> DateTime.to_iso8601()

    Enum.join(
      [
        branch,
        String.trim(host),
        Keyword.get_lazy(fields, :checkout, fn -> Path.expand(root) end),
        time,
        nonce(),
        Keyword.get_lazy(fields, :pid, &System.pid/0)
      ] ++ commits(fields) ++ (fields[:locks] || []),
      "\n"
    ) <> "\n"
  end

  # The commit lines come before the locks, so a claim with locks always
  # writes them, empty when it records none.
  defp commits(fields) do
    if fields[:head] || fields[:base] || (fields[:locks] || []) != [],
      do: [fields[:head] || "", fields[:base] || ""],
      else: []
  end

  defp git(root, args) do
    with {:ok, out} <- run(root, "git", args), do: {:ok, String.trim(out)}
  end

  defp run(root, program, args) do
    task =
      Task.async(fn ->
        System.cmd(program, args,
          cd: root,
          stderr_to_stdout: true,
          env: [
            {"GIT_TERMINAL_PROMPT", "0"},
            {"GIT_SSH_COMMAND", "ssh -o BatchMode=yes -o ConnectTimeout=8"}
          ]
        )
      end)

    case Task.yield(task, @timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, {out, 0}} -> {:ok, out}
      _ -> :error
    end
  end
end
