defmodule LagrangeTestKit.BucketTest do
  # protects: a test run gets a bucket of its own on a reachable object store, sweeps the buckets of dead runs, and falls back to the shared bucket without failing when the admin API refuses
  use ExUnit.Case, async: true

  alias KitTest.BucketStub, as: Stub
  alias LagrangeTestKit.Bucket

  @dead_pid 4_000_111
  @dead "lagrange-test-#{@dead_pid}-deadbeef"

  @config [
    endpoint: "http://127.0.0.1:1",
    bucket: "shared-test-bucket",
    region: "garage",
    access_key_id: "GKtest",
    secret_access_key: "secret"
  ]

  defp stubbed(buckets \\ %{}) do
    {state, port} = Stub.start(buckets)
    url = "http://127.0.0.1:#{port}"
    {state, Keyword.put(@config, :endpoint, url), %{"LAGRANGE_OBJECTS_ADMIN_ENDPOINT" => url}}
  end

  @tag subject: "testing/FR-086/S1"
  test "a run's own bucket is named for its process and carries the CORS rule" do
    {state, config, env} = stubbed()

    assert {:ok, name} = Bucket.provision(config, env)
    assert name =~ ~r/\Alagrange-test-#{System.pid()}-[0-9a-f]{8}\z/
    assert Map.has_key?(Stub.buckets(state), name)

    assert {"PUT", "/" <> ^name <> "?cors=", cors} =
             Enum.find(Stub.log(state), &match?({"PUT", _, _}, &1))

    assert cors =~ "<AllowedMethod>PUT</AllowedMethod>"
  end

  @tag subject: "testing/FR-086/S2"
  test "a dead run's bucket is emptied and removed, a live run's is kept" do
    live = "lagrange-test-#{System.pid()}-cafebabe"

    {state, config, env} =
      stubbed(%{
        @dead => %{id: "id-dead", objects: ["one.txt"]},
        live => %{id: "id-live", objects: ["two.txt"]}
      })

    assert {:ok, name} = Bucket.provision(config, env)

    buckets = Stub.buckets(state)
    refute Map.has_key?(buckets, @dead)
    assert buckets[live].objects == ["two.txt"]
    assert Map.has_key?(buckets, name)
    assert {"DELETE", "/#{@dead}/one.txt", ""} in Stub.log(state)
  end

  @tag subject: "testing/FR-086/S3"
  test "an admin endpoint that refuses connections falls back without raising" do
    env = %{"LAGRANGE_OBJECTS_ADMIN_ENDPOINT" => "http://127.0.0.1:#{Stub.refused_port()}"}

    assert {:fallback, reason} = Bucket.provision(@config, env)
    assert reason =~ "unreachable"
  end
end
