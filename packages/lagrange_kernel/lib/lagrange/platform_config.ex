defmodule Lagrange.Platform.Config do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The platform's processes, repo and name as the host names them (`platform/FR-009`):
  `config :lagrange_platform, Lagrange.Platform` holds `pubsub:`, `task_supervisor:`,
  `oban:`, `product_name:` and `root_extras:`; the repo is `config :lagrange_resource, :repo`.
  """

  @app :lagrange_platform

  @doc "Every key under `config :lagrange_platform, Lagrange.Platform`."
  @spec all() :: keyword()
  def all, do: Lagrange.Config.get_env(@app, Lagrange.Platform, [])

  @doc "Every key `app` configures."
  @spec all_env(atom()) :: keyword()
  def all_env(app), do: Application.get_all_env(app)

  @doc "The repo every platform resource and query writes through."
  @spec repo() :: module()
  defdelegate repo, to: Lagrange.Resource

  @doc "The PubSub the platform broadcasts on."
  @spec pubsub() :: atom()
  def pubsub, do: Keyword.get(all(), :pubsub, Lagrange.Platform.PubSub)

  @doc "The task supervisor the platform starts its unlinked work under."
  @spec task_supervisor() :: atom()
  def task_supervisor, do: Keyword.get(all(), :task_supervisor, Lagrange.Platform.TaskSupervisor)

  @doc "The name a person reads for the product: in its pages, mail, passkeys and commit trailers."
  @spec product_name() :: String.t()
  defdelegate product_name, to: Lagrange.Config

  @doc "The `{module, function}` component the root layout renders first in `<body>`, or nil."
  @spec root_extras() :: {module(), atom()} | nil
  def root_extras, do: Keyword.get(all(), :root_extras)

  @doc "The Oban instance the platform enqueues on."
  @spec oban() :: atom()
  def oban, do: Keyword.get(all(), :oban, Oban)

  @doc "The Oban queues the platform's workers run on (`platform/FR-071`), and its contexts' crontab."
  @spec jobs() :: [queues: keyword(), crontab: [{String.t(), module()}]]
  def jobs do
    layers = [Lagrange.Platform.Kernel, Lagrange.Billing.Extension]

    [
      queues: Enum.flat_map(layers, &Lagrange.Extension.get(&1, :queues)),
      crontab: Enum.flat_map(layers, &Lagrange.Extension.get(&1, :crontab))
    ]
  end
end
