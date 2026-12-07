defmodule PaymentProviders.Clock do
  @moduledoc """
  The time renewals are scheduled by: the system's UTC time, moved by the
  `:offset` option in seconds when the caller passes one. The fake
  provider's movable clock is `PaymentProviders.Providers.Fake.now/0`.
  """
  @moduledoc tier: :public

  @doc "Now, `offset` seconds ahead of the system."
  @spec now(keyword()) :: DateTime.t()
  def now(opts \\ []),
    do: DateTime.add(DateTime.utc_now(), Keyword.get(opts, :offset, 0), :second)
end
