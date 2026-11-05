defmodule Lagrange.Hosting.Routing.Targets do
  @moduledoc """
  What Routing reads about the environments and projects it routes to, from
  the context configured under `config :lagrange_hosting, Lagrange.Hosting.Routing.Targets,
  implementation:` (`platform/FR-012`).
  """
  @moduledoc tier: :extension

  @typedoc "An environment's id, as Routing stores it."
  @type environment_id :: String.t()

  @doc "The tenant that owns the environment's project, or `nil` when there is none."
  @callback owner_ref(environment_id()) :: String.t() | nil

  @doc "The project, carrying at least `id`, `name` and `owner_ref`."
  @callback project(project_id :: String.t()) ::
              {:ok, %{id: String.t(), name: String.t(), owner_ref: term()}} | {:error, term()}

  @doc "The environment's purpose."
  @callback purpose(environment_id()) ::
              {:ok, :development | :staging | :production} | {:error, term()}

  @doc """
  The recorded address of each running environment among the ids, keyed by id,
  leaving out one whose in-place replacement is not yet live.
  """
  @callback upstreams([environment_id()]) :: %{environment_id() => String.t()}

  def owner_ref(environment_id), do: implementation().owner_ref(environment_id)
  def project(project_id), do: implementation().project(project_id)
  def purpose(environment_id), do: implementation().purpose(environment_id)
  def upstreams(environment_ids), do: implementation().upstreams(environment_ids)

  defp implementation do
    :lagrange_hosting |> Lagrange.Config.fetch_env!(__MODULE__) |> Keyword.fetch!(:implementation)
  end
end
