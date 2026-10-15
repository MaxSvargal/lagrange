defmodule Axonn.Engine.Pipeline.Info do
  @moduledoc "Reads a pipeline declaration (`agents/FR-392`)."
  use Spark.InfoGenerator,
    extension: Axonn.Engine.Pipeline.Dsl.Extension,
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

  alias Axonn.Engine.Pipeline.Dsl

  @doc "The declared tools, in declaration order."
  @spec tools(module() | map()) :: [Dsl.Tool.t()]
  def tools(dsl), do: Spark.Dsl.Extension.get_entities(dsl, [:tools])

  @spec tool(module() | map(), atom()) :: {:ok, Dsl.Tool.t()} | :error
  def tool(dsl, name) do
    case Enum.find(tools(dsl), &(&1.name == name)) do
      nil -> :error
      tool -> {:ok, tool}
    end
  end

  @doc "The built `%Axonn.Engine.Pipeline.Stage{}` rows, in run order."
  @spec stages(module() | map()) :: [Axonn.Engine.Pipeline.Stage.t()]
  def stages(dsl), do: Spark.Dsl.Extension.get_persisted(dsl, :stages, [])

  @doc "The declared roles, retired ones included."
  @spec all_roles(module() | map()) :: [Dsl.Role.t()]
  def all_roles(dsl), do: dsl |> roles() |> Enum.filter(&match?(%Dsl.Role{}, &1))

  @spec passes(module() | map()) :: [Dsl.Pass.t()]
  def passes(dsl), do: dsl |> roles() |> Enum.filter(&match?(%Dsl.Pass{}, &1))

  @spec stage_entities(module() | map()) :: [Dsl.StageEntity.t()]
  def stage_entities(dsl), do: dsl |> pipeline() |> Enum.filter(&match?(%Dsl.StageEntity{}, &1))

  @doc "The name a run records for the pipeline, or `nil` when it declares none."
  @spec pipeline_name(module() | map()) :: atom() | nil
  def pipeline_name(dsl), do: Spark.Dsl.Extension.get_opt(dsl, [:identity], :pipeline_name)

  @doc "Whether a run of the pipeline belongs to a thread."
  @spec conversation?(module() | map()) :: boolean()
  def conversation?(dsl),
    do: Spark.Dsl.Extension.get_opt(dsl, [:identity], :conversation, true) != false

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

  @spec artifact(module() | map(), atom()) :: {:ok, Dsl.Artifact.t()} | :error
  def artifact(dsl, name) do
    case Enum.find(artifacts(dsl), &(&1.name == name)) do
      nil -> :error
      artifact -> {:ok, artifact}
    end
  end

  @spec retired_artifacts(module() | map()) :: [Dsl.Artifact.t()]
  def retired_artifacts(dsl), do: dsl |> all_artifacts() |> Enum.filter(& &1.retired?)

  @spec all_artifacts(module() | map()) :: [Dsl.Artifact.t()]
  def all_artifacts(dsl), do: Spark.Dsl.Extension.get_entities(dsl, [:artifacts])

  @spec retired_stages(module() | map()) :: [Dsl.RetiredStage.t()]
  def retired_stages(dsl),
    do: dsl |> pipeline() |> Enum.filter(&match?(%Dsl.RetiredStage{}, &1))
end
