defmodule Gatehouse.Friction do
  @moduledoc """
  The friction ledger: one row per refusal outside a gate run, appended to
  `gatehouse/friction.tsv` beside the catch ledger (`Gatehouse.Catches`),
  which every worktree shares and nothing commits (`verification/FR-1106`).
  A row is time, source, key, branch, head and fix line. The key names the
  refusal, `Module.function` and a kind until a table of refusal keys lands;
  the fix line is fixed text. Neither holds the refused command, message or
  file content. Shell hooks append the same row through
  `priv/githooks/friction-record`, which starts no VM.
  """
  @moduledoc tier: :public

  alias Gatehouse.Catches

  @window_days 7
  @check_days 14

  @typedoc "A refusal's key and fix line."
  @type refusal :: {String.t(), String.t()}

  @type row :: %{
          time: DateTime.t(),
          source: String.t(),
          key: String.t(),
          branch: String.t() | nil,
          head: String.t(),
          fix: String.t()
        }

  # The friction ledger's absolute path for the checkout at `root`, or nil outside git.
  @doc false
  @spec path(Path.t()) :: Path.t() | nil
  def path(root) do
    case Catches.path(root) do
      nil -> nil
      ledger -> Path.join(Path.dirname(ledger), "friction.tsv")
    end
  end

  @doc """
  Appends one row per distinct refusal for `source`. A failed write is
  printed and changes nothing; it returns `:ok` either way.
  """
  @spec record(Path.t(), String.t(), refusal() | [refusal()]) :: :ok
  def record(root, source, {_key, _fix} = refusal), do: record(root, source, [refusal])

  def record(root, source, refusals) when is_list(refusals) do
    with [_ | _] <- refusals,
         path when is_binary(path) <- path(root),
         :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(path, lines(root, source, Enum.uniq(refusals)), [:append]) do
      :ok
    else
      skip when skip in [[], nil] ->
        :ok

      {:error, reason} ->
        Mix.shell().error("friction ledger not written: #{:file.format_error(reason)}")
    end

    :ok
  end

  defp lines(root, source, refusals) do
    time = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    branch = git(root, ~w(symbolic-ref --short -q HEAD)) || "HEAD"
    head = git(root, ~w(rev-parse --short -q --verify HEAD)) || ""

    for {key, fix} <- refusals, into: "" do
      Enum.map_join([time, source, key, branch, head, fix], "\t", &field/1) <> "\n"
    end
  end

  defp field(text), do: String.replace(to_string(text), ~r/[\t\r\n]+/, " ")

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  # The rows of friction ledger `texts`; a line that does not parse is skipped.
  @doc false
  @spec rows([String.t()]) :: [row()]
  def rows(texts) do
    for text <- texts,
        line <- String.split(text, "\n", trim: true),
        [time, source, key, branch, head | rest] <- [String.split(line, "\t")],
        {:ok, time, _} <- [DateTime.from_iso8601(time)],
        do: %{time: time, source: source, key: key, branch: branch, head: head, fix: fix(rest)}
  end

  defp fix([fix | _]), do: fix
  defp fix([]), do: ""

  # The `failed` rows of catch ledger `texts` as friction rows keyed
  # `<gate>/<step>`, with the fix `fixes` names for that key. A catch row
  # names no branch.
  @spec failed([String.t()], %{String.t() => String.t()}) :: [row()]
  defp failed(texts, fixes) do
    for text <- texts,
        line <- String.split(text, "\n", trim: true),
        [time, gate, step, "failed", _seconds | rest] <- [String.split(line, "\t")],
        {:ok, time, _} <- [DateTime.from_iso8601(time)] do
      key = "#{gate}/#{step}"

      %{
        time: time,
        source: gate,
        key: key,
        branch: nil,
        head: List.first(rest, ""),
        fix: Map.get(fixes, key, "")
      }
    end
  end

  # Each key among `rows` dated on or after `days` before `now`, with its
  # count, distinct branches (nil for catch rows), repeats (rows past the
  # first on one head: a retry with nothing changed) and fix line, by count,
  # then repeats, then key.
  @spec causes([row()], DateTime.t(), pos_integer()) :: [map()]
  defp causes(rows, now, days) do
    since = DateTime.add(now, -days, :day)

    rows
    |> Enum.filter(&(DateTime.compare(&1.time, since) != :lt))
    |> Enum.group_by(& &1.key)
    |> Enum.map(fn {key, rows} ->
      branches = rows |> Enum.map(& &1.branch) |> Enum.reject(&is_nil/1) |> Enum.uniq()
      heads = rows |> Enum.frequencies_by(& &1.head) |> Map.values()

      %{
        key: key,
        count: length(rows),
        branches: if(Enum.all?(rows, &is_nil(&1.branch)), do: nil, else: length(branches)),
        repeats: heads |> Enum.map(&(&1 - 1)) |> Enum.sum(),
        fix: rows |> Enum.map(& &1.fix) |> Enum.find("", &(&1 != ""))
      }
    end)
    |> Enum.sort_by(&{-&1.count, -&1.repeats, &1.key})
  end

  # The harness refusals under `dir`: each row of `table`, `{key, pattern,
  # fix}`, with the number of error tool results in the `*.jsonl` session
  # files under `dir` whose text matches its pattern, zero included. Nothing
  # but the counts leaves this function.
  @spec harness(Path.t(), [{String.t(), Regex.t(), String.t()}]) :: [map()]
  defp harness(dir, table \\ harness_table()) do
    texts =
      for file <- Gatehouse.SourceRules.files(dir, ["**/*.jsonl"]),
          line <- dir |> Path.join(file) |> File.stream!() |> Stream.map(&String.trim/1),
          line != "",
          {:ok, entry} <- [JSON.decode(line)],
          text <- error_results(entry),
          do: text

    for {key, pattern, fix} <- table do
      %{key: key, count: Enum.count(texts, &Regex.match?(pattern, &1)), fix: fix}
    end
  end

  defp error_results(%{"message" => %{"content" => content}}) when is_list(content) do
    for %{"type" => "tool_result", "is_error" => true} = result <- content,
        do: result_text(result["content"])
  end

  defp error_results(_entry), do: []

  defp result_text(text) when is_binary(text), do: text

  defp result_text(parts) when is_list(parts),
    do: Enum.map_join(parts, "\n", &((is_map(&1) && &1["text"]) || ""))

  defp result_text(_other), do: ""

  # The fixed pattern table, `priv/harness_refusals.tsv`: key, pattern, fix.
  @doc false
  @spec harness_table() :: [{String.t(), Regex.t(), String.t()}]
  def harness_table do
    for line <-
          :gatehouse
          |> :code.priv_dir()
          |> Path.join("harness_refusals.tsv")
          |> File.read!()
          |> String.split("\n", trim: true),
        not String.starts_with?(line, "#"),
        [key, pattern, fix] <- [String.split(line, "\t")],
        do: {key, Regex.compile!(pattern), fix}
  end

  @doc """
  `mix gatehouse.report --friction [--since DAYS] [--transcripts DIR]` for
  the checkout at `root`, as text (`verification/FR-1107`): each key of the
  friction ledger and each failed catch-ledger step over a window, with its
  count, branches, repeats on one head and fix line; with `--transcripts DIR`
  the harness's own refusals, counted from session files by
  `priv/harness_refusals.tsv`; then each refused step's refusals, minutes
  lost and real catches over #{@check_days} days. `fixes` maps a `<gate>/<step>`
  key to its fix line. It changes no gate and no ledger.
  """
  @spec report(Path.t(), [String.t()], %{String.t() => String.t()}) :: String.t()
  def report(root, argv, fixes \\ %{}) do
    {opts, _} =
      OptionParser.parse!(argv,
        strict: [friction: :boolean, since: :integer, transcripts: :string]
      )

    days = Keyword.get(opts, :since, @window_days)
    read = fn path -> if path && File.regular?(path), do: [File.read!(path)], else: [] end

    ledger = read.(Catches.path(root))
    rows = rows(read.(path(root))) ++ failed(ledger, fixes)
    harness = if dir = opts[:transcripts], do: harness(dir)
    now = DateTime.utc_now()

    render(causes(rows, now, days), days, harness) <> checks_text(checks(root, ledger, now))
  end

  # Each step of catch ledger `texts` refused in the last #{@check_days} days with its
  # refusals, the minutes its red runs took and its real catches: refusals
  # whose head differs from the head of the step's next passing row by a
  # change to code (`Gatehouse.Text.code_globs/0`), not only to the check's
  # own files (`verification/FR-9191`).
  @spec checks(Path.t(), [String.t()], DateTime.t()) :: [map()]
  defp checks(root, texts, now) do
    since = DateTime.add(now, -@check_days, :day)
    code = Gatehouse.Glob.to_regex(Gatehouse.Text.code_globs())

    texts
    |> Enum.flat_map(&String.split(&1, "\n", trim: true))
    |> Enum.flat_map(fn line ->
      with [time, gate, step, status, seconds | rest] <- String.split(line, "\t"),
           {:ok, time, _} <- DateTime.from_iso8601(time),
           true <- DateTime.compare(time, since) != :lt,
           {seconds, _} <- Float.parse(seconds) do
        [
          %{
            time: time,
            key: "#{gate}/#{step}",
            status: status,
            seconds: seconds,
            head: List.first(rest, "")
          }
        ]
      else
        _ -> []
      end
    end)
    |> Enum.sort_by(& &1.time, DateTime)
    |> Enum.group_by(& &1.key)
    |> Enum.flat_map(fn {key, rows} ->
      case Enum.filter(rows, &(&1.status == "failed")) do
        [] ->
          []

        reds ->
          [
            %{
              key: key,
              refusals: length(reds),
              minutes: Float.round(Enum.sum_by(reds, & &1.seconds) / 60, 1),
              catches: Enum.count(reds, &caught?(root, &1, rows, code))
            }
          ]
      end
    end)
    |> Enum.sort_by(&{-&1.refusals, &1.key})
  end

  defp caught?(root, red, rows, code) do
    with %{head: fixed} <-
           Enum.find(
             rows,
             &(&1.status in ["ok", "warned"] and DateTime.after?(&1.time, red.time))
           ),
         true <- fixed not in ["", red.head] and red.head != "",
         {out, 0} <-
           System.cmd("git", ["diff", "--name-only", red.head, fixed],
             cd: root,
             stderr_to_stdout: true
           ) do
      out |> String.split("\n", trim: true) |> Enum.any?(&Regex.match?(code, &1))
    else
      _ -> false
    end
  end

  defp checks_text(checks) do
    lines =
      for c <- checks, into: "" do
        "| `#{c.key}` | #{c.refusals} | #{c.minutes} | #{c.catches} |\n"
      end

    "\nPer check over the last #{@check_days} days\n\n" <>
      "| Check | Refusals | Minutes lost | Real catches |\n|---|---|---|---|\n" <>
      if(checks == [], do: "| no refusals | 0 | 0 | 0 |\n", else: lines)
  end

  # The report's text: the causes, then the harness's own refusals when counted.
  @spec render([map()], pos_integer(), [map()] | nil) :: String.t()
  defp render(causes, days, harness) do
    head =
      "Friction over the last #{days} days\n\n| Key | Count | Branches | Repeats | Fix |\n|---|---|---|---|---|\n"

    lines =
      for c <- causes, into: "" do
        "| `#{c.key}` | #{c.count} | #{c.branches || "-"} | #{c.repeats} | #{c.fix} |\n"
      end

    head <>
      if(causes == [], do: "| no refusals | 0 | 0 | 0 | |\n", else: lines) <>
      harness_text(harness)
  end

  defp harness_text(nil), do: ""

  defp harness_text(harness) do
    lines = for h <- harness, into: "", do: "| `#{h.key}` | #{h.count} | #{h.fix} |\n"

    "\nHarness refusals in the session files\n\n| Pattern | Count | Fix |\n|---|---|---|\n" <>
      lines
  end
end
