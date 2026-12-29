defmodule KitTest.Examples.ObjectsEnvTest do
  use ExUnit.Case, async: true

  @moduletag :integration_docker

  setup_all do
    %{objects: LagrangeTestKit.objects_env(System.get_env())}
  end

  @tag scenario: "testing/FR-1581/S1"
  test "objects_env names the kit's store and a bucket of this run's own", %{objects: objects} do
    bucket = objects["LAGRANGE_OBJECTS_BUCKET"]
    assert bucket =~ ~r/\Alagrange-test-#{System.pid()}-[0-9a-f]{8}\z/

    assert {200, _, _} =
             KitTest.S3.request(objects, :put, "/#{bucket}/example.txt", [], "stored")

    assert {200, _, "stored"} = KitTest.S3.request(objects, :get, "/#{bucket}/example.txt")
  end
end
