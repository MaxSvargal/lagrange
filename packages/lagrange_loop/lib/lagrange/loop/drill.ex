defmodule Lagrange.Loop.Drill do
  @moduledoc """
  Fault drills against a copy of the loop and the weekly vitals
  (`coding-loop/FR-1961`, design D5 and D6). A copy is a directory whose
  `drill.exs` names the copy's `user` and `database`, and optionally its
  `root` (default the directory) and `faults` (fault name to a shell command
  that injects it there).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.DrillRepo
  alias Lagrange.Loop.Store.{Event, Hold, Item, Loop, Setting, TaskRun}

  # name => {drill, fault, detect bound, heal bound, alert key prefix}, minutes
  @faults %{
    "session_killed" => {"F1", "kill an agent session", 5, 15, "session:"},
    "usage_stop" => {"F2", "usage stop", 10, 10, "session:stopped:"},
    "session_refused" => {"F3", "session refused (Not logged in)", 10, 10, "account:no_sign_in:"},
    "disk_floor" => {"F4", "disk at the floor", 2, 15, "disk:"},
    "build_deleted" => {"F5", "_build deleted", 5, 20, "stuck:"},
    "deps_changed" => {"F6", "deps changed under a running loop", 20, 20, "stuck:"},
    "ssh_dropped" => {"F7", "ssh to 178 dropped", 5, 5, "build:fallback:"},
    "red_main" => {"F8", "red main", 60, 60, "main:"},
    "stuck_lock" => {"F9", "stuck lock", 30, 30, "lease:"},
    "crash_loop" => {"F10", "crash loop of the loop unit", 5, 5, "stuck:"},
    "self_hold" => {"F11", "self-locking hold", 120, 120, "hold:overdue:"},
    "checker_stopped" => {"F12", "the checker stopped", 10, 10, "heartbeat:"},
    "stale_pin" => {"F13", "stale pin", 120, 120, "delivery:lag:"},
    "orphan_ask" => {"F14", "ask on an ended run", 60, 60, "ask:orphan:"},
    "idle_capacity" => {"F15", "idle capacity", 15, 15, "idle:"}
  }
  @poll_ms 15_000
  @margin_s 5 * 60

  @doc "The drill names, F1 to F15 in order."
  @spec faults() :: [String.t()]
  def faults,
    do:
      @faults
      |> Enum.sort_by(fn {_, {id, _, _, _, _}} ->
        String.to_integer(String.slice(id, 1..-1//1))
      end)
      |> Enum.map(&elem(&1, 0))

  @doc """
  Reads the copy profile of `dir`: `{:ok, profile}` or `{:error, why}`.
  """
  @spec profile(Path.t()) :: {:ok, map()} | {:error, String.t()}
  def profile(dir) do
    file = Path.join(dir, "drill.exs")

    with true <- File.regular?(file) || {:error, "#{file} is missing: the copy names no profile"},
         {value, _} <- Code.eval_file(file),
         true <-
           Keyword.keyword?(value) || is_map(value) || {:error, "#{file} is no keyword list"} do
      map = Map.new(value)
      {:ok, Map.put_new(map, :root, dir)}
    end
  end

  @doc """
  `coding-loop/FR-1961/S1`: `:ok` when the copy profile names its own user
  (one that is no live loop's) and a database other than every live loop's
  database in `live`, else `{:error, why}` naming what matched.
  """
  @spec guard(map(), [String.t()], [String.t()]) :: :ok | {:error, String.t()}
  def guard(profile, live, live_users \\ []) do
    user = profile[:user]
    database = profile[:database]

    cond do
      not is_binary(user) or user == "" ->
        {:error, "the copy profile names no user of its own"}

      user in live_users ->
        {:error, "the copy profile's user #{user} runs a live loop"}

      not is_binary(database) or database == "" ->
        {:error, "the copy profile names no database"}

      live == [] ->
        {:error, "no live loop database is named: set LAGRANGE_LOOP_LIVE_DATABASES"}

      match = Enum.find(live, &same_database?(&1, database)) ->
        {:error,
         "the copy's database #{name(database)} is the live loop database #{name(match)}: nothing is injected"}

      true ->
        :ok
    end
  end

  defp same_database?(a, b), do: key(a) == key(b)

  defp key(url) do
    uri = URI.parse(url)
    host = if uri.host in [nil, "", "127.0.0.1", "::1"], do: "localhost", else: uri.host
    {host, uri.port, String.trim_leading(uri.path || "", "/")}
  end

  defp name(url) do
    uri = URI.parse(url)
    "#{uri.host || "localhost"}#{if uri.port, do: ":#{uri.port}", else: ""}#{uri.path}"
  end

  @doc """
  Runs the drill `fault` against the copy `dir`: guards the copy, injects
  the fault, waits for its detection and heal and records one `drill` event
  with the times and the verdict. Options: `:live` (the live loops'
  database URLs, default `LAGRANGE_LOOP_LIVE_DATABASES` split on commas),
  `:live_users`, `:user` (the OS user, default `id -un`; it must be the
  profile's), `:repo` (the repo of every fault, event and poll, default
  `Lagrange.Loop.DrillRepo` started on the profile's database; it must answer
  on that database), `:inject` (`fn fault, profile`), `:observe` (`fn fault,
  injected_at` returning `{detected_at, healed_at}`, each `nil` when it did
  not happen) and `:now`.
  """
  @spec run(String.t(), Path.t(), keyword()) :: {:ok, map()} | {:error, String.t()}
  def run(fault, dir, opts \\ []) do
    live = Keyword.get_lazy(opts, :live, fn -> env_list("LAGRANGE_LOOP_LIVE_DATABASES") end)
    users = Keyword.get_lazy(opts, :live_users, fn -> env_list("LAGRANGE_LOOP_LIVE_USERS") end)

    with true <-
           Map.has_key?(@faults, fault) ||
             {:error, "no drill #{fault}; drills: #{Enum.join(faults(), ", ")}"},
         {:ok, profile} <- profile(dir),
         :ok <- guard(profile, live, users),
         :ok <- same_user(profile, Keyword.get_lazy(opts, :user, &os_user/0)),
         {:ok, ctx} <- bind(profile, opts[:repo] || DrillRepo),
         now = opts[:now] || DateTime.utc_now(),
         :ok <- (opts[:inject] || (&inject(&1, &2, ctx))).(fault, profile) do
      {detected, healed} = (opts[:observe] || (&observe(&1, &2, ctx))).(fault, now)
      result = verdict(fault, now, detected, healed)
      record!(profile, fault, now, detected, healed, result, ctx)
      {:ok, result}
    end
  end

  defp os_user,
    do: "id" |> Lagrange.Loop.Spawn.cmd(["-un"], deadline: 10_000) |> elem(0) |> String.trim()

  defp same_user(%{user: user}, user), do: :ok

  defp same_user(%{user: user}, me),
    do: {:error, "the drill runs as #{me}, the copy's user is #{user}: nothing is injected"}

  # The Ash context that sends every call of the drill to `repo`, once `repo`
  # answers on the profile's database.
  defp bind(profile, repo) do
    with :ok <- start(repo, profile.database),
         {:ok, %{rows: [[database]]}} <-
           Ecto.Adapters.SQL.query(repo, "select current_database()", []),
         true <- database == key(profile.database) |> elem(2) do
      {:ok, %{data_layer: %{repo: repo}}}
    else
      false ->
        {:error,
         "the drill's repo #{inspect(repo)} is not on the copy's database #{name(profile.database)}"}

      {:error, why} ->
        {:error, "the copy's database #{name(profile.database)} cannot be used: #{inspect(why)}"}
    end
  end

  defp start(DrillRepo, url) do
    case DrillRepo.start_link(url: url, pool_size: 2, log: false) do
      {:ok, _} -> :ok
      {:error, {:already_started, _}} -> :ok
      {:error, why} -> {:error, why}
    end
  end

  defp start(_repo, _url), do: :ok

  defp env_list(name) do
    case Lagrange.Env.get(name) do
      text when is_binary(text) -> String.split(text, ",", trim: true) |> Enum.map(&String.trim/1)
      _ -> []
    end
  end

  @doc """
  `coding-loop/FR-1961/S2`: the verdict of `fault` injected at `injected`:
  red when it was not detected within its detection bound or not healed
  within its heal bound, each measured from the injection. The map holds
  `verdict`, the measured minutes and a line naming the bounds.
  """
  @spec verdict(String.t(), DateTime.t(), DateTime.t() | nil, DateTime.t() | nil) :: map()
  def verdict(fault, injected, detected, healed) do
    {id, what, detect_bound, heal_bound, _} = Map.fetch!(@faults, fault)
    detect = minutes(injected, detected)
    heal = minutes(injected, healed)

    misses =
      [
        miss("detected", detect, detect_bound),
        miss("healed", heal, heal_bound)
      ]
      |> Enum.reject(&is_nil/1)

    verdict = if misses == [], do: :green, else: :red

    line =
      "#{id} #{fault} (#{what}): #{verdict}; detected #{shown(detect)} of #{detect_bound} min, healed #{shown(heal)} of #{heal_bound} min" <>
        if(misses == [], do: "", else: "; " <> Enum.join(misses, "; "))

    %{
      fault: fault,
      drill: id,
      verdict: verdict,
      detect_min: detect,
      heal_min: heal,
      detect_bound: detect_bound,
      heal_bound: heal_bound,
      line: line
    }
  end

  defp minutes(_from, nil), do: nil
  defp minutes(from, to), do: Float.round(DateTime.diff(to, from) / 60, 1)

  defp miss(what, nil, bound), do: "not #{what} within the bound of #{bound} min"

  defp miss(what, value, bound) when value > bound,
    do: "#{what} after #{value} min, past the bound of #{bound} min"

  defp miss(_what, _value, _bound), do: nil

  defp shown(nil), do: "never"
  defp shown(value), do: "#{value}"

  defp record!(profile, fault, injected, detected, healed, result, ctx) do
    Ash.create!(
      Event,
      %{
        repo_root: to_string(profile[:root]),
        kind: "drill",
        data: %{
          "fault" => fault,
          "drill" => result.drill,
          "injected_at" => DateTime.to_iso8601(injected),
          "detected_at" => detected && DateTime.to_iso8601(detected),
          "healed_at" => healed && DateTime.to_iso8601(healed),
          "detect_min" => result.detect_min,
          "heal_min" => result.heal_min,
          "detect_bound" => result.detect_bound,
          "heal_bound" => result.heal_bound,
          "verdict" => Atom.to_string(result.verdict)
        }
      },
      action: :record,
      context: ctx
    )
  end

  # The injection of `fault` in the copy: the profile's command when it names
  # one, else the built-in one, else a refusal.
  defp inject(fault, profile, ctx) do
    root = to_string(profile[:root])

    case (profile[:faults] || %{})
         |> Map.new(fn {k, v} -> {to_string(k), v} end)
         |> Map.get(fault) do
      cmd when is_binary(cmd) -> shell(cmd, root)
      nil -> builtin(fault, root, ctx)
    end
  end

  defp builtin("build_deleted", root, _ctx), do: shell("rm -rf _build", root)

  defp builtin("checker_stopped", root, _ctx),
    do: shell("systemctl --user stop lagrange-health.timer", root)

  defp builtin("disk_floor", root, _ctx) do
    case Lagrange.Loop.HealthPass.df(root) do
      {:ok, free, total} ->
        fill = free - div(total * 11, 100)

        if fill > 0,
          do: shell("fallocate -l #{fill} drill-fill", root),
          else: :ok

      :error ->
        {:error, "df cannot read #{root}"}
    end
  end

  defp builtin("stuck_lock", root, ctx) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["drill"], base: "main", kind: "code", locks: ["drill"]},
        action: :start,
        context: ctx
      )

    Ash.create!(
      TaskRun,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: "drill",
        task: "0.0",
        branch: "drill/stuck-lock"
      },
      action: :start,
      context: ctx
    )

    :ok
  end

  defp builtin("self_hold", root, ctx) do
    Ash.create!(
      Hold,
      %{
        repo_root: root,
        target: "drill:self",
        reason: "drill F11: a hold that lifts itself never",
        by: "loop",
        lifts: "resume",
        until: DateTime.utc_now()
      },
      action: :place,
      context: ctx
    )

    :ok
  end

  defp builtin(fault, _root, _ctx),
    do:
      {:error, "no injection for #{fault}: name its command under faults in the copy's drill.exs"}

  defp shell(cmd, root) do
    case Lagrange.Loop.Spawn.cmd("sh", ["-c", cmd],
           cd: root,
           stderr_to_stdout: true,
           deadline: 3_600_000
         ) do
      {_, 0} -> :ok
      {out, status} -> {:error, "`#{cmd}` exited #{status}: #{String.trim(out)}"}
    end
  end

  # Polls the copy's alert items for the fault's key until it is opened and
  # closed, or the heal bound and a margin passed. An alert open when the fault
  # went in counts as detected at the injection.
  defp observe(fault, injected, ctx) do
    {_, _, _, heal_bound, prefix} = Map.fetch!(@faults, fault)
    deadline = DateTime.add(injected, heal_bound * 60 + @margin_s)
    poll("alert:" <> prefix, injected, deadline, nil, ctx)
  end

  defp poll(prefix, injected, deadline, detected, ctx) do
    item =
      Item
      |> Ash.Query.filter(
        kind == "alert" and
          (inserted_at >= ^injected or is_nil(closed_at) or closed_at >= ^injected)
      )
      |> Ash.Query.filter(like(key, ^(prefix <> "%")))
      |> Ash.Query.sort(inserted_at: :asc)
      |> Ash.Query.limit(1)
      |> Ash.read!(context: ctx)
      |> List.first()

    detected = detected || (item && Enum.max([item.inserted_at, injected], DateTime))
    healed = item && item.closed_at

    cond do
      healed ->
        {detected, healed}

      DateTime.after?(DateTime.utc_now(), deadline) ->
        {detected, nil}

      true ->
        Process.sleep(@poll_ms)
        poll(prefix, injected, deadline, detected, ctx)
    end
  end

  @week_s 7 * 24 * 3600
  @healed_share 90
  @mttd 15
  @mttr 60

  @doc """
  `coding-loop/FR-1961/S3`: the week before `opts[:now]`: the metrics of
  design D6 and each clause of the lane-retirement condition with its
  measured value. A clause whose value is missing is `met: nil`. Options:
  `:now`, `:units` (the collector's directory, for the host shares) and
  `:baseline` (tasks per day, default the setting `vitals:baseline`).
  """
  @spec vitals(keyword()) :: %{metrics: [{String.t(), term()}], clauses: [map()]}
  def vitals(opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    from = DateTime.add(now, -@week_s)

    events =
      Event |> Ash.Query.filter(inserted_at >= ^from and inserted_at <= ^now) |> Ash.read!()

    of = fn kind -> Enum.filter(events, &(&1.kind == kind)) end

    alerts =
      Item
      |> Ash.Query.filter(kind == "alert" and inserted_at >= ^from and inserted_at <= ^now)
      |> Ash.read!()

    healed =
      Enum.count(
        alerts,
        &(&1.closed_at && is_nil(&1.data["person_at"]) && &1.addressee != "person")
      )

    healed_share = if alerts == [], do: nil, else: Float.round(healed * 100 / length(alerts), 1)
    drills = of.("drill")
    mttd = mean(for d <- drills, v = d.data["detect_min"], is_number(v), do: v)
    mttr = mean(for d <- drills, v = d.data["heal_min"], is_number(v), do: v)
    tasks = Float.round(length(of.("closed")) / 7, 1)
    hand = Enum.count(of.("act"), &(&1.data["actor"] in [nil, "person"]))
    bridges = length(of.("bridge"))
    ledger = Lagrange.Loop.Orchestrator.list(nil)

    in_week = fn kind ->
      Enum.count(ledger, &(&1.kind == kind and not DateTime.before?(&1.inserted_at, from)))
    end

    baseline = Keyword.get_lazy(opts, :baseline, &baseline/0)

    metrics = [
      {"178 idle share", share(alerts, "alert:idle:178", from, now)},
      {"130 overload share", share(alerts, "alert:build:130", from, now)},
      {"loop idle share", loop_idle(from, now)},
      {"MTTD on the drills (min)", mttd},
      {"MTTR on the drills (min)", mttr},
      {"incidents", length(alerts)},
      {"healed without a person (%)", healed_share},
      {"tasks closed per day", tasks},
      {"hand acts", hand}
    ]

    clauses = [
      clause("no bridge script ran", bridges, bridges == 0),
      clause("no landing skipped the queue", in_week.("merge"), in_week.("merge") == 0),
      clause(
        "#{@healed_share} % healed without a person",
        healed_share,
        healed_share && healed_share >= @healed_share
      ),
      clause("MTTD at most #{@mttd} min on the drills", mttd, mttd && mttd <= @mttd),
      clause("MTTR at most #{@mttr} min on the drills", mttr, mttr && mttr <= @mttr),
      clause(
        "every drill was green",
        if(drills == [], do: nil, else: Enum.count(drills, &(&1.data["verdict"] != "green"))),
        drills != [] and Enum.all?(drills, &(&1.data["verdict"] == "green"))
      ),
      clause(
        "the loops closed at least the baseline tasks per day",
        if(baseline, do: tasks),
        baseline && tasks >= baseline
      ),
      clause(
        "no lane was launched for work a loop could hold",
        in_week.("lane"),
        in_week.("lane") == 0
      )
    ]

    %{metrics: metrics, clauses: clauses}
  end

  defp clause(text, nil, _met), do: %{clause: text, value: nil, met: nil}
  defp clause(text, value, met), do: %{clause: text, value: value, met: met == true}

  @doc "The vitals as the lines `vitals --week` prints."
  @spec lines(map()) :: [String.t()]
  def lines(%{metrics: metrics, clauses: clauses}) do
    met = Enum.all?(clauses, &(&1.met == true))

    for(
      {label, value} <- metrics,
      do: "#{label}: #{if(is_nil(value), do: "no value", else: value)}"
    ) ++
      ["lane-retirement condition: #{if met, do: "met", else: "not met"}"] ++
      for c <- clauses do
        state =
          case c.met do
            nil -> "unknown"
            true -> "met"
            false -> "not met"
          end

        "- #{c.clause}: #{state} (#{if is_nil(c.value), do: "no value", else: c.value})"
      end
  end

  defp mean([]), do: nil
  defp mean(values), do: Float.round(Enum.sum(values) / length(values), 1)

  defp baseline do
    with %{value: v} <- Setting |> Ash.Query.filter(key == "vitals:baseline") |> Ash.read_one!(),
         {n, _} <- Float.parse(v) do
      n
    else
      _ -> nil
    end
  end

  # The share of the window an alert whose key starts with `prefix` was open.
  defp share(alerts, prefix, from, now) do
    seconds =
      for a <- alerts,
          String.starts_with?(a.key || "", prefix),
          do: DateTime.diff(a.closed_at || now, a.inserted_at)

    Float.round(Enum.sum(seconds) * 100 / DateTime.diff(now, from), 1)
  end

  # The share of the window in which no loop was live.
  defp loop_idle(from, now) do
    spans =
      Loop
      |> Ash.Query.filter(inserted_at <= ^now and (is_nil(finished_at) or finished_at >= ^from))
      |> Ash.read!()
      |> Enum.map(fn l ->
        {Enum.max([DateTime.to_unix(l.inserted_at), DateTime.to_unix(from)]),
         Enum.min([DateTime.to_unix(l.finished_at || now), DateTime.to_unix(now)])}
      end)
      |> Enum.sort()

    busy =
      spans
      |> Enum.reduce([], fn
        {a, b}, [{c, d} | rest] when a <= d -> [{c, max(b, d)} | rest]
        span, acc -> [span | acc]
      end)
      |> Enum.map(fn {a, b} -> b - a end)
      |> Enum.sum()

    Float.round(100 - busy * 100 / DateTime.diff(now, from), 1)
  end
end
