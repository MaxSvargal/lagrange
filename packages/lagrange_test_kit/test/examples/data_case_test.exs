defmodule KitTest.Examples.DataCaseTest do
  use KitTest.DataCase, async: true

  import Ecto.Query

  test "each test owns its rows, rolled back when it ends" do
    KitTest.Repo.insert!(%KitTest.Subscriber{email: "a@example.com"})
    own = from(s in KitTest.Subscriber, where: s.email == "a@example.com")

    task = Task.async(fn -> KitTest.Repo.aggregate(own, :count) end)
    assert Task.await(task) == 1
  end
end
