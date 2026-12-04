defmodule Lagrange.Hosting.Web.AiGatewayOpenaiTest do
  @moduledoc "`hosting/FR-1955`: the AI gateway answers an OpenAI client."
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Plug.Test, only: [conn: 3]

  alias Lagrange.Hosting
  alias Lagrange.Hosting.AiGateway
  alias Lagrange.Hosting.Project
  alias Lagrange.Metering

  @moduletag :capture_log

  @endpoint Lagrange.Hosting.Test.Endpoint

  setup do
    with_config(:lagrange_hosting, [
      {AiGateway,
       req_options: [plug: {Req.Test, AiGateway}],
       anthropic_key: "anthropic-test-not-a-credential",
       openai_key: "openai-test-not-a-credential"}
    ])

    test = self()

    Req.Test.stub(AiGateway, fn conn ->
      send(test, :provider_called)

      body =
        [
          %{type: "message_start", message: %{usage: %{input_tokens: 7}}},
          %{type: "content_block_delta", index: 0, delta: %{type: "text_delta", text: "hel"}},
          %{type: "content_block_delta", index: 0, delta: %{type: "text_delta", text: "lo"}},
          %{type: "message_delta", delta: %{stop_reason: "end_turn"}, usage: %{output_tokens: 3}}
        ]
        |> Enum.map_join(&"event: #{&1.type}\ndata: #{Jason.encode!(&1)}\n\n")

      conn
      |> Plug.Conn.put_resp_content_type("text/event-stream")
      |> Plug.Conn.send_resp(200, body)
    end)

    tenant = Ash.UUID.generate()

    project =
      Ash.create!(Project, %{owner_ref: tenant, name: "openai-client"},
        action: :create,
        authorize?: false
      )

    {:ok, _installation} =
      Hosting.record_installation(
        %{
          item: "chat",
          version: "0.1.0",
          installed_by: "run:test:coder",
          project_ref: project.id
        },
        authorize?: false
      )

    {:ok, token} = AiGateway.token(project.id)
    %{tenant: tenant, project: project, token: token}
  end

  defp post(path, body, token) do
    :post
    |> conn(path, Jason.encode!(body))
    |> Plug.Conn.put_req_header("content-type", "application/json")
    |> Plug.Conn.put_req_header("authorization", "Bearer " <> token)
    |> @endpoint.call(@endpoint.init([]))
  end

  describe "hosting/FR-1955/S1" do
    @describetag scenario: "hosting/FR-1955/S1"

    @tag subject: "hosting/FR-1955/S1"
    test "a streamed chat completion is data chunks joining to the reply, then [DONE], metered once",
         ctx do
      conn =
        post(
          "/gateway/v1/v1/chat/completions",
          %{
            "model" => "claude-haiku-4-5",
            "stream" => true,
            "messages" => [
              %{"role" => "system", "content" => "Be brief."},
              %{"role" => "user", "content" => "Say hello"}
            ]
          },
          ctx.token
        )

      assert conn.status == 200
      assert ["text/event-stream" <> _] = Plug.Conn.get_resp_header(conn, "content-type")

      events =
        conn.resp_body
        |> String.split("\n\n", trim: true)
        |> Enum.map(fn "data: " <> data -> data end)

      assert List.last(events) == "[DONE]"

      chunks = events |> Enum.drop(-1) |> Enum.map(&Jason.decode!/1)
      assert Enum.all?(chunks, &(&1["object"] == "chat.completion.chunk"))

      text =
        Enum.map_join(chunks, fn %{"choices" => [choice]} -> choice["delta"]["content"] || "" end)

      assert text == "hello"
      assert %{"choices" => [%{"finish_reason" => "stop"}]} = List.last(chunks)

      records =
        Metering.list_consumption!(
          authorize?: false,
          query: [filter: [project_ref: ctx.project.id]]
        )

      assert Enum.sort(Enum.map(records, & &1.unit)) == [:input_tokens, :output_tokens]
      assert Enum.all?(records, &(&1.tenant_ref == ctx.tenant and &1.call == "chat"))

      assert records
             |> Enum.map(&(&1.source_event_id |> String.split(":") |> Enum.take(2)))
             |> Enum.uniq()
             |> length() == 1

      assert_received :provider_called
      refute_received :provider_called
    end
  end

  describe "hosting/FR-1955/S2" do
    @describetag scenario: "hosting/FR-1955/S2"

    @tag subject: "hosting/FR-1955/S2"
    test "an embeddings request with a refused token is 401 with an OpenAI error object" do
      conn =
        post(
          "/gateway/v1/v1/embeddings",
          %{"model" => "text-embedding-3-small", "input" => "a kiln"},
          "axai_forged.mac"
        )

      assert conn.status == 401

      assert %{
               "error" =>
                 %{"type" => "invalid_request_error", "code" => "invalid_api_key"} = error
             } =
               Jason.decode!(conn.resp_body)

      assert is_binary(error["message"])
      refute_received :provider_called
    end
  end
end
