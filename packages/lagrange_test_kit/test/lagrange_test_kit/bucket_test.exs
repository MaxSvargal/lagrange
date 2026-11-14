defmodule LagrangeTestKit.BucketTest do
  # protects: a test run gets a bucket of its own on a reachable object store, sweeps the buckets of dead runs, and falls back to the shared bucket without failing when the admin API refuses
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Bucket

  @dead_pid 4_000_111
  @dead "lagrange-test-#{@dead_pid}-deadbeef"

  defmodule Stub do
    @moduledoc false

    def start(buckets) do
      {:ok, state} = Agent.start_link(fn -> %{buckets: buckets, log: []} end)
      {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, reuseaddr: true])
      {:ok, port} = :inet.port(listen)
      spawn_link(fn -> accept(listen, state) end)
      {state, port}
    end

    def log(state), do: state |> Agent.get(& &1.log) |> Enum.reverse()
    def buckets(state), do: Agent.get(state, & &1.buckets)

    def refused_port do
      {:ok, listen} = :gen_tcp.listen(0, [:binary])
      {:ok, port} = :inet.port(listen)
      :gen_tcp.close(listen)
      port
    end

    defp accept(listen, state) do
      case :gen_tcp.accept(listen) do
        {:ok, socket} ->
          pid = spawn(fn -> serve(socket, state) end)
          :gen_tcp.controlling_process(socket, pid)
          accept(listen, state)

        {:error, _} ->
          :ok
      end
    end

    defp serve(socket, state) do
      {head, rest} = read_head(socket, "")
      [request_line | headers] = String.split(head, "\r\n")
      [method, target | _] = String.split(request_line)

      length =
        Enum.find_value(headers, 0, fn header ->
          case String.split(header, ":", parts: 2) do
            [name, value] ->
              if String.downcase(name) == "content-length",
                do: value |> String.trim() |> String.to_integer()

            _ ->
              nil
          end
        end)

      body = read_body(socket, rest, length)
      uri = URI.parse(target)
      Agent.update(state, &%{&1 | log: [{method, target, body} | &1.log]})
      {status, payload} = Agent.get_and_update(state, &route(&1, method, uri, body))

      :gen_tcp.send(
        socket,
        "HTTP/1.1 #{status} X\r\ncontent-length: #{byte_size(payload)}\r\nconnection: close\r\n\r\n" <>
          payload
      )

      :gen_tcp.close(socket)
    end

    defp read_head(socket, acc) do
      case String.split(acc, "\r\n\r\n", parts: 2) do
        [head, rest] ->
          {head, rest}

        _ ->
          {:ok, data} = :gen_tcp.recv(socket, 0, 5_000)
          read_head(socket, acc <> data)
      end
    end

    defp read_body(_socket, acc, length) when byte_size(acc) >= length, do: acc

    defp read_body(socket, acc, length) do
      {:ok, data} = :gen_tcp.recv(socket, 0, 5_000)
      read_body(socket, acc <> data, length)
    end

    defp route(s, "GET", %{path: "/v2/ListBuckets"}, _) do
      list = for {name, %{id: id}} <- s.buckets, do: %{id: id, globalAliases: [name]}
      {{200, Jason.encode!(list)}, s}
    end

    defp route(s, "GET", %{path: "/v2/GetBucketInfo", query: "globalAlias=" <> name}, _) do
      {{200, Jason.encode!(%{id: s.buckets[name].id})}, s}
    end

    defp route(s, "POST", %{path: "/v2/CreateBucket"}, body) do
      %{"globalAlias" => name} = Jason.decode!(body)
      id = "id-" <> name
      {{200, Jason.encode!(%{id: id})}, put_in(s.buckets[name], %{id: id, objects: []})}
    end

    defp route(s, "POST", %{path: "/v2/DeleteBucket", query: "id=" <> id}, _) do
      {{200, ""}, %{s | buckets: Map.reject(s.buckets, fn {_, b} -> b.id == id end)}}
    end

    defp route(s, "POST", %{path: "/v2/" <> _}, _), do: {{200, "{}"}, s}

    defp route(s, "GET", %{path: "/" <> name, query: "list-type=2"}, _) do
      keys = for key <- s.buckets[name].objects, into: "", do: "<Key>#{key}</Key>"
      {{200, "<ListBucketResult>#{keys}</ListBucketResult>"}, s}
    end

    defp route(s, "DELETE", %{path: "/" <> path}, _) do
      [name, key] = String.split(path, "/", parts: 2)
      {{204, ""}, update_in(s.buckets[name].objects, &List.delete(&1, key))}
    end

    defp route(s, "PUT", %{path: "/" <> _}, _), do: {{200, ""}, s}
  end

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
