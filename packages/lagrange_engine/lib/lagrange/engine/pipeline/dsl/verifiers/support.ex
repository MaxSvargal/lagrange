defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.Support do
  @moduledoc "What the pipeline verifiers share: resolving a module and shaping an error."
  @moduledoc tier: :internal

  alias Spark.Dsl.Transformer

  @type mode :: :loaded | :compiled

  @doc """
  Whether `module` can be inspected: `:unknown` while the declaration still
  compiles and the module is not loaded, so the check waits for `:compiled`.
  """
  @spec available(module(), mode()) :: :yes | :no | :unknown
  def available(module, :loaded) when is_atom(module),
    do: if(Code.ensure_loaded?(module), do: :yes, else: :unknown)

  def available(module, :compiled) when is_atom(module) do
    case Code.ensure_compiled(module) do
      {:module, ^module} -> :yes
      {:error, _reason} -> :no
    end
  end

  def available(_not_a_module, _mode), do: :no

  @spec error(map(), [atom()], String.t()) :: Spark.Error.DslError.t()
  def error(dsl, path, message) do
    Spark.Error.DslError.exception(
      module: Transformer.get_persisted(dsl, :module),
      path: path,
      message: message
    )
  end

  @spec verdict([Spark.Error.DslError.t()]) :: :ok | {:error, [Spark.Error.DslError.t()]}
  def verdict([]), do: :ok
  def verdict(errors), do: {:error, errors}

  @doc "A stage key `{role, pass}` as it reads in an error."
  @spec name(term()) :: String.t()
  def name({role, nil}), do: inspect(role)
  def name({role, pass}), do: "#{inspect(role)}, #{inspect(pass)}"

  @doc """
  The artifact types the engine declares: `[]` for the engine's own
  declaration, `:unknown` while it is not loaded yet.
  """
  @spec engine_artifacts(map(), mode()) :: [atom()] | :unknown
  def engine_artifacts(dsl, mode) do
    cond do
      Transformer.get_persisted(dsl, :module) == Lagrange.Engine.Declaration ->
        []

      available(Lagrange.Engine.Declaration, mode) == :yes ->
        for artifact <- Lagrange.Engine.Pipeline.Info.artifacts(Lagrange.Engine.Declaration),
            do: artifact.name

      true ->
        :unknown
    end
  end

  @doc "The artifact types each gate kind produces, the engine's gates included once loaded."
  @spec gate_produces(map()) :: %{atom() => [atom()]}
  def gate_produces(dsl) do
    engine =
      if Transformer.get_persisted(dsl, :module) != Lagrange.Engine.Declaration and
           Code.ensure_loaded?(Lagrange.Engine.Declaration),
         do: Lagrange.Engine.Pipeline.Info.gates(Lagrange.Engine.Declaration),
         else: []

    for %Lagrange.Engine.Pipeline.Dsl.Gate{name: name, produces: produces} <-
          engine ++ Transformer.get_entities(dsl, [:gates]),
        into: %{},
        do: {name, produces}
  end
end
