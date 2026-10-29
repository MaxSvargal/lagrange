defmodule Lagrange.Platform.TestSupport.FakeIndependentTenantEnumeration.NotTheSharedSource do
  @moduledoc false
  # A different module with a same-named, same-arity function, so
  # `FakeIndependentTenantEnumeration` genuinely does not call
  # `Lagrange.Tenancy.list_active_tenants/1` -- it calls this instead.
  def list_active_tenants(_opts), do: {:ok, []}
end

defmodule Lagrange.Platform.TestSupport.FakeIndependentTenantEnumeration do
  @moduledoc """
  `list_active_tenants_test.exs`'s negative control (task 5b.2): stands in for
  "a second, independent enumeration" -- a module that reads exactly like the
  real one at a glance (same function name and arity called from within it)
  but does not route through `Lagrange.Tenancy.list_active_tenants/1`.

  Lives under `test/support` (compiled to a real `.beam`, unlike a module
  defined inside a `test/*.exs` file, which `mix test` compiles in memory and
  `:code.which/1` cannot locate) so the abstract-code walk in
  `list_active_tenants_test.exs` can read it the same way it reads the two
  real modules under test.
  """
  alias Lagrange.Platform.TestSupport.FakeIndependentTenantEnumeration.NotTheSharedSource

  def list_tenants(_opts), do: NotTheSharedSource.list_active_tenants(authorize?: false)
end
