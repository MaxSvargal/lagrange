defmodule Axonn.Platform.Isolation.TenancyTest do
  @moduledoc "`platform/FR-006`: every isolation case of `Axonn.Tenancy`, generated."
  use Axonn.Platform.DataCase, async: true
  use Axonn.Resource.Test.Isolation, domain: Axonn.Tenancy
end
