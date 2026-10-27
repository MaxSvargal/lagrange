defmodule SecondProduct.ConnCase do
  @moduledoc false
  use LagrangeTestKit.ConnCase, repo: SecondProduct.Repo, endpoint: SecondProduct.Endpoint
end
