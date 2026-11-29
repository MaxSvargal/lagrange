defmodule LagrangeTestKit.ObjectsEnvTest do
  # protects: a suite that starts ExUnit itself gets the kit's object store as LAGRANGE_OBJECTS_* variables with a bucket of its own that goes after the suite, and keeps running on the shared bucket when no bucket can be made
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias KitTest.BucketStub, as: Stub

  @named %{
    "LAGRANGE_OBJECTS_ACCESS_KEY_ID" => "GKnamed",
    "LAGRANGE_OBJECTS_SECRET_ACCESS_KEY" => "named-secret",
    "LAGRANGE_OBJECTS_BUCKET" => "shared-test-bucket"
  }

  @tag scenario: "testing/FR-1581/S2"
  test "the variables name the store as given, with a bucket of the run's own that the remover takes away" do
    {state, port} = Stub.start(%{})
    url = "http://127.0.0.1:#{port}"

    env =
      Map.merge(@named, %{
        "LAGRANGE_OBJECTS_ENDPOINT" => url,
        "LAGRANGE_OBJECTS_ADMIN_ENDPOINT" => url,
        "HOME" => "/not/an/object/variable"
      })

    assert {vars, remove} = LagrangeTestKit.objects(env)

    bucket = vars["LAGRANGE_OBJECTS_BUCKET"]
    assert bucket =~ ~r/\Alagrange-test-#{System.pid()}-[0-9a-f]{8}\z/

    assert Map.delete(vars, "LAGRANGE_OBJECTS_BUCKET") == %{
             "LAGRANGE_OBJECTS_ENDPOINT" => url,
             "LAGRANGE_OBJECTS_ADMIN_ENDPOINT" => url,
             "LAGRANGE_OBJECTS_REGION" => "garage",
             "LAGRANGE_OBJECTS_ACCESS_KEY_ID" => "GKnamed",
             "LAGRANGE_OBJECTS_SECRET_ACCESS_KEY" => "named-secret"
           }

    assert Map.has_key?(Stub.buckets(state), bucket)
    assert remove.() == :ok
    refute Map.has_key?(Stub.buckets(state), bucket)
  end

  @tag scenario: "testing/FR-1581/S3"
  test "an admin API that refuses leaves the shared bucket, says why once and returns no remover" do
    env =
      Map.merge(@named, %{
        "LAGRANGE_OBJECTS_ENDPOINT" => "http://127.0.0.1:1",
        "LAGRANGE_OBJECTS_ADMIN_ENDPOINT" => "http://127.0.0.1:#{Stub.refused_port()}"
      })

    output =
      capture_io(:stderr, fn ->
        assert {vars, nil} = LagrangeTestKit.objects(env)
        assert vars["LAGRANGE_OBJECTS_BUCKET"] == "shared-test-bucket"
        assert vars["LAGRANGE_OBJECTS_ENDPOINT"] == "http://127.0.0.1:1"
      end)

    assert [[line]] = Regex.scan(~r/^.*no bucket of its own for this run.*$/m, output)
    assert line =~ "using shared-test-bucket, shared with other runs"
  end
end
