defmodule Lagrange.Platform.Repo.PoolSize do
  @moduledoc """
  A release repository's connection count when none is configured, and the
  boot check that the server has room for it (`deployment/FR-030`,
  `platform/FR-052`).
  """
  @moduledoc tier: :public
  require Logger

  @doc """
  Two connections per scheduler for requests, plus one per job slot of the
  queues Oban runs, `Lagrange.Platform.oban_config/2` over
  `config :<otp_app>, Oban`, one per `concurrency` slot of every `otp_app`
  config entry marked `holds_connections?: true`, and those each package counts
  by the `{module, function, args}` it names under its app env
  `connection_holders`. Each option overrides what the node's config says.
  """
  @spec default(keyword()) :: pos_integer()
  def default(opts \\ []) do
    otp_app = Keyword.get(opts, :otp_app)
    schedulers = Keyword.get_lazy(opts, :schedulers, &System.schedulers_online/0)
    queues = Keyword.get_lazy(opts, :queues, fn -> queues(otp_app) end)

    stages =
      Keyword.get_lazy(opts, :stages, fn ->
        marked = if otp_app, do: Lagrange.Platform.Config.all_env(otp_app), else: []

        Enum.sum(Enum.map(marked, fn {_key, value} -> holder_slots(value) end)) +
          Enum.sum(
            Enum.map(Lagrange.Config.gathered(:connection_holders), fn {module, function, args} ->
              apply(module, function, args)
            end)
          )
      end)

    2 * schedulers + Enum.sum(Enum.map(queues, &slots/1)) + stages
  end

  defp queues(otp_app) do
    config = if otp_app, do: Lagrange.Config.get_env(otp_app, Oban, []), else: []

    if is_list(Keyword.get(config, :queues, [])),
      do: Lagrange.Platform.oban_config(nil, config)[:queues],
      else: []
  end

  defp holder_slots(config) when is_list(config) do
    if Keyword.keyword?(config) and config[:holds_connections?],
      do: config[:concurrency] || 0,
      else: 0
  end

  defp holder_slots(_config), do: 0

  defp slots({_queue, limit}) when is_integer(limit), do: limit
  defp slots({_queue, opts}) when is_list(opts), do: Keyword.get(opts, :limit, 0)
  defp slots(_paused), do: 0

  @doc """
  The warning a node logs when the server could not open a second pool this
  size, as a rolling restart does, or `nil`.
  """
  @spec shortfall(pos_integer(), %{
          max: non_neg_integer(),
          reserved: non_neg_integer(),
          open: non_neg_integer()
        }) :: String.t() | nil
  def shortfall(pool_size, %{max: max, reserved: reserved, open: open}) do
    free = max - reserved - open

    if free < pool_size do
      "the pool opens #{pool_size} connections and the server has #{free} free " <>
        "(max_connections #{max}, #{reserved} reserved, #{open} open): a second node " <>
        "of this size, as a rolling restart starts, would be refused. Raise " <>
        "max_connections or set POOL_SIZE."
    end
  end

  @doc false
  @spec check(module()) :: :ok
  def check(repo) do
    config = repo.config()

    if config[:pool] != Ecto.Adapters.SQL.Sandbox do
      %{rows: [[max, reserved, open]]} =
        repo.query!("""
        SELECT current_setting('max_connections')::int,
               current_setting('superuser_reserved_connections')::int
                 + current_setting('reserved_connections')::int,
               count(*)::int
        FROM pg_stat_activity WHERE backend_type = 'client backend'
        """)

      if message = shortfall(config[:pool_size], %{max: max, reserved: reserved, open: open}),
        do: Logger.warning("#{inspect(repo)}: #{message}")
    end

    :ok
  rescue
    error -> Logger.warning("#{inspect(repo)} pool check failed: #{Exception.message(error)}")
  end
end
