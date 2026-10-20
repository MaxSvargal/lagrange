defmodule KitTest.DataCase do
  @moduledoc false
  use Axonn.TestKit.DataCase, repo: KitTest.Repo
end

defmodule KitTest.ConnCase do
  @moduledoc false
  use Axonn.TestKit.ConnCase, endpoint: KitTest.Endpoint
end

defmodule KitTest.Case do
  @moduledoc false
  use Axonn.TestKit.DataCase
end
