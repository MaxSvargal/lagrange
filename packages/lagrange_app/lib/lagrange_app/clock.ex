defmodule LagrangeApp.Clock do
  @moduledoc """
  The product's clock (`testing/FR-056`): `DateTime.utc_now/0`, or the
  calling test's frozen time when `config :lagrange_app, test_kit: true` is set
  at compile time.
  """
  @moduledoc tier: :public

  if Application.compile_env(:lagrange_app, :test_kit, false) and
       Code.ensure_loaded?(LagrangeTestKit.Clock) do
    @kit LagrangeTestKit.Clock
    @doc "Now, in UTC."
    def now, do: apply(@kit, :current, []) || DateTime.utc_now()
  else
    @doc "Now, in UTC."
    def now, do: DateTime.utc_now()
  end
end
