defmodule Lagrange.Storage.ObjectsDeletePrefixTest do
  @moduledoc """
  `Objects.delete_prefix/2` against real Garage (`tenancy/FR-015`): one
  tenant's objects go, another's stay.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Storage.Objects

  @tag subject: "Lagrange.Storage.Objects/removes-every-object-under-one"
  test "removes every object under one tenant's prefix and no other" do
    doomed = Ecto.UUID.generate()
    survivor = Ecto.UUID.generate()

    doomed_keys = for n <- 1..3, do: "#{doomed}/probe/#{n}"
    survivor_key = "#{survivor}/probe/1"

    for key <- [survivor_key | doomed_keys], do: :ok = Objects.put(key, "probe", "text/plain")
    on_exit(fn -> Objects.delete(survivor_key) end)

    assert :ok = Objects.delete_prefix(doomed)

    for key <- doomed_keys, do: assert({:error, :object_not_found} = Objects.get(key))
    assert {:ok, %{body: "probe"}} = Objects.get(survivor_key)

    assert :ok = Objects.delete_prefix(doomed)
  end

  @tag subject: "Lagrange.Storage.Objects/walks-listing-longer-than-one-batch"
  test "walks a listing longer than one batch" do
    tenant = Ecto.UUID.generate()
    keys = for n <- 1..5, do: "#{tenant}/item/#{n}"
    for key <- keys, do: :ok = Objects.put(key, "x", "text/plain")

    transport = fn request ->
      request =
        if request.method == :get,
          do: %{request | params: request.params ++ [{"max-keys", "2"}]},
          else: request

      default_transport(request)
    end

    assert :ok = Objects.delete_prefix(tenant, transport: transport)
    for key <- keys, do: assert({:error, :object_not_found} = Objects.get(key))
  end

  @tag subject: "Lagrange.Storage.Objects/refuses-prefix-not-one-segment"
  test "refuses a prefix that is not one segment" do
    assert {:error, {:unsafe_object_segment, :tenant_id}} = Objects.delete_prefix("../x")
    assert {:error, {:unsafe_object_segment, :tenant_id}} = Objects.delete_prefix("")
  end

  defp default_transport(request) do
    store = request.store

    Req.new(
      url: "s3://#{store.bucket}/#{request.key}",
      method: request.method,
      body: request.body,
      headers: request.headers,
      params: request.params,
      redirect: false,
      decode_body: request.decode_body,
      aws_sigv4: [
        service: :s3,
        region: store.region,
        access_key_id: store.access_key_id,
        secret_access_key: store.secret_access_key
      ]
    )
    |> ReqS3.attach(aws_endpoint_url_s3: store.endpoint)
    |> Req.request()
    |> case do
      {:ok, r} -> {:ok, %{status: r.status, headers: r.headers, body: r.body}}
      error -> error
    end
  end
end
