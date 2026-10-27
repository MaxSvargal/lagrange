defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.ArtifactStorage do
  @moduledoc """
  Every declared artifact type is stored in a way the engine can record:
  `:unrecorded` carries a reason, `{:record, resource}` names an Ash resource,
  and a durable type is never an object (`engine/FR-399`, `agents/FR-439`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Lagrange.Engine.Pipeline.Info

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    for artifact <- Info.artifacts(dsl),
        message <- stored_messages(artifact, mode) ++ durable_messages(artifact) do
      Support.error(
        dsl,
        [:artifacts, :artifact, artifact.name],
        "artifact #{inspect(artifact.name)}: #{message}"
      )
    end
  end

  defp stored_messages(%{stored: :unrecorded, reason: reason}, _mode) do
    if is_binary(reason) and String.trim(reason) != "",
      do: [],
      else: ["stored :unrecorded needs a reason saying why it is not recorded"]
  end

  defp stored_messages(%{stored: stored}, _mode) when stored in [:inline, :object], do: []

  defp stored_messages(%{stored: {:record, resource}}, mode) when is_atom(resource) do
    case Support.available(resource, mode) do
      :unknown ->
        []

      :no ->
        ["stored {:record, #{inspect(resource)}} names a module that does not exist"]

      :yes ->
        if resource?(resource),
          do: [],
          else: [
            "stored {:record, #{inspect(resource)}} names a module that is not an Ash resource"
          ]
    end
  end

  defp stored_messages(%{stored: stored}, _mode),
    do: [
      "stored #{inspect(stored)} is none of :inline, :object, {:record, resource} or :unrecorded"
    ]

  defp resource?(module) do
    function_exported?(module, :spark_dsl_config, 0) and
      Map.has_key?(module.spark_dsl_config()[:persist] || %{}, :primary_key)
  end

  defp durable_messages(%{durable: true, stored: :object}),
    do: ["durable true cannot be stored :object: an object write is outside the transaction"]

  defp durable_messages(%{durable: true, stored: :unrecorded}),
    do: ["durable true cannot be stored :unrecorded"]

  defp durable_messages(_artifact), do: []
end
