defmodule Lagrange.Loop.MainRepair do
  @moduledoc """
  The repair of a red main (`coding-loop/FR-2230`, `coding-loop/FR-2231`), addressed
  to the culprit the check named (`coding-loop/FR-10023`).
  Each watch tick reads the proof markers of the checkout's mirror: the
  `lagrange-green-failed` marker (`deployment/FR-258`) and a `failed` row of
  `lagrange-green-full` (`deployment/FR-9340`), else the red tip the main
  static watch judged (`coding-loop/FR-10188`). A red sha keeps one
  `main_repair` item keyed `main-repair:SHA`, holding the failure log; an item
  of another sha is closed as superseded, and no marker closes every item.

  The item's repair is a normal loop session: a branch cut from the base
  head holds one generated change, `repair-main-SHORT-N`, approved under the
  rule of `coding-loop/FR-2231`, and the session runs it in its transient
  unit (`Lagrange.Loop.Watch.run_unit/3`) with the pool's accounts, limits and
  landing. One session runs at a time; a session that ends unlanded is one
  failure, and after two the item waits for a person and the health pass
  alerts (`coding-loop/FR-2232`).

  Options: `:now`, `:mirror` (the mirror's directory, default the `origin`
  directory) and `:start` (`fn root, request -> {:ok, change} | {:error,
  reason} end`, default `start/2`).
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Loop.{Git, Inbox}
  alias Lagrange.Loop.Store.{Event, Loop}

  @prefix "main-repair:"
  @kind "main_repair"
  @tries 2
  @tail 40
  @line 300
  @bytes 4000
  @named 10
  @ansi ~r/\e\[[0-9;?]*[ -\/]*[@-~]/
  @window 65_536

  @type result ::
          :green
          | {:started, String.t()}
          | {:running, String.t()}
          | {:landed, String.t()}
          | {:failed, String.t()}
          | {:error, String.t()}

  @doc "The number of unlanded sessions after which an item is not started again."
  @spec tries() :: pos_integer()
  def tries, do: @tries

  @doc "Keeps the repair item of `root` to its mirror's proof and starts its session."
  @spec tick(Path.t(), String.t(), keyword()) :: result()
  def tick(root, base, opts \\ []) do
    mirror = opts[:mirror] || mirror(root)

    case red(mirror) || Lagrange.Loop.MainStatic.red(root) do
      nil ->
        for item <- items(root), do: close(root, item, "main_repair_green", %{})
        :green

      red ->
        red = Map.merge(red, culprit(mirror, red.sha))
        item = keep(root, red, opts[:now] || DateTime.utc_now())
        attempt(root, base, item, opts)
    end
  end

  @doc "The watch's call: `tick/3`, never raising into the tick."
  @spec watch(Path.t(), String.t(), keyword()) :: result()
  def watch(root, base, opts \\ []) do
    tick(root, base, opts)
  rescue
    error ->
      Logger.warning("main repair not kept: " <> Exception.message(error))
      {:error, Exception.message(error)}
  end

  @doc """
  The red proof the mirror at `mirror` records, `%{sha:, log:}`, or `nil`:
  `lagrange-green-failed` first, else a `failed` row of `lagrange-green-full`.
  """
  @spec red(Path.t() | nil) :: %{sha: String.t(), log: String.t()} | nil
  def red(nil), do: nil

  def red(mirror) do
    marker(mirror, "lagrange-green-failed", fn why -> why end) ||
      marker(mirror, "lagrange-green-full", fn
        "failed" <> log -> String.trim(log)
        _ -> nil
      end)
  end

  defp marker(mirror, name, why) do
    with {:ok, text} <- File.read(Path.join(mirror, name)),
         [sha, rest] <- text |> String.trim() |> String.split("\t", parts: 2),
         true <- sha != "",
         log when is_binary(log) <- why.(rest) do
      %{sha: sha, log: log}
    else
      _ -> nil
    end
  end

  @doc """
  The culprit `lagrange-green-culprit` in `mirror` names for the red `sha`
  (`coding-loop/FR-10023`, `deployment/FR-9181`): `%{culprit: COMMIT,
  culprit_changes: [CHANGE]}`, or an empty map for no file or another sha.
  """
  @spec culprit(Path.t() | nil, String.t()) :: map()
  def culprit(nil, _sha), do: %{}

  def culprit(mirror, sha) do
    with {:ok, text} <- File.read(Path.join(mirror, "lagrange-green-culprit")),
         [^sha, commit, changes] <- text |> String.trim() |> String.split("\t") do
      %{culprit: commit, culprit_changes: String.split(changes, ",", trim: true) -- ["-"]}
    else
      _ -> %{}
    end
  end

  defp blame(%{culprit: commit, culprit_changes: changes}),
    do: %{"culprit" => commit, "culprit_changes" => changes}

  defp blame(_red), do: %{}

  # A culprit named after the item opened reaches its data and its reason.
  defp blamed(root, item, red) do
    known = item.data["culprit"]

    case blame(red) do
      %{"culprit" => commit} = blame when commit != known ->
        data = Map.merge(item.data, blame)
        Inbox.revise(root, item.key, "#{red_at(data)}; the loop repairs it forward", data)
        %{item | data: data}

      _ ->
        item
    end
  end

  defp red_at(%{"culprit" => commit} = data),
    do:
      "main is red at #{short(data["sha"])}, culprit #{short(commit)}#{of(data["culprit_changes"])}"

  defp red_at(data), do: "main is red at #{short(data["sha"])}"

  defp of([_ | _] = changes), do: " of #{Enum.join(changes, ", ")}"
  defp of(_changes), do: ""

  defp mirror(root) do
    case Git.run(root, ["remote", "get-url", "origin"]) do
      {:ok, url} -> if File.dir?(url), do: url
      _ -> nil
    end
  end

  @doc """
  The red main commit a `repair-main-SHORT-N` change repairs, resolved in
  `dir`: the base its review diffs against (`coding-loop/FR-10455`); `nil`
  for another change or a sha `dir` does not hold.
  """
  @spec red_base(Path.t(), String.t()) :: String.t() | nil
  def red_base(dir, change) do
    with [_, short] <- Regex.run(~r/^repair-main-([0-9a-f]{7,40})-\d+$/, change),
         {:ok, sha} <- Git.run(dir, ["rev-parse", "--verify", "-q", short <> "^{commit}"]) do
      sha
    else
      _ -> nil
    end
  end

  @doc "The open repair items of `root`."
  @spec items(Path.t()) :: [struct()]
  def items(root), do: for(i <- Inbox.rows(root), i.kind == @kind, do: i)

  # The item of the red sha, opened once; an item of another sha is superseded and
  # hands on the time main turned red.
  defp keep(root, red, now) do
    key = @prefix <> red.sha
    {mine, older} = Enum.split_with(items(root), &(&1.key == key))

    case mine do
      [item | _] ->
        blamed(root, item, red)

      [] ->
        since =
          older
          |> Enum.map(&(&1.data["red_since"] || DateTime.to_iso8601(&1.inserted_at)))
          |> Enum.min(fn -> DateTime.to_iso8601(now) end)

        for item <- older,
            do: close(root, item, "main_repair_superseded", %{"by" => red.sha})

        Inbox.open(root, %{
          kind: @kind,
          addressee: "loop",
          key: key,
          reason: "#{red_at(Map.put(blame(red), "sha", red.sha))}; the loop repairs it forward",
          evidence: red.log,
          data:
            Map.merge(blame(red), %{
              "sha" => red.sha,
              "log" => red.log,
              "red_since" => since,
              "failures" => 0,
              "changes" => []
            })
        })
    end
  end

  defp close(root, item, kind, data) do
    Ash.update!(item, %{}, action: :close)
    record(root, kind, Map.merge(data, %{"sha" => item.data["sha"], "key" => item.key}))
  end

  defp attempt(root, base, item, opts) do
    sessions = Enum.map(item.data["changes"] || [], &{&1, outcome(root, &1)})
    failures = Enum.count(sessions, fn {_, o} -> o not in [nil, :converged, :pending] end)
    item = note(root, item, %{"failures" => failures})

    cond do
      live = running(root) ->
        {:running, live}

      pending = Enum.find(sessions, &match?({_, :pending}, &1)) ->
        {:running, elem(pending, 0)}

      landed = Enum.find(sessions, &match?({_, :converged}, &1)) ->
        {:landed, elem(landed, 0)}

      failures >= @tries ->
        Inbox.revise(
          root,
          item.key,
          "#{red_at(item.data)}; #{failures} repair sessions ended unlanded, " <>
            "so none starts again until a person acts or a newer sha fails"
        )

        {:failed, item.key}

      full = opts[:room] && opts[:room].() ->
        note(root, item, %{"waits" => true})
        Inbox.revise(root, item.key, "#{red_at(item.data)}; the repair waits for a slot: #{full}")
        {:error, full}

      true ->
        item = if item.data["waits"], do: note(root, item, %{"waits" => false}), else: item
        start_one(root, base, item, length(sessions) + 1, opts)
    end
  end

  @doc "Whether a repair of `root` waits for a slot, which no other start may take."
  @spec waits?(Path.t()) :: boolean()
  def waits?(root), do: Enum.any?(items(root), &(&1.data["waits"] == true))

  defp start_one(root, base, item, n, opts) do
    request = %{
      sha: item.data["sha"],
      log: item.data["log"],
      base: base,
      change: "repair-main-#{String.slice(item.data["sha"], 0, 9)}-#{n}",
      culprit: item.data["culprit"],
      culprit_changes: item.data["culprit_changes"] || []
    }

    case (opts[:start] || (&start/2)).(root, request) do
      {:ok, change} ->
        record(root, "main_repair_started", %{"sha" => request.sha, "change" => change})
        note(root, item, %{"changes" => (item.data["changes"] || []) ++ [change]})

        Inbox.revise(
          root,
          item.key,
          "#{red_at(item.data)}; repair session #{n} runs #{change}"
        )

        {:started, change}

      {:error, reason} ->
        Inbox.revise(
          root,
          item.key,
          "#{red_at(item.data)}; the repair session did not start, " <>
            "tried again next tick: #{reason}"
        )

        {:error, reason}
    end
  end

  defp note(root, item, data) do
    data = Map.merge(item.data, data)
    if data != item.data, do: Inbox.revise(root, item.key, item.reason, data)
    %{item | data: data}
  end

  # The change of a live repair session of `root`, or nil.
  defp running(root) do
    Loop
    |> Ash.Query.filter(repo_root == ^root and is_nil(outcome))
    |> Ash.read!()
    |> Enum.flat_map(& &1.changes)
    |> Enum.find(&String.starts_with?(&1, "repair-main-"))
  end

  # The outcome of the newest loop of `change`: `:pending` before its loop exists.
  defp outcome(root, change) do
    Loop
    |> Ash.Query.filter(repo_root == ^root and fragment("? = ANY(?)", ^change, changes))
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.read_first!()
    |> case do
      nil -> :pending
      loop -> loop.outcome
    end
  end

  defp record(root, kind, data),
    do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)

  defp short(sha), do: String.slice(sha || "", 0, 12)

  @doc """
  Starts the repair session of `request` (`:sha`, `:log`, `:base`, `:change`)
  in `root`: the branch `repair/CHANGE` from the base head with the generated
  change of `files` committed, run by `Lagrange.Loop.Watch.run_unit/3`. A
  pause of `root` starts none.
  """
  @spec start(Path.t(), map(), (map() -> map())) :: {:ok, String.t()} | {:error, String.t()}
  def start(root, request, files \\ &files/1) do
    with :ok <- units(),
         nil <- Lagrange.Loop.Watch.paused(root),
         {:ok, branch} <- prepare(root, request, files),
         {:ok, _unit} <-
           Lagrange.Loop.Watch.run_unit(root, [request.change],
             base: request.base,
             from: %{request.change => branch}
           ) do
      {:ok, request.change}
    else
      paused when is_binary(paused) -> {:error, paused}
      {:error, reason} when is_binary(reason) -> {:error, reason}
      {:error, reason} -> {:error, inspect(reason)}
    end
  end

  @doc """
  Writes the branch `repair/CHANGE` of `request`: the base head and one
  commit holding `files` of it, made through a private index so no hook runs. The commit's
  subject and approval rule are the request's `:why` and `:rule`, a red main's by default.
  """
  @spec prepare(Path.t(), map(), (map() -> map())) :: {:ok, String.t()} | {:error, term()}
  def prepare(root, request, files \\ &files/1) do
    branch = "repair/" <> request.change

    with {:ok, head} <- Git.run(root, ["rev-parse", request.base <> "^{commit}"]),
         {:ok, tree} <- Git.run(root, ["ls-tree", "-r", "--name-only", head]),
         request =
           Map.merge(
             %{schema: schema(root, head), tracked: MapSet.new(String.split(tree, "\n"))},
             request
           ),
         {:ok, _} <- branch(root, branch, head, files.(request), message(request)),
         do: {:ok, branch}
  end

  # The schema the product names in `openspec/config.yaml` at `head`: a change whose
  # `skip_specs` names a schema the product does not know fails
  # `openspec validate --strict`, and preflight refuses its start.
  defp schema(root, head) do
    with {:ok, body} <- Git.run(root, ["show", head <> ":openspec/config.yaml"]),
         [_, name] <- Regex.run(~r/^schema:\s*"?([A-Za-z0-9_.-]+)"?\s*$/m, body) do
      name
    else
      _ -> "lagrange"
    end
  end

  defp units do
    path = String.to_charlist(Lagrange.Env.get("PATH", ""))

    if :os.find_executable(~c"systemd-run", path),
      do: :ok,
      else: {:error, "no systemd-run on this host, so no repair session starts"}
  end

  @doc """
  The files of the generated repair change of `request`, by path; its
  `.openspec.yaml` names `request`'s `:schema` (`prepare/2` reads the
  product's `openspec/config.yaml`), else `lagrange`, and its log text names
  each file of `:tracked`, the base head's paths, by its repository path. It holds no
  `contract.yaml`, a path the session's `readonly` guard holds
  (`coding-loop/FR-10025`).
  """
  @spec files(map()) :: %{String.t() => String.t()}
  def files(request) do
    dir = "openspec/changes/" <> request.change
    sha = request.sha

    %{
      (dir <> "/.openspec.yaml") => metadata(request, "coupled"),
      (dir <> "/proposal.md") =>
        "## Why\n\nThe proof of main at `#{sha}` failed (log `#{log_path(request.log)}`). " <>
          "The loop repairs a red main forward by itself (`coding-loop/FR-2231`)." <>
          culprit_text(request) <>
          "\n\n" <>
          "## What Changes\n\n- Fix forward what the proof's log names, so the next proof of main is green.\n",
      (dir <> "/tasks.md") =>
        "## 1. Repair\n\n- [ ] 1.1 Make main green again: the proof of `#{sha}` failed. " <>
          "Fix forward the cause the log names; never skip, quarantine or exclude a test, " <>
          "and never raise a timeout. Log: `#{log_path(request.log)}`." <>
          culprit_text(request) <>
          "\n\n" <>
          indent(log_tail(request.log, request[:tracked] || MapSet.new())) <> "\n"
    }
  end

  @doc "The `.openspec.yaml` of a generated repair change of blast radius `radius`."
  @spec metadata(map(), String.t()) :: String.t()
  def metadata(request, radius) do
    "schema: #{request[:schema] || "lagrange"}\nstatus: approved\nlevel: platform\n" <>
      "blast_radius: #{radius}\nskip_specs: true\n"
  end

  # coding-loop/FR-10023: the culprit the check's bisect named, never reverted.
  defp culprit_text(%{culprit: commit} = request) when is_binary(commit) do
    changes = request[:culprit_changes] || []
    of = if changes == [], do: "", else: " of `#{Enum.join(changes, "`, `")}`"

    " The check's bisect names the culprit commit `#{commit}`#{of} (`deployment/FR-9181`): " <>
      "fix forward in its change; never revert it."
  end

  defp culprit_text(_request), do: ""

  defp log_tail(log, tracked) do
    case read_tail(log_path(log)) do
      {:ok, text} ->
        text = text |> String.replace(@ansi, "") |> repository_paths(tracked)
        lines = text |> String.split("\n", trim: true) |> Enum.take(-@tail)
        lines = Enum.map(lines, &String.slice(&1, 0, @line))
        failing(text, tracked) <> "The log's last lines:\n\n" <> tail_bytes(lines)

      {:error, reason} ->
        "The log cannot be read here: #{:file.format_error(reason)}; read it on the proving host."
    end
  end

  # The proving checkout's absolute path of a tracked file, as the repository's path of it.
  defp repository_paths(text, tracked) do
    Regex.replace(~r{/[\w.@+/-]+}, text, fn path ->
      parts = path |> String.split("/") |> tl()

      parts
      |> Stream.iterate(&tl/1)
      |> Enum.take(length(parts))
      |> Enum.map(&Enum.join(&1, "/"))
      |> Enum.find(path, &(&1 in tracked))
    end)
  end

  defp failing(text, tracked) do
    files =
      for [file] <- Regex.scan(~r{[\w./-]+_test\.exs}, text),
          file in tracked,
          uniq: true,
          do: file

    case Enum.split(files, @named) do
      {[], []} ->
        ""

      {files, []} ->
        "Failing test files: `#{Enum.join(files, "`, `")}`.\n\n"

      {files, more} ->
        "Failing test files: `#{Enum.join(files, "`, `")}` and #{length(more)} more in the log.\n\n"
    end
  end

  defp log_path(log), do: log |> String.split() |> List.first() |> to_string()

  defp read_tail(path) do
    with {:ok, io} <- File.open(path, [:read, :binary]) do
      try do
        with {:ok, size} <- :file.position(io, :eof),
             {:ok, _} <- :file.position(io, max(size - @window, 0)) do
          case IO.binread(io, @window) do
            data when is_binary(data) -> {:ok, String.replace_invalid(data)}
            _ -> {:ok, ""}
          end
        end
      after
        File.close(io)
      end
    end
  end

  # Whole lines only: a path cut in half names no file.
  defp tail_bytes(lines) do
    lines
    |> Enum.reverse()
    |> Enum.reduce_while({[], @bytes}, fn line, {kept, room} ->
      room = room - byte_size(line) - 1
      if room >= 0, do: {:cont, {[line | kept], room}}, else: {:halt, {kept, room}}
    end)
    |> elem(0)
    |> Enum.join("\n")
  end

  defp indent(text), do: text |> String.split("\n") |> Enum.map_join("\n", &("  " <> &1))

  # Commits `files` over `head` to `branch` through a private index, running no hook.
  defp branch(root, branch, head, files, message) do
    Gatehouse.TempPath.with_path("main-repair", fn index ->
      env = [{"GIT_INDEX_FILE", index}]

      with {:ok, _} <- Git.run(root, ["read-tree", head], env: env),
           :ok <- add(root, files, env),
           {:ok, tree} <- Git.run(root, ["write-tree"], env: env),
           {:ok, commit} <-
             Git.run(
               root,
               ["commit-tree", String.trim(tree), "-p", head, "-m", message],
               env: env
             ) do
        Git.run(root, ["update-ref", "refs/heads/" <> branch, String.trim(commit)])
      end
    end)
  end

  defp add(root, files, env) do
    Enum.reduce_while(files, :ok, fn {path, body}, :ok ->
      tmp = Gatehouse.TempPath.path("main-repair-blob")
      File.write!(tmp, body)

      result =
        with {:ok, blob} <- Git.run(root, ["hash-object", "-w", tmp]),
             {:ok, _} <-
               Git.run(
                 root,
                 [
                   "update-index",
                   "--add",
                   "--cacheinfo",
                   "100644," <> String.trim(blob) <> "," <> path
                 ],
                 env: env
               ),
             do: :ok

      File.rm(tmp)
      if result == :ok, do: {:cont, :ok}, else: {:halt, result}
    end)
  end

  defp message(request) do
    "Open #{request.change} to #{request[:why] || "repair a red main"}\n\n" <>
      "Approved-By: runner\nApproval-Rule: #{request[:rule] || "coding-loop/FR-2231"}\n"
  end
end
