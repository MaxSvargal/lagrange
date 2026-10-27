defmodule Lagrange.Promoted.KitRunsTheTestDatabase.KitDatabaseTest do
  @moduledoc "`testing/FR-063`: the kit resolves each run's test database."
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Database

  @tag scenario: "testing/FR-063/S2"
  test "with no server named, a run's repo points at its own database on the shared server" do
    url = Database.url_for(%{}, "kit_contract")
    assert %URI{host: host, port: port, path: "/" <> database} = URI.parse(url)
    assert host in ["localhost", "127.0.0.1"]
    refute port == 5434
    assert database =~ "kit_contract"
  end

  @tag scenario: "testing/FR-063/S3"
  test "a named server is used as it is" do
    named = "ecto://someone:pw@db.example:6543/mine"
    assert Database.url_for(%{"DATABASE_URL" => named}, "kit_contract") == named
  end

  @tag scenario: "testing/FR-063/S4"
  test "no Docker and no server stops the run with one line naming both ways out" do
    message = Database.unavailable()
    assert message =~ "Docker"
    assert message =~ "DATABASE_URL"
    refute message =~ "\n"
  end
end
