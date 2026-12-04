defmodule Gatehouse.Lessons do
  @moduledoc """
  The lessons journal and ledger (`verification/FR-1013`, `FR-1014`,
  `FR-1016`): a failed gate step appends a scrubbed row to a journal in
  the user cache directory that a checkout's worktrees share, and the
  committed `openspec/lessons.tsv` holds the rows promoted from it. Both
  have the columns date, signature, source, cost in minutes, requirement
  and status, then the identity columns repo, change, task, actor,
  session and kind (`coding-loop/FR-706`), `-` when unknown; a row of six
  reads with no identity. A repository without `openspec/lessons.tsv`
  gets no row.
  """
  @moduledoc tier: :public

  alias Gatehouse.{Events, Result}

  @ledger "openspec/lessons.tsv"
  @max_line 160
  @min_env 6
  @identity ~w(repo change task actor session kind)
  @header "# schema: lesson v1: date signature source cost requirement status " <>
            Enum.join(@identity, " ")

  @type row :: %{
          date: String.t(),
          signature: String.t(),
          source: String.t(),
          cost: non_neg_integer(),
          requirement: String.t(),
          status: String.t(),
          identity: %{String.t() => String.t()}
        }

  @doc "The committed ledger's path under `root`."
  @spec ledger(Path.t()) :: Path.t()
  def ledger(root), do: Path.join(root, @ledger)

  @doc """
  Appends `lines` to the ledger under `root`, first writing the header
  in place of an older `#` first line, or above the rows when it has none.
  """
  @spec append(Path.t(), [String.t()]) :: :ok
  def append(root, lines) do
    path = ledger(root)

    case path |> read_text() |> String.split("\n", parts: 2) do
      [@header | _] ->
        :ok

      ["#" <> _, rest] ->
        File.write!(path, [@header, "\n", rest])

      [""] ->
        File.write!(path, [@header, "\n"])

      _ ->
        File.write!(path, [@header, "\n", read_text(path)])
    end

    write(path, lines)
  end

  @doc "Whether `root` opted in by committing the ledger."
  @spec enabled?(Path.t()) :: boolean()
  def enabled?(root), do: File.regular?(ledger(root))

  @doc """
  The journal's path for the checkout at `root`, keyed by its git common
  directory, or nil outside git. `dir:` the cache directory, else the
  user cache's `lagrange`.
  """
  @spec journal(Path.t(), keyword()) :: Path.t() | nil
  def journal(root, opts \\ []) do
    case System.cmd("git", ~w(rev-parse --git-common-dir), cd: root, stderr_to_stdout: true) do
      {dir, 0} ->
        common = dir |> String.trim() |> Path.expand(root)
        key = :crypto.hash(:sha256, common) |> Base.encode16(case: :lower) |> binary_part(0, 16)
        Path.join([cache(opts), "lessons", key <> ".tsv"])

      _ ->
        nil
    end
  end

  defp cache(opts),
    do: Keyword.get_lazy(opts, :dir, fn -> :filename.basedir(:user_cache, "lagrange") end)

  @doc """
  Appends a `gate` journal row per failed result; a step failing again
  with the same signature on the same head appends nothing. `env:` the
  environment whose values are scrubbed; `dir:` as `journal/2`. Outside
  an opted-in repository, and in a test run without `dir:`, it writes
  nothing.
  """
  @spec record(Path.t(), [Result.t()], keyword()) :: :ok
  def record(root, results, opts \\ []) do
    failed = for %Result{status: :failed} = r <- results, do: r

    with [_ | _] <- failed,
         true <- writes?(root, opts),
         path when is_binary(path) <- journal(root, opts) do
      head = head(root)
      seen_path = Path.rootname(path) <> ".seen"
      seen = seen_path |> read_text() |> String.split("\n", trim: true) |> MapSet.new()
      at = DateTime.utc_now()

      fresh =
        failed
        |> Enum.map(&{signature(&1.step.name, &1.message || "", [root: root] ++ opts), &1})
        |> Enum.uniq_by(&elem(&1, 0))
        |> Enum.reject(fn {sig, _} -> MapSet.member?(seen, head <> "\t" <> sig) end)

      rows = for {sig, r} <- fresh, do: line(at, sig, "gate", minutes(r.seconds))
      marks = for {sig, _} <- fresh, do: head <> "\t" <> sig <> "\n"
      write(path, rows) == :ok and write(seen_path, marks)
    end

    :ok
  end

  @doc """
  Appends one journal row with `signature`, scrubbed, `source` and
  `cost` minutes, when `root` opted in. Options as `record/3`, and `at:`
  the row's date (now) and `scrub: false` for a signature that is already
  a repository path.
  """
  @spec note(Path.t(), String.t(), String.t(), non_neg_integer(), keyword()) :: :ok
  def note(root, signature, source, cost, opts \\ []) do
    with true <- writes?(root, opts),
         path when is_binary(path) <- journal(root, opts) do
      signature =
        if opts[:scrub] == false, do: signature, else: scrub(signature, [root: root] ++ opts)

      at = Keyword.get_lazy(opts, :at, &DateTime.utc_now/0)
      write(path, [line(at, signature, source, cost)])
    end

    :ok
  end

  @doc """
  Appends one `guarded` ledger row per `{signature, requirement}` in
  `entries`, when `root` opted in.
  """
  @spec guard(Path.t(), [{String.t(), String.t()}]) :: :ok
  def guard(root, entries) do
    if enabled?(root) do
      at = DateTime.utc_now()

      append(
        root,
        for({sig, req} <- entries, do: line(at, sig, "gate", 0, req, "guarded", identity(root)))
      )
    end

    :ok
  end

  defp writes?(root, opts),
    do: enabled?(root) and (Keyword.has_key?(opts, :dir) or not Events.test_run?())

  defp signature(step, message, opts), do: scrub("#{step}: #{first_error(message)}", opts)

  defp first_error(message) do
    lines = message |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

    Enum.find(lines, &(&1 =~ ~r/\*\* \(|\berror\b/i)) ||
      Enum.find(lines, &(&1 =~ ~r/fail|refused|cannot|undefined/i)) ||
      List.first(lines, "")
  end

  @doc """
  `text` with no environment value, secret, sha, number, temporary path or
  port in it, paths under `root:` relative, tabs as spaces and cut to
  #{@max_line} characters. `env:` the environment, else the process's.
  """
  @spec scrub(String.t(), keyword()) :: String.t()
  def scrub(text, opts \\ []) do
    env = Keyword.get_lazy(opts, :env, &System.get_env/0)

    text
    |> String.replace(~r/\s+/, " ")
    |> relative(opts[:root])
    |> String.replace(~r<\S*/deps/lagrange/>, "deps/lagrange/")
    |> String.replace(tmp_paths(), "<tmp>")
    |> env_values(env)
    |> secrets()
    |> String.replace(~r/(localhost|\d{1,3}(?:\.\d{1,3}){3}|\[[0-9a-f:]+\]):\d+/i, "\\1:<port>")
    |> String.replace(~r/\bport \d+/i, "port <port>")
    |> String.replace(~r/\b(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\b/, "<sha>")
    |> String.replace(~r/\b\d+\b/, "<n>")
    |> String.trim()
    |> String.slice(0, @max_line)
  end

  defp relative(text, nil), do: text
  defp relative(text, root), do: String.replace(text, Path.expand(root) <> "/", "")

  defp tmp_paths do
    roots =
      ["/private/var/folders", "/var/folders", "/private/tmp", "/tmp", System.tmp_dir()]
      |> Enum.reject(&is_nil/1)
      |> Enum.map(&Regex.escape(String.trim_trailing(&1, "/")))
      |> Enum.uniq()

    ~r<(?:#{Enum.join(roots, "|")})(?:/[^\s:"'(),]*)?>
  end

  defp env_values(text, env) do
    env
    |> Enum.filter(fn {_k, v} -> is_binary(v) and String.length(v) >= @min_env end)
    |> Enum.sort_by(fn {_k, v} -> -String.length(v) end)
    |> Enum.reduce(text, fn {k, v}, acc -> String.replace(acc, v, "$" <> k) end)
  end

  defp secrets(text) do
    text
    |> String.replace(~r/\beyJ[\w-]+\.[\w-]+\.[\w-]+/, "<secret>")
    |> String.replace(
      ~r/\b(?:sk-[\w-]{8,}|gh[pousr]_\w{20,}|glpat-[\w-]{16,}|xox[abpors]-[\w-]{10,}|AKIA[0-9A-Z]{16})/,
      "<secret>"
    )
    |> String.replace(~r/\b[0-9a-f]{41,}\b/i, "<secret>")
    |> String.replace(
      ~r<(?=[A-Za-z0-9+_=-]*[A-Z])(?=[A-Za-z0-9+_=-]*[a-z])(?=[A-Za-z0-9+_=-]*\d)[A-Za-z0-9+_=-]{24,}>,
      "<secret>"
    )
  end

  @doc """
  The identity of a ledger row written at `root` now: repo, change, task,
  actor and session from `Gatehouse.Events.context/2` of `env`, and kind
  `lesson`.
  """
  @spec identity(Path.t(), %{String.t() => String.t()}) :: %{String.t() => String.t() | nil}
  def identity(root, env \\ System.get_env()) do
    root
    |> Events.context(env)
    |> Map.take(@identity)
    |> Map.put("kind", "lesson")
  end

  @doc "One row as a TSV line, the date `at` to the second, `identity` as `identity/2` gives it."
  @spec line(
          DateTime.t(),
          String.t(),
          String.t(),
          non_neg_integer(),
          String.t(),
          String.t(),
          map()
        ) :: String.t()
  def line(at, signature, source, cost, requirement \\ "-", status \\ "open", identity \\ %{}) do
    date = at |> DateTime.truncate(:second) |> DateTime.to_iso8601()

    row_line(%{
      date: date,
      signature: signature,
      source: source,
      cost: cost,
      requirement: requirement,
      status: status,
      identity: identity
    })
  end

  @doc "`row`, as `read/1` returns it, as a TSV line."
  @spec row_line(row()) :: String.t()
  def row_line(row) do
    identity = Enum.map(@identity, &(present(row.identity[&1]) || "-"))

    Enum.join(
      [
        row.date,
        String.replace(row.signature, "\t", " "),
        row.source,
        row.cost,
        row.requirement,
        row.status | identity
      ],
      "\t"
    ) <> "\n"
  end

  defp present(value) when value in [nil, ""], do: nil
  defp present(value), do: String.replace(to_string(value), ~r/\s/, " ")

  @doc "The rows of the TSV at `path`, oldest first; a missing file has none."
  @spec read(Path.t() | nil) :: [row()]
  def read(path) do
    for line <- path |> read_text() |> String.split("\n", trim: true),
        [date, sig, source, cost, req, status | identity] <- [String.split(line, "\t")] do
      %{
        date: date,
        signature: sig,
        source: source,
        cost: cost_value(cost),
        requirement: req,
        status: status,
        identity: for({k, v} <- Enum.zip(@identity, identity), v != "-", into: %{}, do: {k, v})
      }
    end
  end

  defp cost_value(cost) do
    case Integer.parse(cost) do
      {n, _} -> n
      :error -> 0
    end
  end

  # ⚠️ A step that ran costs at least a minute, also when it ended inside the millisecond
  # its clock counts in.
  defp minutes(seconds), do: max(ceil(seconds / 60), 1)

  @doc "Appends `lines` to `path`, making its directory; a failed write is printed."
  @spec write(Path.t(), [String.t()]) :: :ok
  def write(_path, []), do: :ok

  def write(path, lines) do
    with :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(path, lines, [:append]) do
      :ok
    else
      {:error, reason} ->
        Mix.shell().error("lessons not written: #{:file.format_error(reason)}")
    end
  end

  defp read_text(nil), do: ""

  defp read_text(path) do
    case File.read(path) do
      {:ok, text} -> text
      _ -> ""
    end
  end

  defp head(root) do
    case System.cmd("git", ~w(rev-parse HEAD), cd: root, stderr_to_stdout: true) do
      {sha, 0} -> String.trim(sha)
      _ -> "-"
    end
  end
end
