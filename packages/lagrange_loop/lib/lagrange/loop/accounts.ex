defmodule Lagrange.Loop.Accounts do
  @moduledoc """
  The pool of agent CLI accounts every loop reading one host profile
  spreads its turns over (`coding-loop/FR-240`). A turn takes its machine
  slot and an account slot together, on the unheld account with the
  fewest running turns, or the account holding the session it resumes,
  and runs with that account's `CLAUDE_CONFIG_DIR`, or with none for the
  default sign-in. An account naming a Unix `user` is that user's default
  sign-in: its turns run as the user (`Lagrange.Loop.Agent.Cli`), and the
  sessions it holds are the ones its slots directory records. With no
  `accounts` in the profile the pool is the default account, whose turns run
  with `CLAUDE_CONFIG_DIR` set to the loop's `config_dir:`, or unset when it
  names none, so the CLI reads its own default `~/.claude` and never the
  caller's dir (`coding-loop/FR-471`, SCR-005).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{AccountState, HostProfile, LimitHold, LoadAdmission, Sessions, TurnSlots}
  alias Lagrange.Loop.Agent.Cli

  require Logger

  @poll 250
  @load_poll 5_000
  @slot_wait :timer.minutes(60)
  @pick_takeover 10
  @unset ["CLAUDE_CODE_OAUTH_TOKEN", "ANTHROPIC_API_KEY"]

  @type account :: %{
          name: String.t(),
          dir: Path.t(),
          user: String.t() | nil,
          turns: pos_integer() | nil,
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
        turns: nil,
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
        turns: a.turns,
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

  def signed_out_answer?(_account, {:error, _reason}), do: true
  def signed_out_answer?(_account, _status), do: false

  @doc """
  Runs `run` with `request` on an account of `opts[:pool]` under the limit
  holds of `coding-loop/FR-013`. Options: `:pool`, `:limit_wait`, `:session_resumes`
  and `:kind` (`coding-loop/FR-1884`, `coding-loop/FR-1885`),
  `:notify` (told `{:waiting, until}`, `{:held, account, kind, until,
  text}`, `{:not_signed_in, name, until}` once the turn ran on another
  account, `{:none_signed_in, names, text}` when no account it may use is
  signed in, and `{:fault, text}`),
  `:machine` (`{dir, lanes}` for the machine slot, or `nil`) and
  `:waiting`, called once when a turn waits for a slot. A slot wait ends
  after `:slot_wait` ms (60 minutes): `:notify` is told `{:ran_out,
  :turn_slot, ms}` and the process exits 75 (`coding-loop/FR-012`).
  With `:load_per_core` a turn also waits while the machine's load is over
  its bound (`Lagrange.Loop.LoadAdmission`, `coding-loop/FR-412`), outside
  the slot wait; `:load_reader` replaces the load reader.
  `:clock` and `:sleep` are the seams a test moves time through.
  """
  @spec turn(map(), (map() -> term()), keyword()) :: term()
  def turn(request, run, opts) do
    forget_unnamed(opts[:pool])

    LimitHold.guard(
      fn refused -> attempt(request, run, Keyword.put(opts, :refused, refused)) end,
      opts[:limit_wait],
      opts[:notify]
    )
  end

  defp attempt(request, run, opts, refused \\ []) do
    candidates = candidates(opts[:pool], request.resume)
    signed = Enum.filter(candidates, &signed_in?/1)

    case if(signed == [], do: :signed_out, else: take(signed, opts, false, nil)) do
      {:ran_out, ms} ->
        opts[:notify].({:ran_out, :turn_slot, ms})
        exit({:shutdown, 75})

      :signed_out ->
        signed_out(candidates, opts)

      {account, slots} ->
        result =
          try do
            request = resume(request, account, opts)
            request = %{request | env: request.env ++ account.env}
            request = if account.user, do: Map.put(request, :as, account.user), else: request

            run.(request)
            |> tap(&record(account, &1))
            |> tap(&Sessions.turn(account, request, &1, opts[:kind] || "coder"))
          after
            Enum.each(slots, &File.rm/1)
          end

        if result == {:error, Cli.not_signed_in()} and account.slots != nil do
          until = DateTime.add(DateTime.utc_now(), opts[:limit_wait], :second)
          LimitHold.place(account.dir, until, LimitHold.signed_out(account.dir), "loop")
          AccountState.record(account, {:no_sign_in, "the agent CLI answered not signed in"})
          attempt(request, run, opts, refused ++ [{account.name, until}])
        else
          Enum.each(refused, fn {name, until} -> opts[:notify].({:not_signed_in, name, until}) end)

          if match?({:ok, _}, result) and account.slots != nil, do: AccountState.clear(account)

          {account.dir, result}
        end
    end
  end

  # coding-loop/FR-1885: a refused turn is called again on its session, but
  # only on the account the session belongs to; another account has no such
  # session, so a turn that moves on starts a fresh one.
  defp resume(request, account, opts) do
    case opts[:refused] do
      {dir, result} when dir == account.dir ->
        Sessions.resume_request(request, result, opts[:session_resumes] || 3)

      _ ->
        request
    end
  end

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

  defp candidates([_] = pool, _resume), do: pool
  defp candidates(pool, nil), do: pool

  defp candidates(pool, session) do
    case Enum.filter(pool, &holds?(&1, session)) do
      [] -> pool
      [account | _] -> [account]
    end
  end

  defp holds?(%{user: nil, dir: dir}, session),
    do: Path.wildcard(Path.join([dir, "projects", "*", session <> ".jsonl"])) != []

  defp holds?(%{slots: slots}, session), do: File.exists?(Path.join([slots, "sessions", session]))

  defp record(%{user: user, slots: slots}, {:ok, %{session_id: id}})
       when is_binary(user) and is_binary(id) do
    sessions = Path.join(slots, "sessions")
    File.mkdir_p!(sessions)
    File.touch!(Path.join(sessions, id))
  end

  defp record(_account, _result), do: :ok

  defp dir(%{user: user}) when is_binary(user), do: "~#{user}/.claude"
  defp dir(a), do: a.dir || Path.join(System.user_home!(), ".claude")

  defp login(%{user: user}) when is_binary(user), do: "sudo -u #{user} -i claude /login"
  defp login(%{dir: nil}), do: "claude /login"
  defp login(%{dir: dir}), do: "CLAUDE_CONFIG_DIR=#{dir} claude /login"

  defp take(candidates, opts, held?, since) do
    holds = Enum.map(candidates, &{&1, LimitHold.until(&1.dir)})

    case for({a, nil} <- holds, do: a) do
      [] ->
        if Enum.all?(candidates, &(&1.slots && LimitHold.signed_out?(&1.dir))),
          do: :signed_out,
          else: wait(candidates, holds, opts, held?, since)

      free ->
        if LoadAdmission.admit?(opts[:machine], opts[:load_per_core], opts[:load_reader]) do
          case slots(free, opts) do
            nil ->
              since = since || waiting(opts)
              waited = now(opts) - since

              if waited >= Keyword.get(opts, :slot_wait, @slot_wait) do
                {:ran_out, waited}
              else
                Keyword.get(opts, :sleep, &Process.sleep/1).(@poll)
                take(candidates, opts, held?, since)
              end

            taken ->
              taken
          end
        else
          Keyword.get(opts, :sleep, &Process.sleep/1).(@load_poll)
          take(candidates, opts, held?, nil)
        end
    end
  end

  defp waiting(opts) do
    opts[:waiting].()
    now(opts)
  end

  defp now(opts), do: Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end).()

  defp wait(candidates, holds, opts, held?, since) do
    at = holds |> Enum.map(&elem(&1, 1)) |> Enum.min(DateTime)
    unless held?, do: opts[:notify].({:waiting, at})

    Keyword.get(opts, :sleep, &Process.sleep/1).(
      max(1, min(DateTime.diff(at, DateTime.utc_now(), :millisecond), 1_000))
    )

    take(candidates, opts, true, since)
  end

  defp slots(free, opts) do
    case account_slot(free) do
      nil ->
        nil

      {account, slot} ->
        case machine_slot(opts[:machine], opts[:load_per_core]) do
          nil ->
            Enum.each(slot, &File.rm/1)
            nil

          own ->
            {account, own ++ slot}
        end
    end
  end

  defp machine_slot(nil, _per_core), do: []
  defp machine_slot({_dir, nil}, nil), do: []

  defp machine_slot({dir, lanes}, _per_core) do
    case TurnSlots.take(dir, lanes) do
      nil -> nil
      slot -> [slot]
    end
  end

  defp account_slot([%{slots: nil} = account | _]), do: {account, []}

  defp account_slot([%{slots: slots} | _] = free) do
    mutex = pick_lock(Path.join(Path.dirname(slots), ".pick"))

    try do
      pick(free)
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

  defp pick(free) do
    free
    |> Enum.map(&{&1, TurnSlots.count(&1.slots)})
    |> Enum.filter(fn {a, n} -> is_nil(a.turns) or n < a.turns end)
    |> Enum.sort_by(&elem(&1, 1))
    |> Enum.find_value(fn {a, _} ->
      case TurnSlots.take(a.slots, a.turns) do
        nil -> nil
        slot -> {a, [slot]}
      end
    end)
  end
end
