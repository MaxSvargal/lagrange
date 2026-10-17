defmodule Axonn.Platform.Isolation.MeteringTest do
  @moduledoc "`platform/FR-006`: every isolation case of `Axonn.Metering`, generated."
  use Axonn.Platform.DataCase, async: true
  use Axonn.Resource.Test.Isolation, domain: Axonn.Metering
end
