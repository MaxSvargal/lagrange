defmodule Axonn.ModelAccess.Config do
  @moduledoc """
  ModelAccess's configuration (`model-access/FR-043`): a module's settings are
  `config :axonn_model_access, <module>`; `config :axonn_model_access,
  Axonn.ModelAccess` holds `pubsub:` and `task_supervisor:`, which default to
  the platform's.
  """

  @app :axonn_model_access

  @doc "Every key under `config :axonn_model_access, Axonn.ModelAccess`."
  @spec all() :: keyword()
  def all, do: Axonn.Config.get_env(@app, Axonn.ModelAccess, [])

  @doc "The settings of `module`, `config :axonn_model_access, module`."
  @spec of(module()) :: keyword()
  def of(module), do: Axonn.Config.get_env(@app, module, [])

  @doc "The PubSub ModelAccess broadcasts on."
  @spec pubsub() :: atom()
  def pubsub, do: Keyword.get_lazy(all(), :pubsub, &Axonn.Platform.Config.pubsub/0)

  @doc "The task supervisor ModelAccess starts its unlinked work under."
  @spec task_supervisor() :: atom()
  def task_supervisor,
    do: Keyword.get_lazy(all(), :task_supervisor, &Axonn.Platform.Config.task_supervisor/0)
end
