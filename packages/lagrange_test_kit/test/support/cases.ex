defmodule KitTest.DataCase do
  @moduledoc false
  use LagrangeTestKit.DataCase, repo: KitTest.Repo
end

defmodule KitTest.ConnCase do
  @moduledoc false
  use LagrangeTestKit.ConnCase, endpoint: KitTest.Endpoint
end

defmodule KitTest.Case do
  @moduledoc false
  use LagrangeTestKit.DataCase
end
