defmodule Lagrange.Loop.Accounts do
  @moduledoc """
  The pool of agent CLI accounts every loop reading one host profile
  spreads its turns over (`coding-loop/FR-240`). A turn takes its machine
  slot and an account slot together, on the unheld account with the
  fewest running turns, or the account holding the session it resumes,
  and runs with that account's `CLAUDE_CONFIG_DIR`. With no `accounts` in
  the profile the pool is the process's own account and the turn's
  environment is left alone.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{HostProfile, LimitHold, TurnSlots}
  alias Lagrange.Loop.Agent.Cli

  @poll 250
  @unset ["CLAUDE_CODE_OAUTH_TOKEN", "ANTHROPIC_API_KEY"]

  @type account :: %{
          name: String.t(),
          dir: Path.t(),
          turns: pos_integer() | nil,
          slots: Path.t() | nil,
          env: [{String.t(), String.t() | false}]
        }

  @doc "The accounts of `profile`, or the process's own account when it names none."
  @spec pool(HostProfile.t() | nil) :: [account()]
  def pool(%HostProfile{accounts: [_ | _] = accounts, root: root}) do
    Enum.map(accounts, fn a ->
      %{
        name: a.name,
        dir: a.dir,
        turns: a.turns,
        slots: Path.join([root, "accounts", a.name]),
        env: [{"CLAUDE_CONFIG_DIR", a.dir} | Enum.map(@unset, &{&1, false})]
      }
    end)
  end

  def pool(_profile),
    do: [%{name: "default", dir: LimitHold.account(), turns: nil, slots: nil, env: []}]

  @doc """
  Runs `run` with `request` on an account of `opts[:pool]` under the limit
  holds of `coding-loop/FR-013`. Options: `:pool`, `:limit_wait`,
  `:notify` (told `{:waiting, until}`, `{:held, account, kind, until,
  text}`, `{:not_signed_in, name, until}` and `{:fault, text}`),
  `:machine` (`{dir, lanes}` for the machine slot, or `nil`) and
  `:waiting`, called once when a turn waits for a slot.
  """
  @spec turn(map(), (map() -> term()), keyword()) :: term()
  def turn(request, run, opts) do
    LimitHold.guard(
      fn -> attempt(request, run, opts) end,
      opts[:limit_wait],
      opts[:notify]
    )
  end

  defp attempt(request, run, opts) do
    pool = opts[:pool]
    {account, slots} = take(candidates(pool, request.resume), opts, false, false)

    result =
      try do
        run.(%{request | env: request.env ++ account.env})
      after
        Enum.each(slots, &File.rm/1)
      end

    if result == {:error, Cli.not_signed_in()} and is_nil(request.resume) and length(pool) > 1 do
      until = DateTime.add(DateTime.utc_now(), opts[:limit_wait], :second)
      LimitHold.place(account.dir, until, "not signed in on #{account.dir}", "loop")
      opts[:notify].({:not_signed_in, account.name, until})
      attempt(request, run, opts)
    else
      {account.dir, result}
    end
  end

  defp candidates([_] = pool, _resume), do: pool
  defp candidates(pool, nil), do: pool

  defp candidates(pool, session) do
    case Enum.filter(pool, &holds?(&1.dir, session)) do
      [] -> pool
      [account | _] -> [account]
    end
  end

  defp holds?(dir, session),
    do: Path.wildcard(Path.join([dir, "projects", "*", session <> ".jsonl"])) != []

  defp take(candidates, opts, held?, waited?) do
    holds = Enum.map(candidates, &{&1, LimitHold.until(&1.dir)})

    case for({a, nil} <- holds, do: a) do
      [] ->
        at = holds |> Enum.map(&elem(&1, 1)) |> Enum.min(DateTime)
        unless held?, do: opts[:notify].({:waiting, at})
        Process.sleep(max(1, min(DateTime.diff(at, DateTime.utc_now(), :millisecond), 1_000)))
        take(candidates, opts, true, waited?)

      free ->
        case slots(free, opts[:machine]) do
          nil ->
            unless waited?, do: opts[:waiting].()
            Process.sleep(@poll)
            take(candidates, opts, held?, true)

          taken ->
            taken
        end
    end
  end

  defp slots(free, machine) do
    case machine_slot(machine) do
      nil ->
        nil

      own ->
        case account_slot(free) do
          nil ->
            Enum.each(own, &File.rm/1)
            nil

          {account, slot} ->
            {account, own ++ slot}
        end
    end
  end

  defp machine_slot(nil), do: []
  defp machine_slot({_dir, nil}), do: []

  defp machine_slot({dir, lanes}) do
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
        Process.sleep(10)
        pick_lock(dir)

      slot ->
        slot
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
