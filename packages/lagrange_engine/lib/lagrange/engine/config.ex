defmodule Lagrange.Engine.Config do
  @moduledoc """
  The engine's configuration, `config :lagrange_engine, Lagrange.Engine`
  (`engine/FR-451`): its ports, pipeline registry, PubSub, task supervisor and
  Oban instance. A module's own settings are `config :lagrange_engine, <module>`.
  """
  @moduledoc tier: :public

  @app :lagrange_engine

  @doc "Every key under `config :lagrange_engine, Lagrange.Engine`."
  @spec all() :: keyword()
  def all, do: Lagrange.Config.get_env(@app, Lagrange.Engine, [])

  @doc "The value of `key` under `Lagrange.Engine`, or `default`."
  @spec get(atom(), term()) :: term()
  def get(key, default \\ nil), do: Keyword.get(all(), key, default)

  @doc "The value of `key` under `Lagrange.Engine`; raises when it is not set."
  @spec fetch!(atom()) :: term()
  def fetch!(key) do
    case Keyword.fetch(all(), key) do
      {:ok, value} ->
        value

      :error ->
        raise ArgumentError, "config :lagrange_engine, Lagrange.Engine, #{key}: is not set"
    end
  end

  @doc "Sets `key` under `Lagrange.Engine`; answers the value it replaces."
  @spec put(atom(), term()) :: term()
  def put(key, value) do
    env = all()
    Application.put_env(@app, Lagrange.Engine, Keyword.put(env, key, value))
    Keyword.get(env, key)
  end

  @doc "The settings of `module`, `config :lagrange_engine, module`."
  @spec of(module()) :: keyword()
  def of(module), do: Lagrange.Config.get_env(@app, module, [])

  @doc "The effort ladders, `config :lagrange_engine, Lagrange.Engine.Roles.Model, efforts:`."
  @spec efforts() :: keyword([String.t()])
  def efforts, do: Keyword.get(of(Lagrange.Engine.Roles.Model), :efforts, summarizer: ~w(medium))

  @doc "The implementation of the port `key`."
  @spec port(atom()) :: module()
  def port(key), do: fetch!(key)

  @doc """
  The product's pipeline registry (`engine/FR-475`, `platform/FR-102`), with none declared
  one of no pipelines. A suite's `:pipelines` key replaces it for that suite.
  """
  @spec pipelines() :: module()
  def pipelines do
    get(:pipelines) || Lagrange.Config.product_fact([:engine], :pipelines) ||
      Lagrange.Engine.Registry.Empty
  end

  @doc "The PubSub the engine broadcasts on: `pubsub:`, else the one its supervisor starts."
  @spec pubsub() :: atom()
  def pubsub, do: get(:pubsub, Lagrange.Engine.PubSub)

  @doc "The task supervisor the engine starts its unlinked work under."
  @spec task_supervisor() :: atom()
  def task_supervisor, do: get(:task_supervisor, Lagrange.Engine.TaskSupervisor)

  @doc "The Oban instance the engine enqueues on."
  @spec oban() :: atom()
  def oban, do: get(:oban, Oban)

  @doc """
  The Oban queues and their limits: `queues:` as a list, or as an `{m, f, a}`
  the host answers; else the running instance's, or with none running the
  engine's own (`Lagrange.Engine.Kernel.queues/0`).
  """
  @spec queues() :: keyword()
  def queues do
    case get(:queues) do
      {module, function, args} -> apply(module, function, args)
      queues when is_list(queues) -> queues
      nil -> running_queues()
    end
  end

  @doc "The Oban queues the engine's workers run on, and the engine's crontab."
  @spec jobs() :: [queues: keyword(), crontab: [{String.t(), module()}]]
  def jobs,
    do: [queues: Lagrange.Engine.Kernel.queues(), crontab: Lagrange.Engine.Kernel.crontab()]

  defp running_queues do
    Oban.config(oban()).queues
  rescue
    RuntimeError -> Lagrange.Engine.Kernel.queues()
  end
end
