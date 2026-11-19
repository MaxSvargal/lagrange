defmodule Lagrange.Resource.Test.DataCase do
  @moduledoc """
  The data case of `lagrange_resource`'s tests that write rows
  (`testing/FR-030`): the test kit's core over `Lagrange.Resource.TestRepo`,
  which owns the sandbox checkout and mode.
  """

  use LagrangeTestKit.DataCase, repo: Lagrange.Resource.TestRepo, imports: false
end
