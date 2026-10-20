defmodule KitTest.DataCase do
  @moduledoc false
  use AxonnTestKit.DataCase, repo: KitTest.Repo
end

defmodule KitTest.ConnCase do
  @moduledoc false
  use AxonnTestKit.ConnCase, endpoint: KitTest.Endpoint
end

defmodule KitTest.Case do
  @moduledoc false
  use AxonnTestKit.DataCase
end
