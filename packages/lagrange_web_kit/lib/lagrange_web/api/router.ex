defmodule LagrangeWeb.Api.Router do
  @moduledoc """
  The v1 JSON:API routes AshJsonApi derives from the exposed actions, and
  the OpenAPI document describing them with the routes `LagrangeWeb.Extension`
  mounts itself (`api/FR-001`).
  """
  @moduledoc tier: :public
  use AshJsonApi.Router,
    domains: [Lagrange.Engine],
    open_api: "/open_api",
    open_api_title: "API",
    open_api_version: "1",
    open_api_servers: ["/api/v1"],
    prefix: "/api/v1",
    modify_open_api: {LagrangeWeb.Api.OpenApi, :extend, []}
end
