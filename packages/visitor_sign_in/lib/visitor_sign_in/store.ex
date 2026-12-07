defmodule VisitorSignIn.Store do
  @moduledoc """
  Where providers and sessions keep single-use entries (`accounts/FR-097`),
  as `{module, arg}`: `VisitorSignIn.Store.Memory` for tests and one node,
  `VisitorSignIn.Store.Ecto` for an application's database. An entry has a
  kind, a key, a value, an optional subject and an expiry in Unix seconds.
  """

  @type t :: {module(), term()}
  @type refusal :: :invalid | :expired | :replayed

  @callback put(
              arg :: term(),
              kind :: atom(),
              key :: binary(),
              value :: term(),
              subject :: String.t() | nil,
              expires_at :: integer()
            ) :: :ok
  @callback peek(arg :: term(), kind :: atom(), key :: binary(), now :: integer()) ::
              {:ok, term()} | {:error, refusal()}
  @callback spend(arg :: term(), kind :: atom(), key :: binary(), now :: integer()) ::
              {:ok, term()} | {:error, refusal()}
  @callback claim(arg :: term(), kind :: atom(), key :: binary(), expires_at :: integer()) ::
              :ok | {:error, :replayed}
  @callback touch(arg :: term(), kind :: atom(), key :: binary(), expires_at :: integer()) :: :ok
  @callback hit(
              arg :: term(),
              kind :: atom(),
              key :: binary(),
              now :: integer(),
              window :: pos_integer()
            ) :: pos_integer()
  @callback drop_subject(arg :: term(), kind :: atom(), subject :: String.t()) :: :ok

  @doc "Keeps `value` under `kind` and `key` until `expires_at`."
  def put({mod, arg}, kind, key, value, subject \\ nil, expires_at),
    do: mod.put(arg, kind, key, value, subject, expires_at)

  @doc "The live, unspent entry's value, leaving it unspent."
  def peek({mod, arg}, kind, key, now), do: mod.peek(arg, kind, key, now)

  @doc "The live, unspent entry's value, spending it: a second spend is `:replayed`."
  def spend({mod, arg}, kind, key, now), do: mod.spend(arg, kind, key, now)

  @doc "Records `key` once: a second claim is `:replayed`."
  def claim({mod, arg}, kind, key, expires_at), do: mod.claim(arg, kind, key, expires_at)

  @doc "Moves an entry's expiry."
  def touch({mod, arg}, kind, key, expires_at), do: mod.touch(arg, kind, key, expires_at)

  @doc "Counts one hit on `key` and answers the hits within the last `window` seconds."
  def hit({mod, arg}, kind, key, now, window), do: mod.hit(arg, kind, key, now, window)

  @doc "Spends every entry of `kind` held by `subject`."
  def drop_subject({mod, arg}, kind, subject), do: mod.drop_subject(arg, kind, subject)

  @doc "The SHA-256 of `token`, the key a secret token is stored under."
  @spec digest(binary()) :: binary()
  def digest(token), do: Base.url_encode64(:crypto.hash(:sha256, token), padding: false)
end
