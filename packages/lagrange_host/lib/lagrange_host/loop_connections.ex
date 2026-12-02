defmodule LagrangeHost.LoopConnections do
  @moduledoc """
  The connection budget of a loop host's cluster (`deployment/FR-376`): the loop database's
  limit, which the databases role writes as its `CONNECTION LIMIT` (`deployment/FR-377`),
  plus what the heavy runs' gates and the stagings need, must fit the cluster's
  `max_connections` less its reserve.

  The loop database's limit is its run units plus its answer units, times what a run holds,
  plus each watching repository times what a watch holds, plus the one-off commands
  (`coding-loop/FR-387`). The run units are the accounts' turns: an account row without
  `turns` counts `lagrange_loop_db_account_turns`; no row counts as one such account. The
  answer units are each watching repository's share of deliveries (`coding-loop/FR-733`): the
  owner row's `answers`, else `lagrange_loop_db_answer_units`. A staging without `POOL_SIZE`
  in its `env` counts Ecto's default pool of ten.

  What is left of the cluster is shared over the host's lane-gate seats (`deployment/FR-581`).
  """

  @figures [
    :max_connections,
    :reserve,
    :run_pool,
    :watch_pool,
    :commands,
    :account_turns,
    :answer_units,
    :gate_need
  ]
  @ecto_pool 10

  @type budget :: %{
          required(:owner) => non_neg_integer(),
          required(:staging) => non_neg_integer(),
          required(:budget) => non_neg_integer(),
          optional(atom()) => term()
        }

  @doc """
  The limit a converge sets: the computed one, or the sessions already open plus the reserve
  when that is more (`deployment/FR-379`), so the converge never locks out a new session.
  """
  @spec transition_limit(non_neg_integer(), non_neg_integer(), non_neg_integer()) ::
          non_neg_integer()
  def transition_limit(computed, live, reserve), do: max(computed, live + reserve)

  @doc """
  The budget. `live` is the loop database's open sessions at a converge, 0 at load: the
  database's share is then the transition limit, which the budget counts.

  A converge that finds more open sessions than the computed limit holds the limit at their
  count plus the reserve (`deployment/FR-379`), and the budget it checks counts that figure.

  Each figure is the inventory's variable, else the databases role's default; the heavy runs
  default to the loop_host role's.
  """
  @spec budget((String.t() -> term()), non_neg_integer()) :: budget()
  def budget(var, live \\ 0) do
    figures =
      Map.new(@figures, fn name ->
        key = "lagrange_loop_db_#{name}"
        {name, int(var.(key) || default("databases", key))}
      end)

    heavy =
      int(var.("lagrange_loop_heavy_runs") || default("loop_host", "lagrange_loop_heavy_runs"))

    repos = List.wrap(var.("lagrange_loop_repos"))
    turns = turns(List.wrap(var.("lagrange_loop_claude_accounts")), figures.account_turns)
    watches = Enum.count(repos, &(&1["watch"] == true and &1["checkout"] != false))
    answers = watches * answers(var.("lagrange_loop_owner"), figures.answer_units)
    units = turns + answers

    owner =
      case var.("lagrange_loop_db_conn_limit") do
        nil -> units * figures.run_pool + watches * figures.watch_pool + figures.commands
        limit -> int(limit)
      end

    owner = if live > 0, do: transition_limit(owner, live, figures.reserve), else: owner

    staging = staging(repos)

    Map.merge(figures, %{
      turns: turns,
      answers: answers,
      units: units,
      watches: watches,
      heavy_runs: heavy,
      owner: owner,
      staging: staging,
      budget: owner + heavy * figures.gate_need + staging
    })
  end

  @doc """
  The database connections one lane-gate run may hold (`deployment/FR-581`): the inventory's
  `lagrange_loop_lane_gate_db_connections`, else the cluster less its reserve, the loop database
  and the stagings, over the host's lane-gate seats and at least its heavy runs.
  """
  @spec gate_share((String.t() -> term()), non_neg_integer()) :: integer()
  def gate_share(var, live \\ 0) do
    case var.("lagrange_loop_lane_gate_db_connections") do
      pinned when pinned not in [nil, ""] -> int(pinned)
      _ -> shared(budget(var, live), var)
    end
  end

  defp shared(b, var), do: div(b.max_connections - b.reserve - b.owner - b.staging, seats(b, var))

  defp seats(b, var) do
    per_row =
      int(
        var.("lagrange_loop_lane_gate_seats") ||
          default("loop_host", "lagrange_loop_lane_gate_seats")
      )

    rows =
      Enum.count(List.wrap(var.("lagrange_loop_repos")), fn row ->
        if Map.has_key?(row, "lane_gate"),
          do: row["lane_gate"] == true,
          else: row["prepush"] == true
      end)

    max(rows * per_row, b.heavy_runs)
  end

  @doc "`:ok`, or the refusal naming `path` and every figure of a budget that does not fit."
  @spec check((String.t() -> term()), Path.t()) :: :ok | {:error, String.t()}
  def check(var, path) do
    b = budget(var)
    room = b.max_connections - b.reserve

    cond do
      b.budget > room ->
        over(b, room, path)

      var.("lagrange_loop_lane_gate_db_connections") in [nil, ""] and
          shared(b, var) < b.gate_need ->
        {:error,
         "#{path}: a lane-gate run's share of the loop cluster's connections is " <>
           "#{shared(b, var)}, under a gate's need of #{b.gate_need} (deployment/FR-581): " <>
           "max_connections #{b.max_connections} less reserve #{b.reserve}, less the loop " <>
           "database #{b.owner} and staging #{b.staging}, over #{seats(b, var)} seats; lower " <>
           "lagrange_loop_lane_gate_seats or the turns, or raise " <>
           "lagrange_loop_db_max_connections to what the cluster holds"}

      true ->
        :ok
    end
  end

  defp over(b, room, path) do
    {:error,
     "#{path}: the loop cluster's connection budget #{b.budget} exceeds #{room} " <>
       "(max_connections #{b.max_connections} less reserve #{b.reserve}): the loop database " <>
       "#{b.owner} (#{b.units} units (#{b.turns} turns, #{b.answers} answers) x #{b.run_pool}, " <>
       "#{b.watches} watches x #{b.watch_pool}, #{b.commands} for commands), #{b.heavy_runs} heavy runs x #{b.gate_need}, staging " <>
       "#{b.staging}; lower the turns or the heavy runs, or raise " <>
       "lagrange_loop_db_max_connections to what the cluster holds"}
  end

  defp turns([], account_turns), do: account_turns

  defp turns(accounts, account_turns),
    do: accounts |> Enum.map(&int(&1["turns"] || account_turns)) |> Enum.sum()

  defp answers(%{"answers" => answers}, _default) when answers not in [nil, 0, ""],
    do: int(answers)

  defp answers(_owner, default), do: default

  defp staging(repos) do
    for %{"serve" => serve} <- repos, reduce: 0 do
      sum -> sum + int(get_in(serve, ["env", "POOL_SIZE"]) || @ecto_pool)
    end
  end

  defp default(role, name) do
    Path.join(LagrangeHost.package_roles(), role <> "/defaults/main.yml")
    |> YamlElixir.read_from_file!()
    |> Map.fetch!(name)
  end

  defp int(n) when is_integer(n), do: n
  defp int(n) when is_binary(n), do: String.to_integer(String.trim(n))
end
