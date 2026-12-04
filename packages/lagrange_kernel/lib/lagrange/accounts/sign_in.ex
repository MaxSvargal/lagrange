defmodule Lagrange.Accounts.SignIn do
  @moduledoc """
  The configured product's sign-in methods and registration
  (`accounts/FR-059`): with no `sign_in` section, every method is on and
  anyone may register.
  """
  @moduledoc tier: :extension

  @methods [:password, :passkey]

  # `:magic_link` may be listed and is ignored: the platform has no
  # magic-link sign-in (SCR-001 of let-a-product-rule-its-members-sign-in).
  @doc "Is `method` (`:password` or `:passkey`) on for the configured product?"
  @spec method?(atom()) :: boolean()
  def method?(method),
    do: method in (Lagrange.Config.product_fact([:sign_in], :methods) || @methods)

  @doc "May a person register without an invitation?"
  @spec open_registration?() :: boolean()
  def open_registration?,
    do: (Lagrange.Config.product_fact([:sign_in], :registration) || :open) == :open
end
