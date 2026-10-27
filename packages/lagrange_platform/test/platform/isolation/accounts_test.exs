defmodule Lagrange.Platform.Isolation.AccountsTest do
  @moduledoc "`platform/FR-006`: every isolation case of `Lagrange.Accounts`, generated."
  use Lagrange.Platform.DataCase, async: true
  use Lagrange.Resource.Test.Isolation, domain: Lagrange.Accounts
end
