defmodule MyApp.DataCase do
  @moduledoc "The case of a test that reads or writes MyApp's database."
  use LagrangeTestKit.DataCase, repo: MyApp.Repo
end
