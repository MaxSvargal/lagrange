defmodule Lagrange.Loop.Invariants do
  @moduledoc """
  The invariant checker of the loop host (`coding-loop/FR-1956`): the
  collector's heartbeat, the person channel an unread alert reaches, and the
  checks, bounds and heals of design D2. Its state between passes is one
  settings row, `invariants:<repo>`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Inbox, Sessions}
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.{Event, Hold, Item, Loop, Setting, TaskRun}

  @heartbeat_s 600
  @unread_s 30 * 60
  @read "inbox_read:"
  @state "invariants:"

  @type finding :: %{
          required(:key) => String.t(),
          required(:cause) => String.t(),
          required(:evidence) => String.t(),
          required(:act) => String.t(),
          optional(:person) => true
        }

  @doc "Records that the inbox of `root`'s repository was read at `at`."
  @spec read!(Path.t(), DateTime.t()) :: :ok
  def read!(root, at \\ DateTime.utc_now()) do
    Ash.create!(Setting, %{key: @read <> Repository.name(root), value: DateTime.to_iso8601(at)},
      action: :put
    )

    :ok
  end

  @doc "The last inbox read of the repository `repo`, or `nil`."
  @spec last_read(String.t()) :: DateTime.t() | nil
  def last_read(repo) do
    with %{value: value} <- setting(@read <> repo),
         {:ok, at, _} <- DateTime.from_iso8601(value) do
      at
    else
      _ -> nil
    end
  end

  @doc """
  The person alert of a heartbeat at `path` older than 10 minutes at `now`,
  or of none. The file holds the Unix time it was written; an unreadable
  time falls back to the file's mtime.
  """
  @spec heartbeat(Path.t(), String.t(), DateTime.t()) :: [finding()]
  def heartbeat(path, host, now) do
    case written(path) do
      nil ->
        [beat(host, path, "#{host} has no heartbeat at #{path}")]

      at ->
        age = DateTime.diff(now, at)

        if age > @heartbeat_s,
          do: [beat(host, path, "the heartbeat of #{host} is #{div(age, 60)} min old")],
          else: []
    end
  end

  defp beat(host, path, cause) do
    %{
      key: "heartbeat:" <> host,
      cause: cause <> ", over the bound of #{div(@heartbeat_s, 60)} min",
      evidence: path,
      act: "read `systemctl status lagrange-health.timer` on #{host} and start it again",
      person: true
    }
  end

  defp written(path) do
    with {:ok, text} <- File.read(path),
         {epoch, _} <- Integer.parse(String.trim(text)),
         {:ok, at} <- DateTime.from_unix(epoch) do
      at
    else
      _ ->
        case File.stat(path, time: :posix) do
          {:ok, %{mtime: mtime}} -> DateTime.from_unix!(mtime)
          _ -> nil
        end
    end
  end

  @doc """
  Writes to the person channel `channel` each open alert of `repo` raised
  30 minutes or more before `now` that no inbox read returned since it was
  raised, once per item, and each finding marked `person` among `opened`.
  The keys written.
  """
  @spec route(String.t(), [finding()], DateTime.t(), (String.t() -> term())) :: [String.t()]
  def route(repo, opened, now, channel) do
    direct = for f <- opened, f[:person], do: send_person(channel, f.key, f.cause, f.evidence)
    read = last_read(Repository.name(repo))

    unread =
      for item <- Inbox.rows(repo),
          item.kind == "alert",
          is_nil(item.data["person_at"]),
          DateTime.diff(now, item.inserted_at) >= @unread_s,
          read == nil or DateTime.before?(read, item.inserted_at) do
        Ash.update!(
          item,
          %{data: Map.put(item.data, "person_at", DateTime.to_iso8601(now))},
          action: :fold
        )

        send_person(
          channel,
          item.key,
          "unread for #{div(DateTime.diff(now, item.inserted_at), 60)} min: #{item.reason}",
          item.evidence
        )
      end

    direct ++ unread
  end

  defp send_person(channel, key, cause, evidence) do
    channel.("#{key}: #{cause} (#{evidence})")
    key
  end

  @doc """
  The person channel: the command `LAGRANGE_ALERT_COMMAND` names, given the
  message on its standard input, else a line appended to `person.txt` in
  `dir`.
  """
  @spec channel(Path.t() | nil) :: (String.t() -> :ok)
  def channel(dir) do
    case Lagrange.Env.get("LAGRANGE_ALERT_COMMAND") do
      cmd when is_binary(cmd) and cmd != "" -> &command(cmd, &1)
      _ -> &append(Path.join(dir || System.tmp_dir!(), "person.txt"), &1)
    end
  end

  defp command(cmd, message) do
    file = Path.join(System.tmp_dir!(), "loop-person-#{System.unique_integer([:positive])}.txt")
    File.write!(file, message <> "\n")

    System.cmd("sh", ["-c", "( #{cmd} ) < \"$LOOP_PERSON_INPUT\""],
      env: [{"LOOP_PERSON_INPUT", file}],
      stderr_to_stdout: true
    )

    File.rm(file)
    :ok
  end

  defp append(path, message) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "#{DateTime.to_iso8601(DateTime.utc_now())}\t#{message}\n", [:append])
    :ok
  end

  @doc """
  The checks of one pass for the repository `repo` (design D2), each run
  with its heal unless `opts[:heal]` is false. Options: `:units` (the
  collector's directory), `:now`, `:systemctl` (`fn verb, scope, unit`),
  `:build` (`fn scope, unit`), `:git_children` (`fn scope, unit -> [command]`,
  the git processes a heal lets finish before it stops the unit), `:sleep`,
  and the inputs each check names.
  """
  @spec findings(String.t(), keyword()) :: [finding()]
  def findings(repo, opts) do
    now = opts[:now] || DateTime.utc_now()
    state = state(repo)
    {progress, state} = progress(opts[:units], repo, now, state, opts)
    {idle, state} = idle(repo, now, state, opts)
    {disk, state} = disk(repo, state, opts)
    {claims, state} = claims(repo, now, state, opts)
    put_state(repo, state)

    progress ++
      idle ++
      disk ++
      leases(repo, now, opts) ++
      claims ++
      holds(repo, now, opts) ++
      main(repo, opts[:mains] || [], now) ++
      asks(repo, now, opts) ++
      sessions(now, opts[:sessions] || []) ++
      agents_host(opts[:agents_builds])
  end

  @idle_s 15 * 60
  @free_seats 2

  @doc """
  `coding-loop/FR-1960` I5: while `opts[:runnable]` (`fn -> [change]`)
  names approved work that could start and `opts[:seats]` (`fn -> free
  check-host seats`) reads #{@free_seats} or more, or `opts[:slots]` (`fn ->
  free loop slots`) one or more, for 15 minutes, `opts[:start]` (`fn
  change`) starts the first change, routed to the check host, and one
  `idle:178` event records it. The idle time is kept in `state`.
  """
  @spec idle(String.t(), DateTime.t(), map(), keyword()) :: {[finding()], map()}
  def idle(repo, now, state, opts) do
    runnable = call(opts[:runnable], [])
    seats = if runnable == [], do: 0, else: call(opts[:seats], 0)
    slots = if runnable == [], do: 0, else: call(opts[:slots], 0)

    cond do
      runnable == [] or (seats < @free_seats and slots < 1) ->
        {[], Map.delete(state, "idle_since")}

      since = since(state["idle_since"]) ->
        if DateTime.diff(now, since) >= @idle_s,
          do:
            {idle_start(repo, hd(runnable), seats, slots, since, now, opts),
             Map.delete(state, "idle_since")},
          else: {[], state}

      true ->
        {[], Map.put(state, "idle_since", DateTime.to_iso8601(now))}
    end
  end

  defp idle_start(repo, change, seats, slots, since, now, opts) do
    minutes = div(DateTime.diff(now, since), 60)
    heal? = Keyword.get(opts, :heal, true) and is_function(opts[:start], 1)
    if heal?, do: opts[:start].(change)

    record(repo, "idle:178", %{
      "change" => change,
      "seats" => seats,
      "slots" => slots,
      "minutes" => minutes,
      "started" => heal?
    })

    [
      %{
        key: "idle:178:" <> repo,
        cause:
          "#{change} could start for #{minutes} min while #{seats} check-host seats and #{slots} loop slots were free",
        evidence: "the idle:178 event of #{repo}",
        act: if(heal?, do: "none: the checker started #{change}", else: "start #{change}")
      }
    ]
  end

  defp call(nil, default), do: default
  defp call(fun, _default), do: fun.()

  defp since(nil), do: nil

  defp since(iso) do
    case DateTime.from_iso8601(iso) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  @margin_percent 12
  @disk_heals 2

  @doc """
  `coding-loop/FR-1960` I10: each path of `opts[:disk]` whose file system
  has under #{@margin_percent} % free gets the sweep `opts[:sweep]` (`fn
  path`, default the worktree sweep unit) at most twice per incident; then
  the alert goes to the person.
  """
  @spec disk(String.t(), map(), keyword()) :: {[finding()], map()}
  def disk(repo, state, opts) do
    df = opts[:df] || (&Lagrange.Loop.HealthPass.df/1)
    sweep = opts[:sweep] || (&sweep/1)
    heals = state["disk_heals"] || %{}

    low =
      for path <- opts[:disk] || [],
          {:ok, free, total} <- [df.(path)],
          total > 0,
          percent = Float.round(free * 100 / total, 1),
          percent < @margin_percent,
          do: {path, percent}

    {findings, heals} =
      Enum.map_reduce(low, Map.take(heals, Enum.map(low, &elem(&1, 0))), fn {path, percent},
                                                                            heals ->
        done = heals[path] || 0
        heal? = done < @disk_heals and Keyword.get(opts, :heal, true)

        if heal? do
          record(repo, "heal", %{"disk" => path, "step" => "start"})

          record(repo, "heal", %{
            "disk" => path,
            "step" => "result",
            "result" => inspect(sweep.(path))
          })
        end

        finding = %{
          key: "disk:margin:" <> path,
          cause: "#{path} has #{percent}% free, under the margin of #{@margin_percent}%",
          evidence: "df -Pk #{path}",
          act:
            if(heal?,
              do: "none: the checker ran the worktree sweep (#{done + 1} of #{@disk_heals})",
              else:
                "the sweeps did not free enough: remove what `lagrange-worktree-sweep` reports kept"
            )
        }

        if heal?,
          do: {finding, Map.put(heals, path, done + 1)},
          else: {Map.put(finding, :person, true), heals}
      end)

    {findings, Map.put(state, "disk_heals", heals)}
  end

  defp sweep(_path),
    do:
      System.cmd("systemctl", ["start", "--no-block", "lagrange-worktree-sweep.service"],
        stderr_to_stdout: true
      )

  @ask_s 4 * 60 * 60
  @orphan_s 60 * 60
  @ask_kinds ["raised", "ask", "change_request"]

  @doc """
  `coding-loop/FR-1960` I8: an open ask item of `repo` whose loop ended over
  an hour before `now` is closed with a notice naming the loop; one older
  than four hours that no person holds yet is escalated to the person. The
  item's loop is its data's `loop`, else the loop of its data's `run`.
  """
  @spec asks(String.t(), DateTime.t(), keyword()) :: [finding()]
  def asks(repo, now, opts \\ []) do
    heal? = Keyword.get(opts, :heal, true)

    for item <- Item |> Ash.Query.filter(is_nil(closed_at) and kind in ^@ask_kinds) |> Ash.read!(),
        item.repo_root == repo or Repository.name(item.repo_root) == repo,
        finding <- ask(item, ask_loop(item), now, heal?),
        do: finding
  end

  defp ask(item, %{finished_at: %DateTime{} = ended, outcome: outcome} = loop, now, heal?)
       when outcome not in [nil, :running, :waiting] do
    if DateTime.diff(now, ended) >= @orphan_s do
      notice =
        "closed: its loop #{short(loop.id)} ended #{loop.outcome} at #{DateTime.to_iso8601(ended)}, so no run takes the answer"

      if heal? do
        Ash.update!(item, %{data: Map.put(item.data, "notice", notice)}, action: :fold)
        Ash.update!(item, %{}, action: :close)

        Inbox.open(item.repo_root, %{
          kind: "notice",
          addressee: item.addressee,
          change: item.change,
          task: item.task,
          reason: "the ask \"#{String.slice(item.reason, 0, 120)}\" was #{notice}",
          evidence: "mix lagrange.loop log #{short(loop.id)}",
          key: "ask:closed:" <> item.id
        })
      end

      [
        %{
          key: "ask:orphan:" <> item.id,
          cause:
            "the ask of #{item.change} #{item.task} outlived its loop #{short(loop.id)} by #{div(DateTime.diff(now, ended), 60)} min",
          evidence: "mix lagrange.loop log #{short(loop.id)}",
          act: if(heal?, do: "none: the checker closed it with a notice", else: "close it")
        }
      ]
    else
      []
    end
  end

  defp ask(item, _loop, now, heal?) do
    if item.addressee != "person" and DateTime.diff(now, item.inserted_at) >= @ask_s do
      if heal?, do: Ash.update!(item, %{}, action: :escalate)

      [
        %{
          key: "ask:overdue:" <> item.id,
          cause:
            "the ask of #{item.change} #{item.task} for #{item.addressee} is #{div(DateTime.diff(now, item.inserted_at), 3600)} h old: #{String.slice(item.reason, 0, 160)}",
          evidence: "mix lagrange.loop inbox",
          act:
            if(heal?, do: "the person answers it: the checker escalated it", else: "escalate it")
        }
      ]
    else
      []
    end
  end

  defp ask_loop(%{data: %{"loop" => id}}) when is_binary(id),
    do: Ash.get!(Loop, id, error?: false)

  defp ask_loop(%{data: %{"run" => id}}) when is_binary(id) do
    case Ash.get(TaskRun, id) do
      {:ok, %{loop_id: loop}} when is_binary(loop) -> Ash.get!(Loop, loop, error?: false)
      _ -> nil
    end
  end

  defp ask_loop(_item), do: nil

  @resumed_s 10 * 60

  @doc """
  `coding-loop/FR-1960` I9: one `session:stopped` alert per recorded session
  whose log ends on a limit line whose reset passed over 10 minutes before
  `now` with no resume marker after it. `seams` are those of
  `Lagrange.Loop.Sessions.pass/1`.
  """
  @spec sessions(DateTime.t(), keyword()) :: [finding()]
  def sessions(now, seams) do
    for {r, line, reset} <- Sessions.stopped(Keyword.put(seams, :now, now)),
        DateTime.diff(now, reset) >= @resumed_s do
      %{
        key: "session:stopped:" <> r["id"],
        cause:
          "the #{r["kind"]} session #{r["id"]} on #{r["account"]} stopped (#{line}); its reset was #{div(DateTime.diff(now, reset), 60)} min ago and no resume followed",
        evidence: r["log"],
        act:
          "resume it with claude -p --resume #{r["id"]} in #{r["cwd"]}, or continue it on an account with room"
      }
    end
  end

  @doc """
  `coding-loop/FR-1960` I6: one alert per build or test that `builds`
  (`fn -> [command line]`) finds on the agents host.
  """
  @spec agents_host((-> [String.t()]) | nil) :: [finding()]
  def agents_host(nil), do: []

  def agents_host(builds) do
    for line <- builds.() do
      %{
        key: "agents-host:build:#{:erlang.phash2(line)}",
        cause: "a build or test runs on the agents host: #{String.slice(line, 0, 160)}",
        evidence: "ps -eo args on the agents host",
        act: "route it to the check host 178 and stop it here"
      }
    end
  end

  @prove_s 60 * 60
  @revert_s 2 * 60 * 60

  @doc """
  `coding-loop/FR-1959`: for each repository of `mains`, a map with `repo`,
  `tip`, `landed_at`, `green`, `owner` and `prove` (`nil` or a map with
  `tip`, `state` `:running`, `:red` or `:green`, `started_at` and `step`),
  raises `main:red` on a red prove of the tip (placing the hold
  `landing:<repo>` and opening one fix item for the owner), and
  `main:unproven` when the tip landed over 60 minutes ago, green is not the
  tip and no prove of the tip younger than 60 minutes runs.
  """
  @spec main(String.t(), [map()], DateTime.t()) :: [finding()]
  def main(repo, mains, now) do
    for m <- mains,
        m.green != m.tip,
        finding <- main_finding(repo, m, m[:prove], now),
        do: finding
  end

  defp main_finding(repo, %{tip: tip} = m, %{tip: tip, state: :red} = prove, now) do
    owner = m[:owner] || "orchestrator"
    target = "landing:" <> m.repo

    unless Hold
           |> Ash.Query.for_read(:active)
           |> Ash.Query.filter(target == ^target)
           |> Ash.exists?() do
      Ash.create!(
        Hold,
        %{
          repo_root: repo,
          repo: m.repo,
          target: target,
          reason: "main #{short(tip)} of #{m.repo} is red at #{prove[:step]}",
          by: owner,
          lifts: "a green prove of main",
          until: DateTime.add(now, @revert_s)
        },
        action: :place
      )
    end

    Inbox.open(repo, %{
      kind: "fix",
      addressee: owner,
      reason: "main #{short(tip)} of #{m.repo} is red at #{prove[:step]}: fix it forward",
      evidence: "the prove of #{tip}",
      key: "main:red:" <> tip,
      data: %{"repo" => m.repo, "tip" => tip, "step" => prove[:step]}
    })

    [
      %{
        key: "main:red:" <> m.repo,
        cause: "the full prove of main #{short(tip)} of #{m.repo} is red at #{prove[:step]}",
        evidence: "the prove of #{tip}",
        act: "landings on #{m.repo} stop until main is green; #{owner} fixes it forward"
      }
    ]
  end

  defp main_finding(_repo, m, prove, now) do
    proving =
      match?(%{state: :running}, prove) and prove.tip == m.tip and
        DateTime.diff(now, prove.started_at) < @prove_s

    if not proving and DateTime.diff(now, m.landed_at) > @prove_s do
      [
        %{
          key: "main:unproven:" <> m.repo,
          cause:
            "main #{short(m.tip)} of #{m.repo} landed #{div(DateTime.diff(now, m.landed_at), 60)} min ago and no full prove of it runs; green is #{short(m.green)}",
          evidence: "git rev-parse main green",
          act: "start a full prove of #{short(m.tip)} on a reserved seat"
        }
      ]
    else
      []
    end
  end

  defp short(nil), do: "none"
  defp short(sha), do: String.slice(sha, 0, 10)

  @doc """
  The `main/3` input of each bare mirror of `mirrors`: its main tip, its
  green ref, the time main moved to the tip (its reflog, else the tip's
  committer time) and the newest prove `lagrange-green` left there:
  `lagrange-green-full` (`SHA passed` or `SHA failed LOG`) and, while it
  runs, `lagrange-green.lock.d`. A mirror with no main is left out.
  """
  @spec mains([Path.t()]) :: [map()]
  def mains(mirrors) do
    for mirror <- mirrors,
        {:ok, tip} <- [
          bare(mirror, ["rev-parse", "--verify", "-q", "refs/heads/main"])
        ] do
      landed = landed_at(mirror, tip)

      %{
        repo: mirror |> Path.basename() |> Path.rootname(".git"),
        tip: tip,
        green: ok(bare(mirror, ["rev-parse", "--verify", "-q", "refs/heads/green"])),
        landed_at: landed,
        owner: nil,
        prove: prove(mirror, tip, landed)
      }
    end
  end

  defp bare(mirror, args), do: Lagrange.Loop.Git.run(mirror, ["--git-dir=." | args])

  defp ok({:ok, out}) when out != "", do: out
  defp ok(_), do: nil

  defp landed_at(mirror, tip) do
    [["log", "-g", "-1", "--format=%ct", "refs/heads/main"], ["log", "-1", "--format=%ct", tip]]
    |> Enum.find_value(fn args ->
      with {:ok, out} <- bare(mirror, args),
           {epoch, ""} <- Integer.parse(out) do
        DateTime.from_unix!(epoch)
      else
        _ -> nil
      end
    end)
    |> Kernel.||(DateTime.utc_now())
  end

  defp prove(mirror, tip, landed) do
    lock = Path.join(mirror, "lagrange-green.lock.d")
    full = Path.join(mirror, "lagrange-green-full")

    case {File.stat(lock, time: :posix), File.read(full)} do
      {{:ok, %{mtime: mtime}}, _} ->
        started = DateTime.from_unix!(mtime)

        %{
          tip: if(DateTime.before?(started, landed), do: nil, else: tip),
          state: :running,
          started_at: started
        }

      {_, {:ok, text}} ->
        {:ok, %{mtime: mtime}} = File.stat(full, time: :posix)

        case String.split(String.trim(text), "\t", parts: 2) do
          [sha, "passed"] ->
            %{tip: sha, state: :green, started_at: DateTime.from_unix!(mtime)}

          [sha, "failed" <> log] ->
            %{
              tip: sha,
              state: :red,
              started_at: DateTime.from_unix!(mtime),
              step: String.trim(log)
            }

          _ ->
            nil
        end

      _ ->
        nil
    end
  end

  @doc """
  `coding-loop/FR-1958`: each active hold of `repo` whose `check` names a
  check of `opts[:checks]` (name to a zero-arity function) that passes is
  lifted with a `lifted` event naming the check; each other hold past its
  `until` opens one `hold:overdue` item for its `by`. The overdue holds as
  findings.
  """
  @spec holds(String.t(), DateTime.t(), keyword()) :: [finding()]
  def holds(repo, now, opts \\ []) do
    checks = opts[:checks] || %{}

    for hold <- Hold |> Ash.Query.for_read(:active) |> Ash.read!(),
        hold.repo_root in [nil, repo] or Repository.name(hold.repo_root) == repo,
        finding <- hold(repo, hold, now, checks[hold.check], Keyword.get(opts, :heal, true)),
        do: finding
  end

  defp hold(repo, hold, now, check, heal?) do
    cond do
      check && heal? && check.() ->
        Ash.update!(hold, %{lifted_by: "check:" <> hold.check}, action: :lift)

        Ash.create!(
          Event,
          %{
            repo_root: repo,
            kind: "lifted",
            data: %{"hold" => hold.target, "check" => hold.check}
          },
          action: :record
        )

        []

      hold.until && DateTime.after?(now, hold.until) ->
        until = DateTime.to_iso8601(hold.until)

        Inbox.open(repo, %{
          kind: "hold:overdue",
          addressee: hold.by,
          reason:
            "the hold #{hold.target} by #{hold.by} passed its time #{until}: #{hold.reason}",
          evidence: "mix lagrange.loop status",
          key: "hold:overdue:" <> hold.id,
          data: %{"hold" => hold.id, "target" => hold.target}
        })

        [
          %{
            key: "hold:overdue:" <> hold.target,
            cause: "the hold #{hold.target} by #{hold.by} is past its time #{until}",
            evidence: "mix lagrange.loop status",
            act: "#{hold.by}: lift it (`#{hold.lifts}`) or set a new time"
          }
        ]

      true ->
        []
    end
  end

  @lease_s 30 * 60

  @doc """
  `coding-loop/FR-1957`: the locks of each live loop of `repo` whose running
  run wrote no event for 30 minutes are released, the run parked as
  `harness`, and one `lease:expired` event names both. The released locks
  as findings.
  """
  @spec leases(String.t(), DateTime.t(), keyword()) :: [finding()]
  def leases(repo, now, opts \\ []) do
    for loop <- Loop |> Ash.Query.filter(is_nil(outcome)) |> Ash.read!(),
        loop.locks != [],
        loop.repo_root == repo or Repository.name(loop.repo_root) == repo,
        run <-
          TaskRun |> Ash.Query.filter(loop_id == ^loop.id and state == :running) |> Ash.read!(),
        newest = newest(run),
        DateTime.diff(now, newest) >= @lease_s do
      expire(loop, run, newest, Keyword.get(opts, :heal, true))
    end
  end

  defp newest(run) do
    Event
    |> Ash.Query.filter(task_run_id == ^run.id)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> case do
      [event] -> event.inserted_at
      [] -> run.inserted_at
    end
  end

  defp expire(loop, run, newest, heal?) do
    locks = Enum.join(loop.locks, ", ")
    since = DateTime.to_iso8601(newest)

    if heal? do
      Ash.update!(loop, %{}, action: :unlock)

      Ash.update!(
        run,
        %{
          ask:
            "the machine released #{locks}: run #{String.slice(run.id, 0, 8)} wrote no event since #{since}, past its lease of #{div(@lease_s, 60)} min",
          kind: "harness"
        },
        action: :park
      )

      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          task_run_id: run.id,
          repo_root: run.repo_root,
          change: run.change,
          task: run.task,
          kind: "lease:expired",
          data: %{"locks" => loop.locks, "run" => run.id, "since" => since}
        },
        action: :record
      )
    end

    %{
      key: "lease:#{run.id}",
      cause:
        "run #{String.slice(run.id, 0, 8)} of #{run.change} #{run.task} held #{locks} with no event since #{since}",
      evidence: "mix lagrange.loop log #{String.slice(loop.id, 0, 8)}",
      act:
        if(heal?,
          do: "none: the locks are released and the run parked as harness",
          else: "release the locks"
        )
    }
  end

  @doc """
  `coding-loop/FR-1957` I3: each loop claim of `opts[:claims]` (`fn ->
  %{change => holder}`, as `Lagrange.Loop.Claims.read/1` gives it) whose
  change wrote no event for 30 minutes since the claim was first seen is
  released through `opts[:release]` (`fn change, holder`), the change's
  running run parked as `harness`, and one `lease:expired` event names
  both. A lane's claim keeps its own lapse. The first-seen times are kept
  in `state`.
  """
  @spec claims(String.t(), DateTime.t(), map(), keyword()) :: {[finding()], map()}
  def claims(repo, now, state, opts) do
    claims = call(opts[:claims], %{})
    seen = state["claims"] || %{}

    seen =
      for {change, "loop:" <> _} <- claims,
          into: %{},
          do: {change, seen[change] || DateTime.to_iso8601(now)}

    expired =
      for {change, first} <- seen,
          since = claim_progress(repo, change, since(first) || now),
          DateTime.diff(now, since) >= @lease_s,
          do: {change, since}

    findings =
      for {change, since} <- expired,
          do: release_claim(repo, change, claims[change], since, opts)

    {findings, Map.put(state, "claims", Map.drop(seen, Enum.map(expired, &elem(&1, 0))))}
  end

  defp claim_progress(repo, change, first) do
    Event
    |> Ash.Query.filter(change == ^change and inserted_at > ^first)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.read!()
    |> Enum.find_value(first, &(ours?(&1.repo_root, repo) && &1.inserted_at))
  end

  defp ours?(root, repo), do: root == repo or (is_binary(root) and Repository.name(root) == repo)

  defp release_claim(repo, change, holder, since, opts) do
    heal? = Keyword.get(opts, :heal, true) and is_function(opts[:release], 2)
    at = DateTime.to_iso8601(since)
    why = "the claim on #{change} by #{holder} saw no event since #{at}"

    if heal? do
      opts[:release].(change, holder)

      runs =
        TaskRun
        |> Ash.Query.filter(change == ^change and state == :running)
        |> Ash.read!()
        |> Enum.filter(&ours?(&1.repo_root, repo))

      for run <- runs do
        Ash.update!(
          run,
          %{
            ask: "the machine released #{why}, past its lease of #{div(@lease_s, 60)} min",
            kind: "harness"
          },
          action: :park
        )
      end

      Ash.create!(
        Event,
        %{
          repo_root: repo,
          change: change,
          kind: "lease:expired",
          data: %{
            "claim" => change,
            "holder" => holder,
            "runs" => Enum.map(runs, & &1.id),
            "since" => at
          }
        },
        action: :record
      )
    end

    %{
      key: "lease:claim:#{change}",
      cause: why,
      evidence: "mix lagrange.loop claims",
      act:
        if(heal?,
          do: "none: the claim is released and its run parked as harness",
          else: "release the claim on #{change}"
        )
    }
  end

  @restart_rise 3
  @window_s 15 * 60
  @quiet_s 30 * 60
  @heals 2

  # `coding-loop/FR-1957`: `units-SCOPE.txt` holds `UNIT NRESTARTS LAST LINE` per
  # active loop, run or answer unit, LAST the Unix time of its newest journal
  # line and LINE its last error line.
  defp progress(nil, _repo, _now, state, _opts), do: {[], state}

  defp progress(dir, repo, now, state, opts) do
    units = units(dir)
    epoch = DateTime.to_unix(now)

    samples =
      for {id, %{n: n}} <- units, into: %{} do
        kept =
          for [t, m] <- get_in(state, ["restarts", id]) || [],
              t >= epoch - @window_s - 60,
              do: [t, m]

        {id, kept ++ [[epoch, n]]}
      end

    stuck =
      for {id, unit} <- units,
          unit =
            Map.merge(unit, %{
              run: run_unit?(unit.unit),
              rise: unit.n - (samples[id] |> Enum.map(&List.last/1) |> Enum.min()),
              quiet: not run_unit?(unit.unit) and unit.last > 0 and epoch - unit.last >= @quiet_s
            }),
          unit.rise >= @restart_rise or unit.quiet,
          do: {id, unit}

    heals = Map.take(state["heals"] || %{}, Enum.map(stuck, &elem(&1, 0)))

    {findings, heals} =
      Enum.map_reduce(stuck, heals, fn {id, unit}, heals ->
        done = heals[id] || 0

        cond do
          unit.run ->
            {stuck_finding(unit, done, :run), heals}

          done < @heals and Keyword.get(opts, :heal, true) ->
            heal(repo, unit, opts)
            {stuck_finding(unit, done + 1, false), Map.put(heals, id, done + 1)}

          true ->
            {stuck_finding(unit, done, true), heals}
        end
      end)

    {findings, state |> Map.put("restarts", samples) |> Map.put("heals", heals)}
  end

  defp units(dir) do
    for file <- Path.wildcard(Path.join(dir, "units-*.txt")),
        "units-" <> scope <- [Path.basename(file, ".txt")],
        line <- file |> File.read!() |> String.split("\n", trim: true),
        [unit, n, last | rest] <- [String.split(line, " ", parts: 4)],
        {n, ""} <- [Integer.parse(n)],
        {last, ""} <- [Integer.parse(last)],
        into: %{} do
      {"#{scope}:#{unit}",
       %{scope: scope, unit: unit, n: n, last: last, line: Enum.join(rest), file: file}}
    end
  end

  @stop_timeout_ms 90_000
  @settle_poll_ms 5_000

  # The unit's git children (a push, a fetch) finish before the stop, up to the
  # unit's stop timeout, so a heal never cuts a push in half.
  defp settle(unit, opts, waited \\ 0) do
    children = (opts[:git_children] || (&git_children/2)).(unit.scope, unit.unit)

    if children != [] and waited < @stop_timeout_ms do
      (opts[:sleep] || (&Process.sleep/1)).(@settle_poll_ms)
      settle(unit, opts, waited + @settle_poll_ms)
    else
      waited
    end
  end

  defp git_children(scope, unit) do
    with systemctl when is_binary(systemctl) <- System.find_executable("systemctl"),
         {group, 0} <-
           System.cmd(
             systemctl,
             ["--user", "-M", scope <> "@", "show", "-p", "ControlGroup", "--value", unit],
             stderr_to_stdout: true
           ),
         "/" <> _ = group <- String.trim(group),
         {:ok, pids} <- File.read(Path.join(["/sys/fs/cgroup", group, "cgroup.procs"])) do
      for pid <- String.split(pids),
          {:ok, cmdline} <- [File.read("/proc/#{pid}/cmdline")],
          [command | _] = args <- [String.split(cmdline, <<0>>, trim: true)],
          Path.basename(command) == "git",
          do: Enum.join(args, " ")
    else
      _ -> []
    end
  end

  defp heal(repo, unit, opts) do
    systemctl = opts[:systemctl] || (&systemctl/3)
    build = opts[:build] || (&build/2)
    record(repo, "heal", %{"unit" => unit.unit, "scope" => unit.scope, "step" => "start"})
    waited = settle(unit, opts)
    systemctl.("stop", unit.scope, unit.unit)
    rebuilt = missing_module?(unit.line) and build.(unit.scope, unit.unit) == :ok
    result = systemctl.("start", unit.scope, unit.unit)

    record(repo, "heal", %{
      "unit" => unit.unit,
      "scope" => unit.scope,
      "step" => "result",
      "rebuilt" => rebuilt,
      "waited_ms" => waited,
      "result" => inspect(result)
    })
  end

  defp missing_module?(line), do: line =~ ~r/module \S+ is not available/

  defp stuck_finding(unit, heals, person?) do
    why =
      if unit.quiet,
        do: "wrote no progress line for #{div(@quiet_s, 60)} min",
        else: "restarted #{unit.rise} times in #{div(@window_s, 60)} min"

    finding = %{
      key: "stuck:#{unit.scope}:#{unit.unit}",
      cause:
        "#{unit.unit} of #{unit.scope} #{why}; last error: #{unit.line}; heals run: #{heals} of #{@heals}",
      evidence: unit.file,
      act:
        case person? do
          :run ->
            "none: a run's unit holds an open task, so the checker never stops it; " <>
              "the watch ends it once it is dead or silent with no agent process"

          true ->
            "the heals did not hold: read `journalctl --user -u #{unit.unit}` as #{unit.scope}"

          false ->
            "none: the checker stopped, rebuilt where a module was missing, and started it"
        end
    }

    if person? == true, do: Map.put(finding, :person, true), else: finding
  end

  # `coding-loop/FR-1957`: the transient unit of one run or answer, as the watch names it.
  defp run_unit?(unit), do: unit =~ ~r/^lagrange-(loop-(run-)?[0-9a-f]{8}\.service$|answer-|run-)/

  defp systemctl(verb, scope, unit) do
    System.cmd("systemctl", ["--user", "-M", scope <> "@", verb, unit], stderr_to_stdout: true)
  end

  # The unit's working directory is the app's checkout; its build is fetched and compiled again.
  defp build(scope, unit) do
    with {dir, 0} <-
           System.cmd("systemctl", [
             "--user",
             "-M",
             scope <> "@",
             "show",
             "-p",
             "WorkingDirectory",
             "--value",
             unit
           ]),
         dir = String.trim(dir),
         true <- File.exists?(Path.join(dir, "mix.exs")),
         {_, 0} <-
           System.cmd("sh", ["-c", "mix deps.get && mix compile"],
             cd: dir,
             stderr_to_stdout: true
           ) do
      :ok
    else
      _ -> :error
    end
  end

  defp record(repo, kind, data),
    do:
      Ash.create!(Lagrange.Loop.Store.Event, %{repo_root: repo, kind: kind, data: data},
        action: :record
      )

  @doc "The checker's state of `repo` between passes."
  @spec state(String.t()) :: map()
  def state(repo) do
    case setting(@state <> repo) do
      %{value: value} -> JSON.decode!(value)
      nil -> %{}
    end
  end

  @doc "Replaces the checker's state of `repo`."
  @spec put_state(String.t(), map()) :: :ok
  def put_state(repo, state) do
    Ash.create!(Setting, %{key: @state <> repo, value: JSON.encode!(state)}, action: :put)
    :ok
  end

  defp setting(key), do: Setting |> Ash.Query.filter(key == ^key) |> Ash.read_one!()
end
