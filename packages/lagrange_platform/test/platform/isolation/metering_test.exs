defmodule Lagrange.Platform.Isolation.MeteringTest do
  @moduledoc "`platform/FR-006`: every isolation case of `Lagrange.Metering`, generated."
  use Lagrange.Platform.DataCase, async: true
  use Lagrange.Resource.Test.Isolation, domain: Lagrange.Metering
end
