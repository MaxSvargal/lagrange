defmodule AxonnApp.Clock do
  @moduledoc """
  The product's clock (`testing/FR-056`): `DateTime.utc_now/0`, or the
  calling test's frozen time when `config :axonn_app, test_kit: true` is set
  at compile time.
  """

  if Application.compile_env(:axonn_app, :test_kit, false) do
    @kit Axonn.TestKit.Clock
    @doc "Now, in UTC."
    def now, do: apply(@kit, :current, []) || DateTime.utc_now()
  else
    @doc "Now, in UTC."
    def now, do: DateTime.utc_now()
  end
end
