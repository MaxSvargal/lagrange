defmodule Lagrange.Engine.Pipeline.Info do
  @moduledoc "Reads a pipeline declaration (`agents/FR-392`)."
  @moduledoc tier: :public
  use Spark.InfoGenerator,
    extension: Lagrange.Engine.Pipeline.Dsl.Extension,
    sections: [
      :roles,
      :checks,
      :pipeline,
      :routes,
      :gates,
      :causes,
      :lifecycle,
      :prompt,
      :profile,
      :observe
    ]

  alias Lagrange.Engine.Pipeline.Dsl

  @doc "The declared tools, in declaration order."
  @spec tools(module() | map()) :: [Dsl.Tool.t()]
  def tools(dsl), do: Spark.Dsl.Extension.get_entities(dsl, [:tools])

  @doc "The declared tool named `name`."
  @spec tool(module() | map(), atom()) :: {:ok, Dsl.Tool.t()} | :error
  def tool(dsl, name) do
    case Enum.find(tools(dsl), &(&1.name == name)) do
      nil -> :error
      tool -> {:ok, tool}
    end
  end

  @doc "The built `%Lagrange.Engine.Pipeline.Stage{}` rows, in run order."
  @spec stages(module() | map()) :: [Lagrange.Engine.Pipeline.Stage.t()]
  def stages(dsl), do: Spark.Dsl.Extension.get_persisted(dsl, :stages, [])

  @doc "The declared roles, retired ones included."
  @spec all_roles(module() | map()) :: [Dsl.Role.t()]
  def all_roles(dsl), do: dsl |> roles() |> Enum.filter(&match?(%Dsl.Role{}, &1))

  @doc "The declared passes of roles that run more than once."
  @spec passes(module() | map()) :: [Dsl.Pass.t()]
  def passes(dsl), do: dsl |> roles() |> Enum.filter(&match?(%Dsl.Pass{}, &1))

  @doc "The declared `stage` entities, before the stages are built."
  @spec stage_entities(module() | map()) :: [Dsl.StageEntity.t()]
  def stage_entities(dsl), do: dsl |> pipeline() |> Enum.filter(&match?(%Dsl.StageEntity{}, &1))

  @doc "The name a run records for the pipeline, or `nil` when it declares none."
  @spec pipeline_name(module() | map()) :: atom() | nil
  def pipeline_name(dsl), do: Spark.Dsl.Extension.get_opt(dsl, [:identity], :pipeline_name)

  @doc "Whether a run of the pipeline belongs to a thread."
  @spec conversation?(module() | map()) :: boolean()
  def conversation?(dsl),
    do: Spark.Dsl.Extension.get_opt(dsl, [:identity], :conversation, true) != false

  # What a spent verification bound does, `:fail` or `:park` (`engine/FR-561`).
  @doc false
  @spec on_bound(module() | map()) :: :fail | :park
  def on_bound(dsl), do: Spark.Dsl.Extension.get_opt(dsl, [:identity], :on_bound, :fail)

  @doc "The declared capacity: `stage_cap` (integer, MFA or nil) and `holds_tenant_slot?`."
  @spec capacity(module() | map()) :: %{stage_cap: term(), holds_tenant_slot?: boolean()}
  def capacity(dsl) do
    declared = Spark.Dsl.Extension.get_opt(dsl, [:identity], :capacity, []) || []

    %{
      stage_cap: Keyword.get(declared, :stage_cap),
      holds_tenant_slot?: Keyword.get(declared, :holds_tenant_slot?, true)
    }
  end

  @doc "The artifact types the declaration produces or is supplied, retired ones left out."
  @spec artifacts(module() | map()) :: [Dsl.Artifact.t()]
  def artifacts(dsl), do: dsl |> all_artifacts() |> Enum.reject(& &1.retired?)

  @doc "The live artifact type named `name`."
  @spec artifact(module() | map(), atom()) :: {:ok, Dsl.Artifact.t()} | :error
  def artifact(dsl, name) do
    case Enum.find(artifacts(dsl), &(&1.name == name)) do
      nil -> :error
      artifact -> {:ok, artifact}
    end
  end

  @doc "Every declared artifact type, retired ones included."
  @spec all_artifacts(module() | map()) :: [Dsl.Artifact.t()]
  def all_artifacts(dsl), do: Spark.Dsl.Extension.get_entities(dsl, [:artifacts])

  @doc "The retired stages, each read as the stage that replaced it."
  @spec retired_stages(module() | map()) :: [Dsl.RetiredStage.t()]
  def retired_stages(dsl),
    do: dsl |> pipeline() |> Enum.filter(&match?(%Dsl.RetiredStage{}, &1))
end
