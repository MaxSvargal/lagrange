defmodule Lagrange.Engine.Executors.Model do
  @moduledoc """
  The model harness as a stage's executor (`engine/FR-414/S1`): the stage's
  role plans, checks and executes through `Lagrange.Engine.Roles.Base.run/1`.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Engine.Executor

  alias Lagrange.Engine.Roles.Base
  alias Lagrange.Engine.Harness
  alias Lagrange.Engine.Models

  @version_key {__MODULE__, :version}

  @spec executor_id() :: :model_harness
  def executor_id, do: :model_harness

  @doc "The harness binary's digest; read once per node, and again while it is unavailable."
  @spec version() :: String.t()
  def version do
    case :persistent_term.get(@version_key, nil) do
      nil -> binary_digest()
      version -> version
    end
  end

  defp binary_digest do
    case Harness.executable_evidence() do
      %{digest: digest} when is_binary(digest) ->
        version = "cli:" <> digest
        :persistent_term.put(@version_key, version)
        version

      _unavailable ->
        "cli:unavailable"
    end
  rescue
    _error -> "cli:unavailable"
  end

  @spec deterministic?() :: false
  def deterministic?, do: false

  @impl true
  def identity(_pipeline, _decl) do
    %{executor: :model, executor_id: executor_id(), version: version(), deterministic?: false}
  end

  @impl true
  def implementation(_pipeline, decl), do: Base.module_for(decl.role)

  @impl true
  def run(context, _pipeline, _decl), do: Base.run(context)

  @impl true
  def bounds(_pipeline, decl) do
    Models.bounds(decl.role)
  end

  @impl true
  def estimate(_pipeline, _decl, _inputs), do: :unknown
end
