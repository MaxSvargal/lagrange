defmodule Axonn.Platform.Isolation.BillingTest do
  @moduledoc "`platform/FR-006`: every isolation case of `Axonn.Billing`, generated."
  use Axonn.Platform.DataCase, async: true
  use Axonn.Resource.Test.Isolation, domain: Axonn.Billing
end
