defmodule Axonn.Platform.Isolation.AccountsTest do
  @moduledoc "`platform/FR-006`: every isolation case of `Axonn.Accounts`, generated."
  use Axonn.Platform.DataCase, async: true
  use Axonn.Resource.Test.Isolation, domain: Axonn.Accounts
end
