defmodule LagrangeWeb.Passkeys.Backend do
  @moduledoc """
  What a passkeys page supplies to `LagrangeWeb.Passkeys`: the passkeys of
  one actor and the four actions on them.
  """
  @moduledoc tier: :public

  @type actor :: term()
  @type passkey :: %{required(:id) => term(), required(:name) => String.t(), optional(any) => any}

  @callback list(actor) :: [passkey]
  @callback registration(actor, exclude :: [binary()]) :: {:ok, map()} | {:error, term()}
  @callback register(actor, challenge_id :: String.t(), credential :: map()) ::
              {:ok, passkey} | {:error, term()}
  @callback rename(actor, passkey, name :: String.t()) :: {:ok, passkey} | {:error, term()}
  @callback remove(actor, passkey) :: :ok | {:error, term()}
end
