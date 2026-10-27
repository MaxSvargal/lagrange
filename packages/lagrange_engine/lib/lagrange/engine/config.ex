defmodule Lagrange.Engine.Config do
  @moduledoc """
  The engine's configuration, `config :lagrange_engine, Lagrange.Engine`
  (`engine/FR-451`): its ports, pipeline registry, PubSub, task supervisor and
  Oban instance. A module's own settings are `config :lagrange_engine, <module>`.
  """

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
      {:ok, value} -> value
      :error -> raise ArgumentError, "config :lagrange_engine, Lagrange.Engine, #{key}: is not set"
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

  @doc "The implementation of the port `key`."
  @spec port(atom()) :: module()
  def port(key), do: fetch!(key)

  @doc "The host's pipeline registry (`engine/FR-475`)."
  @spec pipelines() :: module()
  def pipelines, do: fetch!(:pipelines)

  @doc "The PubSub the engine broadcasts on."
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
  the host answers; else the running instance's.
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
  def jobs do
    [
      queues: [stages: 10, run_reconcile: 1, experiments: 1, trigger_convergence: 4],
      crontab: [
        {"* * * * *", Lagrange.Engine.Workers.RunReconcileWorker},
        {"* * * * *", Lagrange.Engine.Workers.BudgetLiftWorker},
        {"*/15 * * * *", Lagrange.Engine.Evals.Experiments.GuardrailWorker},
        {"17 4 * * *", Lagrange.Engine.Workers.RawCaptureSweepWorker},
        {"47 4 * * *", Lagrange.Engine.Workers.CompactRunHistoryWorker}
      ]
    ]
  end

  defp running_queues do
    Oban.config(oban()).queues
  rescue
    RuntimeError -> []
  end
end
