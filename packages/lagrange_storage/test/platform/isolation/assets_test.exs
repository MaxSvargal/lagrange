defmodule Lagrange.Platform.Isolation.AssetsTest do
  @moduledoc "`platform/FR-006`: every isolation case of `Lagrange.Assets`, generated."
  use Lagrange.Platform.DataCase, async: true
  use Lagrange.Resource.Test.Isolation, domain: Lagrange.Assets
end
