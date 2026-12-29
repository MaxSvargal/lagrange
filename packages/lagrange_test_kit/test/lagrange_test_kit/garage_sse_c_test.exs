defmodule LagrangeTestKit.GarageSseCTest do
  # protects: the pinned Garage image honours SSE-C on put, get, HEAD and copy and ignores SSE-S3, which the draft encrypt-object-store-data-at-rest weighs; a pin that changes either answer fails here
  use ExUnit.Case, async: true

  @moduletag :integration_docker

  alias KitTest.S3

  setup_all do
    {vars, remove} = LagrangeTestKit.objects(System.get_env())
    if remove, do: on_exit(remove)
    %{vars: vars, bucket: vars["LAGRANGE_OBJECTS_BUCKET"]}
  end

  test "an SSE-C object reads back only with its key, and HEAD answers only with it", %{
    vars: vars,
    bucket: b
  } do
    {key, _} = customer_key()
    {other, _} = customer_key()
    body = :crypto.strong_rand_bytes(4096)

    assert {200, put, _} = S3.request(vars, :put, "/#{b}/enc.bin", key, body)
    assert put["x-amz-server-side-encryption-customer-algorithm"] == "AES256"
    assert put["x-amz-server-side-encryption-customer-key-md5"] == md5(key)

    assert {200, got, ^body} = S3.request(vars, :get, "/#{b}/enc.bin", key)
    assert got["x-amz-server-side-encryption-customer-algorithm"] == "AES256"
    assert {400, _, _} = S3.request(vars, :get, "/#{b}/enc.bin")
    assert {400, _, _} = S3.request(vars, :get, "/#{b}/enc.bin", other)

    assert {200, head, _} = S3.request(vars, :head, "/#{b}/enc.bin", key)
    assert head["content-length"] == "4096"
    assert {400, _, _} = S3.request(vars, :head, "/#{b}/enc.bin")
    assert {400, _, _} = S3.request(vars, :head, "/#{b}/enc.bin", other)
  end

  test "a copy re-encrypts under a new key and needs the source key", %{vars: vars, bucket: b} do
    {key, source} = customer_key()
    {new, _} = customer_key()
    body = :crypto.strong_rand_bytes(4096)
    from = [{"x-amz-copy-source", "/#{b}/src.bin"}]

    assert {200, _, _} = S3.request(vars, :put, "/#{b}/src.bin", key, body)
    assert {200, _, _} = S3.request(vars, :put, "/#{b}/dst.bin", from ++ source ++ new)
    assert {200, _, ^body} = S3.request(vars, :get, "/#{b}/dst.bin", new)
    assert {400, _, _} = S3.request(vars, :get, "/#{b}/dst.bin", key)
    assert {400, _, _} = S3.request(vars, :get, "/#{b}/dst.bin")
    assert {400, _, _} = S3.request(vars, :put, "/#{b}/dst2.bin", from ++ new)
  end

  test "SSE-S3 is accepted and not applied", %{vars: vars, bucket: b} do
    sse_s3 = [{"x-amz-server-side-encryption", "AES256"}]

    assert {200, _, _} = S3.request(vars, :put, "/#{b}/s3.bin", sse_s3, "plain")
    assert {200, head, _} = S3.request(vars, :head, "/#{b}/s3.bin")
    assert head["x-amz-server-side-encryption"] == nil
  end

  defp customer_key do
    key = :crypto.strong_rand_bytes(32)
    fields = [{"algorithm", "AES256"}, {"key", Base.encode64(key)}, {"key-md5", md5_of(key)}]

    {for({k, v} <- fields, do: {"x-amz-server-side-encryption-customer-" <> k, v}),
     for({k, v} <- fields, do: {"x-amz-copy-source-server-side-encryption-customer-" <> k, v})}
  end

  defp md5_of(key), do: Base.encode64(:crypto.hash(:md5, key))

  defp md5(headers),
    do: :proplists.get_value("x-amz-server-side-encryption-customer-key-md5", headers)
end
