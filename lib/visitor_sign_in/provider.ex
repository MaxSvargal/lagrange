defmodule VisitorSignIn.Provider do
  @moduledoc """
  A sign-in provider (`accounts/FR-097`). `start/2` begins a sign-in: a
  redirect to the provider or a mail sent. `finish/2` turns the provider's
  answer into an identity only once, only within its time and only when it
  is unaltered; `VisitorSignIn.ProviderCase` checks a provider holds to it.
  """

  @callback start(params :: map(), ctx :: VisitorSignIn.ctx()) ::
              {:redirect, String.t()} | {:sent, :mail} | {:error, term()}
  @callback finish(params :: map(), ctx :: VisitorSignIn.ctx()) ::
              {:ok, VisitorSignIn.identity()} | {:error, :expired | :replayed | :invalid}
end
