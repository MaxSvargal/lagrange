defmodule OrderCore.Store do
  @moduledoc """
  Where orders, holds and promo uses are kept: `OrderCore.Store.Memory` for
  tests and previews, `OrderCore.Store.Ecto` for an application's database.

  A store keeps values under `{kind, id}` keys. `transaction/2` runs a
  function that answers `{:ok, value}` or `{:error, reason}`; an error
  undoes every write. `lock/2` holds a key until the transaction ends.
  """

  defstruct [:module, :ref]

  @type t :: %__MODULE__{module: module(), ref: term()}
  @type tx :: %__MODULE__{module: module(), ref: term()}
  @type key :: {atom(), term()}

  @callback transaction(ref :: term(), (tx() -> {:ok, term()} | {:error, term()})) ::
              {:ok, term()} | {:error, term()}
  @callback lock(tx(), key()) :: :ok
  @callback get(t() | tx(), key()) :: term() | nil
  @callback put(tx(), key(), term() | nil) :: :ok
  @callback list(t() | tx(), kind :: atom()) :: [{key(), term()}]

  @spec transaction(t(), (tx() -> {:ok, term()} | {:error, term()})) ::
          {:ok, term()} | {:error, term()}
  def transaction(%__MODULE__{module: module, ref: ref}, fun), do: module.transaction(ref, fun)

  @spec lock(tx(), key()) :: :ok
  def lock(%__MODULE__{module: module} = tx, key), do: module.lock(tx, key)

  @spec get(t() | tx(), key()) :: term() | nil
  def get(%__MODULE__{module: module} = store, key), do: module.get(store, key)

  @spec put(tx(), key(), term() | nil) :: :ok
  def put(%__MODULE__{module: module} = tx, key, value), do: module.put(tx, key, value)

  @spec list(t() | tx(), atom()) :: [{key(), term()}]
  def list(%__MODULE__{module: module} = store, kind), do: module.list(store, kind)

  @doc "Writes `value` under `key` in a transaction of its own."
  @spec write(t(), key(), term()) :: :ok
  def write(store, key, value) do
    {:ok, :ok} =
      transaction(store, fn tx ->
        :ok = lock(tx, key)
        {:ok, put(tx, key, value)}
      end)

    :ok
  end
end
