# A dependent's test build compiles this package's test support without the
# optional test kit (`testing/FR-1337/S2`): the case exists only beside it.
if Code.ensure_loaded?(LagrangeTestKit.DataCase) do
  defmodule Lagrange.Resource.Test.DataCase do
    @moduledoc """
    The data case of `lagrange_resource`'s tests that write rows
    (`testing/FR-030`): the test kit's core over `Lagrange.Resource.TestRepo`,
    which owns the sandbox checkout and mode.
    """

    use LagrangeTestKit.DataCase, repo: Lagrange.Resource.TestRepo, imports: false
  end
end
