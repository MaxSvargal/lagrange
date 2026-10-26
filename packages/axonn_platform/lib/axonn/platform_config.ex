defmodule Axonn.Platform.Config do
  use Boundary, top_level?: true, check: [in: false, out: false]
  @moduledoc """
  The platform's processes and repo as the host names them (`platform/FR-009`):
  `config :axonn_platform, Axonn.Platform` holds `pubsub:`, `task_supervisor:`
  and `oban:`; the repo is `config :axonn_resource, :repo`.
  """

  @app :axonn_platform

  @doc "Every key under `config :axonn_platform, Axonn.Platform`."
  @spec all() :: keyword()
  def all, do: Axonn.Config.get_env(@app, Axonn.Platform, [])

  @doc "Every key `app` configures."
  @spec all_env(atom()) :: keyword()
  def all_env(app), do: Application.get_all_env(app)

  @doc "The repo every platform resource and query writes through."
  @spec repo() :: module()
  defdelegate repo, to: Axonn.Resource

  @doc "The PubSub the platform broadcasts on."
  @spec pubsub() :: atom()
  def pubsub, do: Keyword.get(all(), :pubsub, Axonn.Platform.PubSub)

  @doc "The task supervisor the platform starts its unlinked work under."
  @spec task_supervisor() :: atom()
  def task_supervisor, do: Keyword.get(all(), :task_supervisor, Axonn.Platform.TaskSupervisor)

  @doc "The Oban instance the platform enqueues on."
  @spec oban() :: atom()
  def oban, do: Keyword.get(all(), :oban, Oban)

  @doc "The Oban queues the platform's workers run on, and its contexts' crontab."
  @spec jobs() :: [queues: keyword(), crontab: [{String.t(), module()}]]
  def jobs do
    [
      queues: [
        tenant_work: 10,
        notifications: 5,
        identity_mail: 2,
        effects: 5,
        metering_write: 10,
        billing_events: 2,
        tenancy_reconcile: 1,
        tenant_purge: 1,
        content_backfill: 1,
        hosting_reconcile: 1
      ],
      crontab:
        Axonn.Tenancy.crontab() ++
          Axonn.Accounts.crontab() ++ Axonn.Operators.crontab() ++ Axonn.Billing.crontab()
    ]
  end
end
