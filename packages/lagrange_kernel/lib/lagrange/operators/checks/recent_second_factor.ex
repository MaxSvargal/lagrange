defmodule Lagrange.Operators.Checks.RecentSecondFactor do
  @moduledoc """
  Passes an enabled operator that confirmed a TOTP code in the last 10
  minutes.

  Matches the `%Operator{}` struct, never a key. The time is the one
  `Lagrange.Operators.confirm_second_factor/2` put in the operator's metadata,
  which the admin restores from its session on each mount.
  """
  @moduledoc tier: :public
  use Ash.Policy.SimpleCheck

  alias Lagrange.Operators.Operator

  @window_seconds 10 * 60

  @impl true
  def describe(_opts), do: "actor confirmed a second factor in the last 10 minutes"

  @impl true
  def match?(
        %Operator{disabled_at: nil, __metadata__: %{stepped_up_at: %DateTime{} = at}},
        _context,
        _opts
      ) do
    age = DateTime.diff(DateTime.utc_now(), at, :second)
    age >= 0 and age <= @window_seconds
  end

  def match?(_actor, _context, _opts), do: false
end
