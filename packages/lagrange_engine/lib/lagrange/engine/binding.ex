defmodule Lagrange.Engine.Binding do
  @moduledoc """
  The engine's port lookup (`engine/FR-445`): a port's implementation is the
  one bound in the calling process, else in the nearest process along its
  `Lagrange.Owner.chain/0`, else `config :lagrange_engine, Lagrange.Engine`.
  """
  @moduledoc tier: :public

  @type key :: :harness | :models | :store | :workspace | :tenants | :meter | :clock

  @ports [:harness, :models, :store, :workspace, :tenants, :meter, :clock]

  @doc "Every port key."
  @spec ports() :: [key()]
  def ports, do: @ports

  @doc """
  Calls `callback` of the implementation bound to `key` inside a
  `[:lagrange, :port, key, callback]` span (`observability/FR-001`).
  """
  @spec call(key(), atom(), list()) :: term()
  def call(key, callback, args) when is_atom(callback) and is_list(args) do
    module = impl(key)

    Lagrange.Resource.Span.span(
      [:lagrange, :port, key, callback],
      %{port: key, callback: callback},
      fn ->
        apply(module, callback, args)
      end
    )
  end

  @doc "The implementation of the port named by `key` for the calling process."
  @spec impl(key()) :: module()
  def impl(key) do
    case lookup({__MODULE__, key}) do
      nil -> Lagrange.Engine.Config.port(key)
      module -> module
    end
  end

  @doc "Binds `key` to `module` for the calling process and the processes it starts."
  @spec bind(key(), module()) :: :ok
  def bind(key, module) when is_atom(key) and is_atom(module) do
    Process.put({__MODULE__, key}, module)
    :ok
  end

  @doc "Binds `key` to `module` for every process with no binding of its own; answers the module it replaces."
  @spec share(key(), module()) :: module()
  def share(key, module) when is_atom(key) and is_atom(module) do
    Lagrange.Engine.Config.put(key, module)
  end

  @doc "The value under `key` in the calling process's dictionary, else the nearest along its owner chain."
  @spec lookup(term()) :: term()
  defdelegate lookup(key), to: Lagrange.Resource.Binding
end
