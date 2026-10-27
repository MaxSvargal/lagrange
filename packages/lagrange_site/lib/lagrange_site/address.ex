defmodule LagrangeSite.Address do
  @moduledoc """
  Where a fetch may go, decided by the caller's destination policy: the
  `:destination` option, a module whose `resolve/2` answers
  `{:ok, destination}` or `{:error, refusal}`. With no policy given, every
  address is refused.
  """

  @type refusal :: %{required(:kind) => atom(), optional(atom()) => term()}

  @type destination :: %{
          uri: URI.t(),
          host: String.t(),
          port: :inet.port_number(),
          scheme: :http | :https,
          address: :inet.ip_address()
        }

  @doc "The destination `url` may connect to under `opts[:destination]`, or why it may not."
  @spec resolve(String.t(), keyword()) :: {:ok, destination()} | {:error, refusal()}
  def resolve(url, opts \\ []) when is_binary(url) do
    case Keyword.get(opts, :destination) do
      nil -> {:error, %{kind: :destination_unset, url: url}}
      policy when is_atom(policy) -> policy.resolve(url, Keyword.delete(opts, :destination))
    end
  end
end
