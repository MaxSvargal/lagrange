defmodule Lagrange.Platform.Isolation.BillingTest do
  @moduledoc "`platform/FR-006`: every isolation case of `Lagrange.Billing`, generated."
  use Lagrange.Platform.DataCase, async: true
  use Lagrange.Resource.Test.Isolation, domain: Lagrange.Billing
end
