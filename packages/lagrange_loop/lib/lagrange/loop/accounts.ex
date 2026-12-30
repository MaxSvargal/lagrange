defmodule Lagrange.Loop.Accounts do
  @moduledoc """
  The pool of agent CLI accounts every loop reading one host profile
  spreads its turns over (`coding-loop/FR-240`). A turn starts while the
  machine has room (`Lagrange.Loop.LoadAdmission`), whatever the number of
  accounts (`coding-loop/FR-1923`), on the signed-in unheld account with the
  fewest running turns, a resumed session as a new one, since every account
  reads the host's one session store (`coding-loop/FR-1910`); no account caps
  its turns. It runs with that account's `CLAUDE_CONFIG_DIR`, or with none for
  the default sign-in. An account naming a Unix `user` is that user's default
  sign-in: its turns run as the user (`Lagrange.Loop.Agent.Cli`). With no
  `accounts` in the profile the pool is the default account, whose turns run
  with `CLAUDE_CONFIG_DIR` set to the loop's `config_dir:`, or unset when it
  names none, so the CLI reads its own default `~/.claude` and never the
  caller's dir (`coding-loop/FR-471`, SCR-005).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{
    AccountState,
    AgentSeat,
    HostProfile,
    LaunchWindow,
    Providers,
    ProviderState,
    LimitHold,
    LoadAdmission,
    Sessions,
    TurnSlots
  }

  alias Lagrange.Loop.Agent.{Cli, Stream}

  require Logger

  @poll 250
  @load_poll 5_000
  @load_report :timer.minutes(30)
  @load_log :timer.minutes(5)
  @load_wait 7200
  @slot_wait :timer.minutes(60)
  @pick_takeover 10
  @unset ["CLAUDE_CODE_OAUTH_TOKEN", "ANTHROPIC_API_KEY"]

  @type account :: %{
          name: String.t(),
          dir: Path.t(),
          user: String.t() | nil,
          slots: Path.t() | nil,
          env: [{String.t(), String.t() | false}],
          login: String.t() | nil
        }

  @doc """
  The accounts of `profile`, or, when it names none, the default account of
  `config` (the loop's settings), whose dir is `config_dir:`
  (`coding-loop/FR-471`).
  """
  @spec pool(HostProfile.t() | nil, keyword()) :: [account()]
  def pool(profile, config \\ [])

  def pool(%HostProfile{root: root, providers: [_ | _] = providers} = profile, _config) do
    # coding-loop/FR-184: the providers granted to the loop's tenant whose kind
    # serves through this pool (`claude_cli`), each one row run as its account.
    for p <- Providers.serving(providers, tenant: Providers.tenant(profile)),
        p.kind == :claude_cli,
        [row] = rows([%{name: p.name, dir: p.config_dir, user: p.account}], root),
        do:
          Map.merge(row, %{
            provider: p.name,
            kind: p.kind,
            # coding-loop/FR-186: `limits PROVIDER N` and `pause --provider`.
            lanes: ProviderState.lanes(root, p),
            paused: ProviderState.paused(root, p.name)
          })
  end

  def pool(%HostProfile{root: root} = profile, config) do
    case HostProfile.current_accounts(profile) do
      [] -> pool(nil, config)
      accounts -> rows(accounts, root)
    end
  end

  def pool(_profile, config) do
    # With no `config_dir:` the turn unsets `CLAUDE_CONFIG_DIR` rather than naming
    # `~/.claude`: the agent CLI on macOS keys its keychain sign-in by whether the
    # variable is set, so naming its own default reads as signed out (SCR-005).
    named = config[:config_dir]

    [
      %{
        name: "default",
        dir: LimitHold.account(config),
        user: nil,
        slots: nil,
        env: [{"CLAUDE_CONFIG_DIR", named || false}],
        login: login(%{dir: named})
      }
    ]
  end

  defp rows(accounts, root) do
    Enum.map(accounts, fn a ->
      %{
        name: a.name,
        dir: dir(a),
        user: Map.get(a, :user),
        slots: Path.join([root, "accounts", a.name]),
        env: [{"CLAUDE_CONFIG_DIR", a.dir || false} | Enum.map(@unset, &{&1, false})],
        login: login(a)
      }
    end)
  end

  @doc """
  Drops the limit holds and kept sign-in states of every account directory
  the profile pool `pool` no longer names (`coding-loop/FR-1892`); a pool
  of the loop's default account drops nothing.
  """
  @spec forget_unnamed([account()]) :: [String.t()]
  def forget_unnamed([_ | _] = pool) do
    if Enum.all?(pool, & &1.slots),
      do: AccountState.forget_unnamed(Enum.map(pool, & &1.dir)),
      else: []
  end

  def forget_unnamed(_pool), do: []

  @doc """
  Whether the sign-in `status` of `account` (a check's or a turn's answer)
  holds it as signed out: for an account naming a Unix user only the agent
  CLI's own not-signed-in answer does, never another failure
  (`coding-loop/FR-1894`).
  """
  @spec signed_out_answer?(account(), term()) :: boolean()
  def signed_out_answer?(%{user: user}, {:error, reason}) when is_binary(user),
    do: reason == Cli.not_signed_in()

  def signed_out_answer?(_account, {:error, reason}), do: not Cli.no_egress?(reason)
  def signed_out_answer?(_account, _status), do: false

  @doc """
  Runs `run` with `request` on an account of `opts[:pool]` under the limit
  holds of `coding-loop/FR-013`. Options: `:pool`, `:limit_wait`, `:session_resumes`
  and `:kind` (`coding-loop/FR-1884`, `coding-loop/FR-1885`),
  `:notify` (told `{:waiting, until}` when every account is held, `{:held, account, kind, until,
  text}`, `{:not_signed_in, name, until}` once the turn ran on another
  account, `{:none_signed_in, names, text}` when no account it may use is
  signed in, `{:no_egress, text, until}` when the turn reached no API and
  every account is held until `until` (`coding-loop/FR-2135`), and `{:fault, text}`),
  `:machine` (`{dir, lanes}` for the machine slot, or `nil`) and
  `:waiting`, called once when a turn waits for a slot. A slot wait ends
  after `:slot_wait` ms (60 minutes): `:notify` is told `{:ran_out,
  :turn_slot, ms}` and the process exits 75 (`coding-loop/FR-012`).
  A turn also waits while the machine has no room
  (`Lagrange.Loop.LoadAdmission`), outside the slot wait; `:load_reader`
  goes to `Lagrange.Loop.Room.check/1`. `:notify`
  is told `{:load_waiting, reason}` when that wait starts and each 30
  minutes of it (`coding-loop/FR-884`), and logs the reason each 5 minutes,
  holding no slot while it waits (`coding-loop/FR-9333`); past `:load_wait` seconds (7200)
  it is told `{:ran_out, :load, ms}` and the turn answers
  `{:error, :load_wait}` (`coding-loop/FR-885`).
  A turn whose every account is held for a usage limit starts no session
  and never waits in the turn: it answers `{:error, {:limited, text}}` at
  once, so its caller frees the slot (`coding-loop/FR-013`).
  `:seats`, the host's seat store (`Lagrange.Loop.AgentSeat`), seats each
  turn as a loop turn and answers `{:error, {:limited, text}}` at once while a
  refusal stopped new seats (`coding-loop/FR-1954`).
  `:models`, the model names of the run's entries, lets a weekly refusal of
  one family they run hold that family alone, and a turn waits only on the
  holds of its own model's family (`coding-loop/FR-2168`).
  `:clock` and `:sleep` are the seams a test moves time through.
  """
  @spec turn(map(), (map() -> term()), keyword()) :: term()
  def turn(request, run, opts) do
    forget_unnamed(opts[:pool])
    model = turn_model(Map.get(request, :model))
    opts = Keyword.put(opts, :turn_model, model)

    call =
      if provider_pool?(opts[:pool]),
        do: fn
          nil -> attempt(request, run, opts)
          refused -> provider_retry(request, run, opts, refused)
        end,
        else: fn refused -> attempt(request, run, Keyword.put(opts, :refused, refused)) end

    LimitHold.guard(
      call,
      opts[:limit_wait],
      opts[:notify],
      [model | Keyword.get(opts, :models, [])]
    )
  end

  # coding-loop/FR-1876, coding-loop/FR-1877: a launch (`opts[:launch]`: `id`, `brief`
  # and the optional `on_short`) is checked against the picked account's window
  # before its turn starts. `{:go, request, record}` starts it (on sonnet when
  # the window holds only that and the task is mechanical), `{:wait, reset}`
  # defers it, `{:refuse, reason}` ends it. A turn with no `:launch` starts as before.
  defp window(nil, _account, request, _opts), do: {:go, request, nil}

  defp window(launch, account, request, opts) do
    notify = opts[:notify]

    case LaunchWindow.decide(
           account.dir,
           launch.brief,
           DateTime.utc_now(),
           Keyword.put(launch[:window] || [], :on_short, launch[:on_short])
         ) do
      {:launch, model, record} ->
        if opts[:deferred], do: LaunchWindow.clear(launch.id)
        {:go, with_model(request, model, launch.brief.model), record}

      {:defer, reset, reason} ->
        unless opts[:deferred] do
          LaunchWindow.defer(account.dir, launch.id, reset, reason)
          notify.({:deferred, account.dir, launch.id, reset, reason})
        end

        {:wait, reset}

      {:refuse, reason} ->
        {:refuse, reason}
    end
  end

  defp with_model(request, model, model), do: request

  defp with_model(request, model, _briefed),
    do: %{request | model: put_model(request.model, model)}

  defp turn_model(entry) when is_list(entry) or is_map(entry), do: entry[:model]
  defp turn_model(model) when is_binary(model), do: model
  defp turn_model(_entry), do: nil

  defp put_model(entry, model) when is_list(entry), do: Keyword.put(entry, :model, model)
  defp put_model(entry, model), do: Map.put(entry, :model, model)

  defp attempt(request, run, opts, refused \\ []) do
    candidates = opts[:pool]
    signed = Enum.filter(candidates, &signed_in?/1)

    taken =
      cond do
        AgentSeat.refused?(opts[:seats]) -> :seats_refused
        signed == [] -> :signed_out
        true -> take(signed, opts, nil)
      end

    case taken do
      :seats_refused ->
        {hd(candidates).dir, {:error, {:limited, seats_refused()}}}

      {:held, at} ->
        opts[:notify].({:waiting, at})
        {hd(candidates).dir, {:error, {:limited, held(at)}}}

      {:ran_out, ms} ->
        opts[:notify].({:ran_out, :turn_slot, ms})
        exit({:shutdown, 75})

      {:load_ran_out, ms} ->
        opts[:notify].({:ran_out, :load, ms})
        {nil, {:error, :load_wait}}

      :signed_out ->
        signed_out(candidates, opts)

      {account, slots} ->
        case window(opts[:launch], account, request, opts) do
          {:go, request, launch} ->
            run_turn(account, slots, request, launch, run, opts, refused)

          {:wait, reset} ->
            Enum.each(slots, &File.rm/1)
            sleep = Keyword.get(opts, :sleep, &Process.sleep/1)
            sleep.(max(1, min(DateTime.diff(reset, DateTime.utc_now(), :millisecond), 1_000)))
            attempt(request, run, Keyword.put(opts, :deferred, true), refused)

          {:refuse, reason} ->
            Enum.each(slots, &File.rm/1)
            {account.dir, {:error, reason}}
        end
    end
  end

  defp run_turn(account, slots, request, launch, run, opts, refused) do
    result =
      try do
        request = resume(request, opts)
        request = %{request | env: request.env ++ account.env}
        request = if account.user, do: Map.put(request, :as, account.user), else: request
        request = sessions(request, account)

        seat = AgentSeat.seat(opts[:seats], request.cwd, Keyword.take(opts, [:sleep]))

        try do
          run.(request)
          |> tap(&Sessions.turn(account, request, &1, opts[:kind] || "coder"))
          |> tap(&refuse_seats(&1, opts[:seats]))
        after
          AgentSeat.give(seat)
        end
      after
        Enum.each(slots, &File.rm/1)
      end

    cond do
      match?({:error, {:no_egress, _}}, result) ->
        no_egress(account, result, opts)

      result == {:error, Cli.not_signed_in()} and account.slots != nil ->
        until = DateTime.add(DateTime.utc_now(), opts[:limit_wait], :second)
        LimitHold.place(account.dir, until, LimitHold.signed_out(account.dir), "loop")
        AccountState.record(account, {:no_sign_in, "the agent CLI answered not signed in"})
        attempt(request, run, opts, refused ++ [{account.name, until}])

      true ->
        Enum.each(refused, fn {name, until} -> opts[:notify].({:not_signed_in, name, until}) end)

        if match?({:ok, _}, result) and account.slots != nil, do: AccountState.clear(account)

        {account.dir, tell(result, account, launch)}
    end
  end

  # coding-loop/FR-2135: the machine reached no API, so no account of the pool takes a turn.
  defp no_egress(account, {:error, {:no_egress, text}} = result, opts) do
    until = DateTime.add(DateTime.utc_now(), opts[:limit_wait], :second)
    for a <- opts[:pool], do: LimitHold.place(a.dir, until, LimitHold.no_egress(a.dir), "loop")
    opts[:notify].({:no_egress, text, until})
    {account.dir, result}
  end

  # The turn carries the account that ran it and the launch record, for the
  # runner's `turn` record (the account's window reads them back).
  defp tell({:ok, %{} = turn}, account, launch),
    do:
      {:ok,
       turn
       |> Map.put(:account, account.dir)
       |> Map.put(:provider, Map.get(account, :provider, "default"))
       |> Map.put(:launch, launch)}

  defp tell(result, _account, _launch), do: result

  # coding-loop/FR-1885, coding-loop/FR-1910 (let-any-account-continue-any-session):
  # a refused turn is called again on its session, on whichever account takes it.
  defp resume(request, opts) do
    case opts[:refused] do
      {_dir, result} ->
        Sessions.resume_request(request, result, opts[:session_resumes] || 3)

      _ ->
        request
    end
  end

  # coding-loop/FR-1911 (let-any-account-continue-any-session): a turn whose cwd
  # lies under the profile root (a slot or a loop worktree) keeps its session in
  # the root's one store, `<root>/sessions`.
  defp sessions(request, %{slots: slots}) when is_binary(slots) do
    root = slots |> Path.dirname() |> Path.dirname()

    if String.starts_with?(request.cwd, root <> "/"),
      do: Map.put(request, :sessions, Path.join(root, "sessions")),
      else: request
  end

  defp sessions(request, _account), do: request

  # coding-loop/FR-1657: an account directory with no sign-in takes no turn.
  defp signed_in?(account) do
    case AccountState.sign_in(account) do
      {:no_sign_in, _} = state ->
        AccountState.record(account, state)
        false

      _ ->
        true
    end
  end

  defp signed_out([first | _] = candidates, opts) do
    names = Enum.map(candidates, & &1.name)

    text =
      "agent CLI not signed in on any account the turn may use (#{Enum.join(names, ", ")}); " <>
        "sign one in as the loop's user: " <> Enum.map_join(candidates, "; ", & &1.login)

    opts[:notify].({:none_signed_in, names, text})
    {first.dir, {:error, text}}
  end

  defp dir(%{user: user}) when is_binary(user), do: "~#{user}/.claude"
  defp dir(a), do: a.dir || Path.join(System.user_home!(), ".claude")

  defp login(%{user: user}) when is_binary(user), do: "sudo -u #{user} -i claude /login"
  defp login(%{dir: nil}), do: "claude /login"
  defp login(%{dir: dir}), do: "CLAUDE_CONFIG_DIR=#{dir} claude /login"

  # coding-loop/FR-1954: a CLI refusal stops every new seat of the host until a probe is accepted.
  defp refuse_seats({:ok, %{events: events}}, dir) when is_list(events) and is_binary(dir) do
    if Stream.limit(events), do: AgentSeat.refuse(dir)
  end

  defp refuse_seats(_result, _dir), do: :ok

  defp seats_refused,
    do:
      "the host's agent session scheduler seats no session until a probe is accepted after a usage limit refusal"

  @doc "The text of a turn that ended because every account it may use is held until `at`."
  @spec held(DateTime.t()) :: String.t()
  def held(at),
    do:
      "every agent CLI account the turn may use is held for a usage limit until #{at |> DateTime.truncate(:second) |> DateTime.to_iso8601()}"

  defp take(candidates, opts, since) do
    holds = Enum.map(candidates, &{&1, LimitHold.until(&1.dir, opts[:turn_model])})

    case for({a, nil} <- holds, do: a) do
      [] ->
        if Enum.all?(candidates, &(&1.slots && LimitHold.signed_out?(&1.dir))),
          do: :signed_out,
          else: {:held, holds |> Enum.map(&elem(&1, 1)) |> Enum.min(DateTime)}

      free ->
        case LoadAdmission.check(opts[:machine], opts) do
          :ok -> take_slot(candidates, free, opts, since)
          {:wait, reason} -> load_wait(candidates, opts, reason)
        end
    end
  end

  defp take_slot(candidates, free, opts, since) do
    opts = Keyword.delete(opts, :load_since)

    case slots(free, opts) do
      nil ->
        since = since || waiting(opts)
        waited = now(opts) - since

        if waited >= Keyword.get(opts, :slot_wait, @slot_wait) do
          {:ran_out, waited}
        else
          Keyword.get(opts, :sleep, &Process.sleep/1).(@poll)
          take(candidates, opts, since)
        end

      taken ->
        taken
    end
  end

  # coding-loop/FR-884, coding-loop/FR-885, coding-loop/FR-9333: a turn held for load
  # records so when the wait starts and each half hour, logs it each 5 minutes, and
  # ends past `:load_wait` seconds.
  defp load_wait(candidates, opts, reason) do
    at = now(opts)
    {since, told, logged} = opts[:load_since] || {at, nil, nil}

    told =
      if told == nil or at - told >= @load_report do
        opts[:notify].({:load_waiting, reason})
        at
      else
        told
      end

    logged =
      if logged == nil or at - logged >= @load_log do
        Logger.warning(
          "turn waiting #{div(at - since, 60_000)} min in load admission, " <>
            "no turn slot taken: #{reason}"
        )

        at
      else
        logged
      end

    if at - since >= (opts[:load_wait] || @load_wait) * 1000 do
      {:load_ran_out, at - since}
    else
      Keyword.get(opts, :sleep, &Process.sleep/1).(@load_poll)
      take(candidates, Keyword.put(opts, :load_since, {since, told, logged}), nil)
    end
  end

  defp waiting(opts) do
    opts[:waiting].()
    now(opts)
  end

  defp now(opts), do: Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end).()

  defp slots(free, opts) do
    case account_slot(free, opts) do
      nil ->
        nil

      {account, slot} ->
        case machine_slot(opts[:machine]) do
          nil ->
            Enum.each(slot, &File.rm/1)
            nil

          own ->
            {account, own ++ slot}
        end
    end
  end

  defp machine_slot(nil), do: []

  defp machine_slot({dir, lanes}) do
    case TurnSlots.take(dir, lanes) do
      nil -> nil
      slot -> [slot]
    end
  end

  defp account_slot([%{slots: nil} = account | _], _opts), do: {account, []}

  defp account_slot([%{slots: slots} | _] = free, opts) do
    mutex = pick_lock(Path.join(Path.dirname(slots), ".pick"))

    try do
      pick(free, opts)
    after
      File.rm(mutex)
    end
  end

  defp pick_lock(dir) do
    case TurnSlots.take(dir, 1) do
      nil ->
        takeover(Path.join(dir, "slot-0"))
        Process.sleep(10)
        pick_lock(dir)

      slot ->
        slot
    end
  end

  defp takeover(lock) do
    with {:ok, %{mtime: mtime}} <- File.stat(lock, time: :posix),
         true <- System.os_time(:second) - mtime > @pick_takeover do
      Logger.warning("taking over #{lock}: held for more than #{@pick_takeover} s")
      File.rm(lock)
    end
  end

  # coding-loop/FR-185, coding-loop/FR-188: rows of declared providers are
  # tried in `Lagrange.Loop.Pick`'s order for the turn's role; `:batch` keeps a
  # started batch on its provider, `:shares` gives each provider's week share.
  # Accounts of no provider keep the least busy first.
  defp pick(free, opts) do
    if Enum.all?(free, &Map.has_key?(&1, :provider)),
      do: pick_provider(free, opts),
      else: pick_least_busy(free)
  end

  defp pick_provider(free, opts) do
    shares = opts[:shares] || %{}

    rows =
      for a <- free,
          do: %{
            name: a.provider,
            kind: a.kind,
            busy: TurnSlots.count(a.slots),
            lanes: a.lanes || 1,
            paused: Map.get(a, :paused),
            share: shares[a.provider]
          }

    role = opts[:kind] |> to_string() |> role()

    pick_opts =
      [placement: opts[:placement], reviewer_apart: opts[:reviewer_apart] || false] ++
        Keyword.take(opts, [:coder])

    pick_opts = if opts[:batch], do: [batch: opts[:batch]] ++ pick_opts, else: pick_opts

    names =
      case opts[:batch] do
        nil ->
          Lagrange.Loop.Pick.ranked(rows, role, pick_opts)

        _batch ->
          case Lagrange.Loop.Pick.pick(rows, role, pick_opts) do
            {:ok, name} -> [name]
            {:wait, _} -> []
          end
      end

    taken =
      Enum.find_value(names, fn name ->
        a = Enum.find(free, &(&1.provider == name))

        case TurnSlots.take(a.slots, a.lanes) do
          nil -> nil
          slot -> {a, [slot]}
        end
      end)

    # Design D4: the pick's inputs and choice go to a run event, for replay.
    if taken && opts[:notify] do
      {a, _} = taken

      opts[:notify].(
        {:picked, Lagrange.Loop.Pick.event(rows, role, pick_opts, {:ok, a.provider})}
      )
    end

    taken
  end

  # coding-loop/FR-185/S4, S5: on a provider pool a refused session never moves
  # to another provider. A `:quota` reset within `switch_after` seconds (or a
  # `:rate_limit`) keeps the batch on its provider, which waits for the reset;
  # a later or unnamed `:quota` reset ends the batch with `{:switch, provider,
  # reset}`, so its runner starts the remaining tasks fresh on the next pick.
  defp provider_retry(request, run, opts, {dir, {:ok, %{events: events}}} = refused) do
    pool = opts[:pool]
    account = Enum.find(pool, &(&1.dir == dir))
    refusal = Stream.limit(events)

    reset =
      refusal && refusal.resets_at && DateTime.from_unix!(refusal.resets_at)

    decision =
      if refusal && refusal.kind == :quota,
        do: Lagrange.Loop.Pick.on_quota(reset, DateTime.utc_now(), opts[:switch_after] || 900),
        else: :wait

    case {account, decision} do
      {nil, _} ->
        attempt(request, run, Keyword.put(opts, :refused, refused))

      {account, :switch} ->
        {dir, {:error, {:switch, account.provider, reset}}}

      {account, :wait} ->
        opts = opts |> Keyword.put(:refused, refused) |> Keyword.put(:pool, [account])
        attempt(request, run, Keyword.put(opts, :batch, account.provider))
    end
  end

  defp provider_retry(request, run, opts, refused),
    do: attempt(request, run, Keyword.put(opts, :refused, refused))

  defp provider_pool?(pool),
    do: is_list(pool) and pool != [] and Enum.all?(pool, &Map.has_key?(&1, :provider))

  defp role("reviewer"), do: :reviewer
  defp role("planner"), do: :planner
  defp role(_kind), do: :coder

  defp pick_least_busy(free) do
    free
    |> Enum.map(&{&1, TurnSlots.count(&1.slots)})
    |> Enum.sort_by(&elem(&1, 1))
    |> Enum.find_value(fn {a, _} ->
      case TurnSlots.take(a.slots, Map.get(a, :lanes)) do
        nil -> nil
        slot -> {a, [slot]}
      end
    end)
  end
end
