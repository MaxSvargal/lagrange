defmodule Lagrange.Operators.Checks.PasswordAuthEnabled do
  @moduledoc """
  Passes while `config :lagrange_platform, :operator_password_auth?` is `true`.

  On `Operator`'s policies, ahead of the library's bypass, so a crafted POST is
  refused where the credential is checked, not only hidden by the page.
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "operator password sign-in is enabled"

  @impl true
  def match?(_actor, _context, _opts),
    do: Lagrange.Config.get_env(:lagrange_platform, :operator_password_auth?, false) == true
end
