defmodule LagrangeWeb.Api.Actions do
  @moduledoc """
  The forward target for the AshJsonApi routes (`api/FR-006`). An attribute
  the route's action does not take is dropped before the action runs and
  named in the answer's `meta.ignored`; every 404 is the same error, so a
  foreign resource reads exactly as a missing one.
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  alias LagrangeWeb.Api.Errors

  @domains [Lagrange.Engine]

  @impl Plug
  def init(opts), do: LagrangeWeb.Api.Router.init(opts)

  @impl Plug
  def call(conn, router_opts) do
    conn
    |> uniform_not_found()
    |> ignore_unknown_attributes()
    |> LagrangeWeb.Api.Router.call(router_opts)
  end

  @doc "The attribute names `conn`'s route takes, or `:any` when no action route matches."
  @spec accepted(Plug.Conn.t()) :: [String.t()] | :any
  def accepted(conn) do
    Enum.find_value(resources(), :any, fn resource ->
      case resource.json_api_match_route(conn.method, conn.path_info) do
        {:ok, route, _params} -> inputs(resource, route.action)
        :error -> nil
      end
    end)
  end

  defp resources do
    for domain <- @domains,
        resource <- Ash.Domain.Info.resources(domain),
        AshJsonApi.Resource in Spark.extensions(resource),
        do: resource
  end

  defp inputs(resource, action_name) do
    case Ash.Resource.Info.action(resource, action_name) do
      %{accept: accept, arguments: arguments} ->
        Enum.map(accept || [], &to_string/1) ++
          for(%{public?: true, name: name} <- arguments, do: to_string(name))

      _other ->
        :any
    end
  end

  defp ignore_unknown_attributes(
         %Plug.Conn{
           method: method,
           body_params: %{"data" => %{"attributes" => %{} = attributes} = data} = body
         } = conn
       )
       when method in ["POST", "PATCH"] do
    case accepted(conn) do
      :any ->
        conn

      accepted ->
        case Map.keys(attributes) -- accepted do
          [] ->
            conn

          ignored ->
            body = %{body | "data" => %{data | "attributes" => Map.drop(attributes, ignored)}}

            %{conn | body_params: body, params: Map.merge(conn.params, body)}
            |> register_before_send(&name_ignored(&1, ignored))
        end
    end
  end

  defp ignore_unknown_attributes(conn), do: conn

  defp name_ignored(%Plug.Conn{status: status, resp_body: resp_body} = conn, ignored)
       when status in 200..299 do
    case JSON.decode(IO.iodata_to_binary(resp_body || "")) do
      {:ok, %{} = document} ->
        meta = Map.put(document["meta"] || %{}, "ignored", ignored)
        %{conn | resp_body: JSON.encode!(Map.put(document, "meta", meta))}

      _not_json ->
        conn
    end
  end

  defp name_ignored(conn, _ignored), do: conn

  defp uniform_not_found(conn) do
    register_before_send(conn, fn
      %Plug.Conn{status: 404} = conn ->
        %{conn | resp_body: JSON.encode!(%{"errors" => [Errors.not_found()]})}
        |> put_resp_content_type(Errors.media_type(), nil)

      conn ->
        conn
    end)
  end
end
