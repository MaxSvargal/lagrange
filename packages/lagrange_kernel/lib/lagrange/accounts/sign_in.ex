defmodule Lagrange.Accounts.SignIn do
  @moduledoc """
  The configured product's sign-in methods and registration
  (`accounts/FR-059`): with no `sign_in` section, every method is on and
  anyone may register.
  """

  @methods [:password, :passkey, :magic_link]

  @doc "Is `method` (`:password`, `:passkey` or `:magic_link`) on for the configured product?"
  @spec method?(atom()) :: boolean()
  def method?(method),
    do: method in (Lagrange.Config.product_fact([:sign_in], :methods) || @methods)

  @doc "May a person register without an invitation?"
  @spec open_registration?() :: boolean()
  def open_registration?,
    do: (Lagrange.Config.product_fact([:sign_in], :registration) || :open) == :open
end
