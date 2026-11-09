defmodule Lagrange.ModelAccess.Api.RetryTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag :capture_log

  import ExUnit.CaptureLog, only: [with_log: 1]
  import LagrangeTestKit.Config, only: [with_config: 2]
  import Lagrange.ModelAccess.TestSupport.ApiProviderStub

  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.Cli.Interruption

  setup %{tmp_dir: dir} do
    with_config(:lagrange_model_access, [
      {Api, api_key: nil, req_options: [plug: {Req.Test, Api}]}
    ])

    {:ok, paths: %{storage_path: dir, cwd: dir}}
  end

  defp invoke(ctx), do: Api.invoke("go", ctx.paths, api_key: "test")

  describe "before the stream starts" do
    @tag scenario: "model-access/FR-061/S1"
    test "a 429 waits as the provider asked and the loop continues", ctx do
      agent = script([{:status, 429, [{"retry-after", "1"}]}, {:text, "done"}])

      {result, log} = with_log(fn -> invoke(ctx) end)

      assert {:ok, %{text: "done"}} = result
      assert length(requests(agent)) == 2
      assert log =~ "will retry in 1000ms"
    end

    @tag subject: "model-access/FR-061/an-overload-waits-as-the-provider-asked"
    test "a 529 waits as the provider asked too", ctx do
      agent = script([{:status, 529, [{"retry-after", "1"}]}, {:text, "done"}])

      {result, log} = with_log(fn -> invoke(ctx) end)

      assert {:ok, %{text: "done"}} = result
      assert length(requests(agent)) == 2
      assert log =~ "will retry in 1000ms"
    end

    @tag subject: "model-access/FR-061/gives-up-after-three-retries"
    test "the loop gives up after three retries", ctx do
      refusal = {:status, 429, [{"retry-after", "0"}]}
      agent = script([refusal, refusal, refusal, refusal, {:text, "never"}])

      assert {:error, %Interruption{reason: {:provider, {:provider_status, 429}}}} = invoke(ctx)
      assert length(requests(agent)) == 4
    end

    @tag subject: "model-access/FR-061/a-bad-key-is-not-retried"
    test "a refused key is not retried", ctx do
      agent = script([{:status, 401, []}, {:text, "never"}])

      assert {:error, {:unauthenticated, {:provider_status, 401}}} = invoke(ctx)
      assert length(requests(agent)) == 1
    end
  end

  describe "once the stream has started" do
    @tag scenario: "model-access/FR-061/S2"
    test "a provider's error event ends the invocation with no second request", ctx do
      {:ok, agent} = Agent.start_link(fn -> 0 end)

      Req.Test.stub(Api, fn conn ->
        Agent.update(agent, &(&1 + 1))

        body =
          event(%{
            type: "message_start",
            message: %{id: "msg_1", model: "claude-sonnet-5-5", usage: %{input_tokens: 1}}
          }) <>
            event(%{type: "error", error: %{type: "overloaded_error", message: "overloaded"}})

        conn
        |> Plug.Conn.put_resp_content_type("text/event-stream")
        |> Plug.Conn.send_resp(200, body)
      end)

      assert {:error,
              %Interruption{reason: {:provider, {:provider, %{"type" => "overloaded_error"}}}}} =
               invoke(ctx)

      assert Agent.get(agent, & &1) == 1
    end

    @tag subject: "model-access/FR-061/S2/a-connection-closed-part-way"
    test "a connection closed part way ends the invocation with no second request", ctx do
      {:ok, listener} = :gen_tcp.listen(0, [:binary, active: false, reuseaddr: true])
      {:ok, port} = :inet.port(listener)
      parent = self()

      server =
        spawn_link(fn ->
          {:ok, socket} = :gen_tcp.accept(listener)
          {:ok, _request} = :gen_tcp.recv(socket, 0)

          first =
            event(%{
              type: "message_start",
              message: %{id: "msg_1", model: "claude-sonnet-5-5", usage: %{input_tokens: 1}}
            })

          :gen_tcp.send(
            socket,
            "HTTP/1.1 200 OK\r\ncontent-type: text/event-stream\r\ntransfer-encoding: chunked\r\n\r\n" <>
              Integer.to_string(byte_size(first), 16) <> "\r\n" <> first <> "\r\n"
          )

          :gen_tcp.close(socket)
          send(parent, :first_request_answered)

          case :gen_tcp.accept(listener, 1_000) do
            {:ok, _second} -> send(parent, :second_request)
            {:error, :timeout} -> :ok
          end
        end)

      with_config(:lagrange_model_access, [
        {Api, api_key: nil, req_options: [url: "http://127.0.0.1:#{port}/v1/messages"]}
      ])

      assert {:error, %Interruption{reason: {:provider, _closed}}} = invoke(ctx)
      assert_received :first_request_answered

      ref = Process.monitor(server)
      assert_receive {:DOWN, ^ref, :process, ^server, _exit}, 2_000
      refute_received :second_request
    end

    @tag subject: "model-access/FR-061/a-connection-closed-before-any-byte-is-retried"
    test "a connection closed before any byte is retried", ctx do
      {:ok, listener} = :gen_tcp.listen(0, [:binary, active: false, reuseaddr: true])
      {:ok, port} = :inet.port(listener)

      spawn_link(fn ->
        {:ok, socket} = :gen_tcp.accept(listener)
        {:ok, _request} = :gen_tcp.recv(socket, 0)
        :gen_tcp.close(socket)

        {:ok, socket} = :gen_tcp.accept(listener)
        {:ok, _request} = :gen_tcp.recv(socket, 0)
        body = sse(1, {:text, "done"})

        :gen_tcp.send(
          socket,
          "HTTP/1.1 200 OK\r\ncontent-type: text/event-stream\r\ncontent-length: " <>
            Integer.to_string(byte_size(body)) <> "\r\n\r\n" <> body
        )

        :gen_tcp.close(socket)
      end)

      with_config(:lagrange_model_access, [
        {Api, api_key: nil, req_options: [url: "http://127.0.0.1:#{port}/v1/messages"]}
      ])

      assert {:ok, %{text: "done"}} = invoke(ctx)
    end
  end
end
