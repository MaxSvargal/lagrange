defmodule Lagrange.Hosting.Web.AiGateway do
  @moduledoc """
  The AI gateway's HTTP face for applications (`metering/FR-028`), mounted
  at `/gateway/v1` (`web-shell/FR-431`): the bearer is the application's AI
  token. A chat reply streams back as server-sent events, `text` per chunk
  and one `done` or `error`; a refusal before the call is a JSON answer
  saying why. Under `/v1` it speaks the OpenAI shape (`hosting/FR-1955`).
  """
  @moduledoc tier: :public
  use Plug.Router

  alias Lagrange.Hosting.AiGateway
  alias Lagrange.Hosting.Web.AiGateway.OpenAi

  plug(:match)
  plug(:dispatch)

  post "/chat" do
    chat(conn, conn.body_params)
  end

  post "/embeddings" do
    embeddings(conn, conn.body_params)
  end

  post "/v1/chat/completions" do
    OpenAi.chat(conn, bearer(conn), conn.body_params)
  end

  post "/v1/embeddings" do
    OpenAi.embeddings(conn, bearer(conn), conn.body_params)
  end

  match "/v1/*_rest" do
    OpenAi.not_found(conn)
  end

  match _ do
    send_resp(conn, 404, "")
  end

  defp chat(conn, params) do
    case AiGateway.admit(bearer(conn)) do
      {:ok, admission} ->
        conn =
          conn
          |> put_resp_content_type("text/event-stream")
          |> put_resp_header("cache-control", "no-cache")
          |> send_chunked(200)

        ref = make_ref()
        Process.put(ref, conn)

        result =
          AiGateway.chat(admission, params, fn {:text, text} ->
            send_event(ref, "text", %{text: text})
          end)

        case result do
          {:ok, reply} -> send_event(ref, "done", reply)
          {:error, reason} -> send_event(ref, "error", error(reason))
        end

        Process.delete(ref)

      {:error, reason} ->
        refuse(conn, reason)
    end
  end

  defp embeddings(conn, %{"input" => input}) when is_binary(input),
    do: embeddings(conn, %{"input" => [input]})

  defp embeddings(conn, %{"input" => [_ | _] = inputs}) do
    if Enum.all?(inputs, &is_binary/1) do
      case AiGateway.embeddings(bearer(conn), inputs) do
        {:ok, result} -> json(conn, 200, result)
        {:error, reason} -> refuse(conn, reason)
      end
    else
      input_required(conn)
    end
  end

  defp embeddings(conn, _params), do: input_required(conn)

  defp input_required(conn), do: json(conn, 400, %{error: "input_required"})

  defp bearer(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token | _rest] -> String.trim(token)
      _none -> nil
    end
  end

  defp refuse(conn, :unknown_token), do: json(conn, 401, %{error: "unknown_token"})
  defp refuse(conn, {:cap_reached, _resets_at} = reason), do: json(conn, 429, error(reason))

  defp refuse(conn, {:too_many_inputs, max}),
    do: json(conn, 400, %{error: "too_many_inputs", max: max})

  defp refuse(conn, {:input_too_large, max}),
    do: json(conn, 413, %{error: "input_too_large", max_bytes: max})

  defp refuse(conn, reason), do: json(conn, 502, error(reason))

  defp error({:cap_reached, resets_at}),
    do: %{error: "cap_reached", resets_at: DateTime.to_iso8601(resets_at)}

  defp error(:not_configured), do: %{error: "not_configured"}
  defp error(_reason), do: %{error: "unavailable"}

  defp json(conn, status, body) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(body))
  end

  defp send_event(ref, event, data) do
    case chunk(Process.get(ref), "event: #{event}\ndata: #{Jason.encode!(data)}\n\n") do
      {:ok, conn} -> Process.put(ref, conn)
      {:error, _closed} -> :ok
    end
  end
end
