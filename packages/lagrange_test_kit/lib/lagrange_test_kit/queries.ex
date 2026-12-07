defmodule LagrangeTestKit.Queries do
  @moduledoc """
  The repo queries a piece of work issues (`testing/FR-055`): `capture_queries/2`
  returns their SQL, `trace_queries/2` returns the work's result with each
  query's process, source, SQL, params and result. The handler detaches when
  the work ends, so nothing leaks into the next test.

      queries = capture_queries(fn -> Studio.list_projects(scope) end)
      refute Enum.any?(queries, &(&1 =~ "engine_run_events"))

  `:telemetry.attach/4` is global, so an async test reads only the queries its
  own process issued unless `from:` says otherwise. It listens to the query
  event of every repo `LagrangeTestKit.start/1` was given.
  """
  @moduledoc tier: :public

  @type from :: :self | :callers | :any | pid()
  @type query :: %{
          pid: pid(),
          source: String.t() | nil,
          sql: String.t() | nil,
          params: [term()] | nil,
          result: term()
        }

  @doc """
  The SQL of every query `fun` issued, in order. Options: `from:` (`:self`,
  the default, is the calling process; `:callers` adds the processes it
  started; a pid is that process, such as a LiveView's; `:any` is every
  process), `settle:` (milliseconds to wait for a query still in flight when
  `fun` returns; 0 for `:self`, 50 otherwise) and `event:` (a repo's query
  event, or a list of them; by default the suite's repos', else every
  loaded application's `:ecto_repos`).
  """
  @spec capture_queries((-> term()), keyword()) :: [String.t()]
  def capture_queries(fun, opts \\ []) do
    {_result, queries} = trace_queries(fun, opts)
    Enum.map(queries, & &1.sql)
  end

  @doc "`{result, queries}`: what `fun` returned and each query it issued, as `capture_queries/2` reads them."
  @spec trace_queries((-> result), keyword()) :: {result, [query()]} when result: term()
  def trace_queries(fun, opts \\ []) do
    handler = {__MODULE__, make_ref()}
    from = Keyword.get(opts, :from, :self)

    :ok =
      :telemetry.attach_many(
        handler,
        opts |> Keyword.get_lazy(:event, &events/0) |> events(),
        &__MODULE__.forward/4,
        {self(), handler, from}
      )

    result =
      try do
        fun.()
      after
        :telemetry.detach(handler)
      end

    {result, drain(handler, Keyword.get_lazy(opts, :settle, fn -> settle(from) end), [])}
  end

  @doc "A SQL predicate true of a row the calling test's own open transaction wrote, never of one another test committed (`testing/FR-912`)."
  @spec written_here() :: String.t()
  def written_here,
    do: "txid_status(((txid_current() >> 32) << 32) | xmin::text::bigint) = 'in progress'"

  @doc false
  @spec owned_jobs(String.t()) :: String.t()
  def owned_jobs(owner_param) do
    "(meta->>'lagrange_owner' = #{owner_param} or (meta->>'lagrange_owner' is null and #{written_here()}))"
  end

  @doc false
  @spec owner_text() :: String.t() | nil
  def owner_text do
    case LagrangeTestKit.Owner.lookup() do
      nil -> nil
      owner -> owner |> :erlang.pid_to_list() |> List.to_string()
    end
  end

  @doc false
  @spec stage_own_jobs(
          (String.t(), list() -> %{num_rows: non_neg_integer()}),
          [String.t()],
          DateTime.t()
        ) ::
          non_neg_integer()
  def stage_own_jobs(query, queues, at) do
    %{num_rows: count} =
      query.(
        "UPDATE oban_jobs SET state = 'available' WHERE state IN ('scheduled', 'retryable') " <>
          "AND queue = ANY($1) AND scheduled_at <= $2 AND #{owned_jobs("$3")}",
        [queues, DateTime.to_naive(at), owner_text() || ""]
      )

    count
  end

  @doc "The number of rows of `table` matching the SQL `where` that the calling test's own transaction wrote."
  @spec own_count(module(), String.t(), String.t()) :: non_neg_integer()
  def own_count(repo, table, where \\ "true") do
    %{rows: [[count]]} =
      repo.query!("SELECT count(*) FROM #{table} WHERE (#{where}) AND #{written_here()}")

    count
  end

  @doc false
  @spec listen([module()]) :: :ok
  def listen(repos) do
    :persistent_term.put({__MODULE__, :repos}, repos)
    :persistent_term.put(__MODULE__, query_events(repos))
  end

  @doc false
  @spec repos() :: [module()]
  def repos, do: Enum.uniq(:persistent_term.get({__MODULE__, :repos}, []) ++ loaded_repos())

  defp events, do: :persistent_term.get(__MODULE__, nil) || query_events(loaded_repos())

  defp loaded_repos,
    do:
      for(
        {app, _description, _vsn} <- Application.loaded_applications(),
        repo <- LagrangeTestKit.Config.get_env(app, :ecto_repos, []),
        uniq: true,
        do: repo
      )

  defp query_events(repos), do: Enum.map(repos, &(&1.config()[:telemetry_prefix] ++ [:query]))

  defp events([name | _] = event) when is_atom(name), do: [event]
  defp events(events), do: events

  @doc false
  def forward(_event, _measurements, metadata, {test, handler, from}) do
    if issued_by?(from, test) do
      send(
        test,
        {handler,
         %{
           pid: self(),
           source: metadata[:source],
           sql: metadata[:query],
           params: metadata[:params],
           result: metadata[:result]
         }}
      )
    end
  end

  defp issued_by?(:self, test), do: self() == test

  defp issued_by?(:callers, test),
    do: self() == test or test in List.wrap(Process.get(:"$callers"))

  defp issued_by?(:any, _test), do: true
  defp issued_by?(pid, _test) when is_pid(pid), do: self() == pid

  defp settle(:self), do: 0
  defp settle(_from), do: 50

  defp drain(handler, wait, acc) do
    receive do
      {^handler, query} -> drain(handler, wait, [query | acc])
    after
      wait -> Enum.reverse(acc)
    end
  end
end
