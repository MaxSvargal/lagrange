defmodule VisitorSignIn do
  @moduledoc """
  Signs a web application's visitors in (`accounts/FR-097` to
  `accounts/FR-102`): providers behind one behaviour,
  `VisitorSignIn.Provider`, linking by verified email and a session bound
  to one host. It needs no framework beyond Plug.

  A provider is called with a context map:

    * `:host` and `:secret`, the host the visitor is on and its secret;
    * `:settings` and `:secrets`, the provider's settings and credentials;
    * `:store`, a `VisitorSignIn.Store` as `{module, arg}`;
    * `:now`, the Unix time in seconds, the system's when absent;
    * `:browser`, an id bound to the visitor's browser, for providers that
      redirect.
  """

  @type identity :: %{
          provider: atom(),
          subject: String.t(),
          email: String.t() | nil,
          email_verified?: boolean(),
          name: String.t() | nil
        }

  @type ctx :: map()

  @doc "The context's Unix time in seconds."
  @spec now(ctx()) :: integer()
  def now(ctx), do: Map.get_lazy(ctx, :now, fn -> System.system_time(:second) end)
end
