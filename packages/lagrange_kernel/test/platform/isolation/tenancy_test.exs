defmodule Lagrange.Platform.Isolation.TenancyTest do
  @moduledoc "`platform/FR-006`: every isolation case of `Lagrange.Tenancy`, generated."
  use Lagrange.Platform.DataCase, async: true
  use Lagrange.Resource.Test.Isolation, domain: Lagrange.Tenancy
end
