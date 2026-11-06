defmodule Lagrange.Engine.Flow.Dsl.Transformers.ProcessDefaults do
  @moduledoc """
  Gives a flow declared with steps and no model step the defaults of a
  process (`engine/FR-562`): no conversation, no tenant model slot, and a
  `pipeline_name` from the underscored last segment of its module. A flow
  with a `:model` step or a `model` section, and a role and stage flow,
  keep the agent defaults, and an option the author wrote wins over either.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Engine.Flow.Dsl.Transformers.BuildSteps
  alias Lagrange.Engine.Flow.Step
  alias Spark.Dsl.Transformer

  @impl Spark.Dsl.Transformer
  def after?(BuildSteps), do: true
  def after?(_transformer), do: false

  @impl Spark.Dsl.Transformer
  def before?(Lagrange.Engine.Flow.Dsl.Transformers.Check), do: true
  def before?(Lagrange.Engine.Pipeline.Dsl.Transformers.Check), do: true
  def before?(_transformer), do: false

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    if Transformer.get_persisted(dsl, :flow_native?, false) and not agent?(dsl) do
      {:ok, dsl |> default_conversation() |> default_capacity() |> default_name()}
    else
      :ok
    end
  end

  defp agent?(dsl) do
    steps = Transformer.get_persisted(dsl, :flow_steps, [])

    Enum.any?(steps, &model_step?/1) or model_section?(dsl)
  end

  defp model_step?(%Step{executor: :model}), do: true

  defp model_step?(%Step{steps: children}) when is_list(children),
    do: Enum.any?(children, &model_step?/1)

  defp model_step?(_step), do: false

  defp model_section?(dsl) do
    case Map.get(dsl, [:model]) do
      %{opts: opts, entities: entities} -> opts != [] or entities != []
      _absent -> false
    end
  end

  defp default_conversation(dsl) do
    case Transformer.get_option(dsl, [:identity], :conversation) do
      nil -> Transformer.set_option(dsl, [:identity], :conversation, false)
      _declared -> dsl
    end
  end

  defp default_capacity(dsl) do
    capacity = Transformer.get_option(dsl, [:identity], :capacity) || []

    if Keyword.has_key?(capacity, :holds_tenant_slot?) do
      dsl
    else
      Transformer.set_option(
        dsl,
        [:identity],
        :capacity,
        Keyword.put(capacity, :holds_tenant_slot?, false)
      )
    end
  end

  defp default_name(dsl) do
    case Transformer.get_option(dsl, [:identity], :pipeline_name) do
      nil ->
        name =
          dsl
          |> Transformer.get_persisted(:module)
          |> Module.split()
          |> List.last()
          |> Macro.underscore()
          |> String.to_atom()

        Transformer.set_option(dsl, [:identity], :pipeline_name, name)

      _declared ->
        dsl
    end
  end
end
