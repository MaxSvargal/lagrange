defmodule LagrangeTestKit.ObjectStoreTest do
  # protects: a run uses the object store it names or finds on the development port, and a machine with neither and with Docker gets the kit's own container, so no suite depends on an ambient service
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Bucket
  alias LagrangeTestKit.ObjectStore

  test "a named store, or the development store answering, is used as it is" do
    assert ObjectStore.plan(%{"LAGRANGE_OBJECTS_ENDPOINT" => "http://s3.example"}, false, true) ==
             :as_is

    assert ObjectStore.plan(%{}, true, true) == :as_is
  end

  test "with neither, Docker gives the container, and no Docker leaves the run to fall back" do
    assert ObjectStore.plan(%{}, false, true) == :container
    assert ObjectStore.plan(%{"LAGRANGE_OBJECTS_ENDPOINT" => ""}, false, true) == :container
    assert ObjectStore.plan(%{}, false, false) == :as_is
  end

  test "the container's config names the single-node store the bucket step talks to" do
    config = ObjectStore.config(String.duplicate("a", 64))
    assert config =~ ~s(replication_factor = 1)
    assert config =~ ~s(rpc_secret = "#{String.duplicate("a", 64)}")
    assert config =~ ~s(admin_token = "lagrange-test-admin-token")
  end

  @tag :integration_docker
  test "the container serves a run its own bucket" do
    env = ObjectStore.container(%{})
    assert env["LAGRANGE_OBJECTS_ENDPOINT"] =~ ~r{\Ahttp://127\.0\.0\.1:\d+\z}

    config = Bucket.connection([], env)
    assert {:ok, name} = Bucket.provision(config, env)
    assert Bucket.remove(name, config, env) == :ok
  end

  @tag :integration_docker
  test "a container that runs with no network gets its ports back" do
    name = "lagrange-test-garage-net-#{System.pid()}"
    on_exit(fn -> System.cmd("docker", ["rm", "-f", name], stderr_to_stdout: true) end)
    assert %{"LAGRANGE_OBJECTS_ENDPOINT" => _} = ObjectStore.container(%{}, name)

    assert {_, 0} = System.cmd("docker", ["network", "disconnect", "bridge", name])
    assert {out, _} = System.cmd("docker", ["port", name], stderr_to_stdout: true)
    refute out =~ "127.0.0.1:"

    env = ObjectStore.container(%{}, name)
    config = Bucket.connection([], env)
    assert {:ok, bucket} = Bucket.provision(config, env)
    assert Bucket.remove(bucket, config, env) == :ok
  end
end
