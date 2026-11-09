defmodule LagrangeWeb.Api.OpenApi do
  @moduledoc """
  Adds the routes AshJsonApi does not derive, the run event stream and the
  gate answer, to the v1 OpenAPI document (`api/FR-001`).
  """
  @moduledoc tier: :public
  alias OpenApiSpex.{MediaType, Operation, Parameter, PathItem, RequestBody, Response, Schema}

  @json_api "application/vnd.api+json"
  @server "/api/v1"

  @doc """
  Loads the module of every public calculation the v1 domains expose.
  AshJsonApi offers a calculation as a filter only when its module is
  already loaded.
  """
  @spec load_calculations() :: :ok
  def load_calculations do
    for resource <- Ash.Domain.Info.resources(Lagrange.Engine),
        %{calculation: {module, _opts}} <- Ash.Resource.Info.public_calculations(resource),
        do: Code.ensure_loaded(module)

    :ok
  end

  @doc false
  def extend(%OpenApiSpex.OpenApi{} = spec, _conn, _opts) do
    paths =
      spec.paths
      |> Map.new(fn {path, item} -> {String.replace_prefix(path, @server, ""), item} end)
      |> Map.put("/runs/{id}/events", %PathItem{get: events()})
      |> Map.put("/gates/{id}/{action}", %PathItem{post: answer()})

    %{spec | paths: paths, info: %{spec.info | title: Lagrange.Config.product_name() <> " API"}}
  end

  defp events do
    %Operation{
      operationId: "run_events",
      tags: ["run"],
      summary: "The run's events as a server-sent event stream",
      description: """
      Each frame carries `id: <seq>`, `event: <kind>` and the event as JSON. \
      `Last-Event-ID` resumes after that sequence number. The stream closes \
      once the run is finished.\
      """,
      parameters: [
        path_param("id", "The run's id"),
        %Parameter{
          name: "Last-Event-ID",
          in: :header,
          required: false,
          description: "Resume after this sequence number",
          schema: %Schema{type: :integer}
        }
      ],
      responses: %{
        "200" => %Response{
          description: "The event stream",
          content: %{"text/event-stream" => %MediaType{schema: %Schema{type: :string}}}
        },
        "401" => error("The token is missing, revoked or expired"),
        "404" => error("No such run for this token"),
        "429" => error("Too many requests")
      }
    }
  end

  defp answer do
    %Operation{
      operationId: "answer_gate",
      tags: ["gate"],
      summary: "Answers an open gate",
      description: """
      `decide` answers with `decision`. Any other `action` is one the gate \
      declares, answered with its `inputs`.\
      """,
      parameters: [
        path_param("id", "The gate's id"),
        path_param("action", "decide or a declared action")
      ],
      requestBody: %RequestBody{
        required: true,
        content: %{
          @json_api => %MediaType{
            schema: %Schema{
              type: :object,
              required: [:data],
              properties: %{
                data: %Schema{
                  type: :object,
                  properties: %{
                    type: %Schema{type: :string, enum: ["gate"]},
                    attributes: %Schema{
                      type: :object,
                      properties: %{
                        decision: %Schema{
                          type: :object,
                          properties: %{},
                          additionalProperties: true
                        },
                        inputs: %Schema{
                          type: :object,
                          properties: %{},
                          additionalProperties: true
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      },
      responses: %{
        "200" => %Response{
          description: "The answered gate",
          content: %{@json_api => %MediaType{schema: answered()}}
        },
        "401" => error("The token is missing, revoked or expired"),
        "403" => error("The token's grants do not include gates:write"),
        "404" => error("No such gate or action for this token"),
        "409" => error("The gate is no longer open"),
        "422" => error("The answer is not valid"),
        "429" => error("Too many requests")
      }
    }
  end

  defp answered do
    %Schema{
      type: :object,
      properties: %{
        data: %Schema{
          type: :object,
          properties: %{
            type: %Schema{type: :string, enum: ["gate"]},
            id: %Schema{type: :string, format: :uuid},
            attributes: %Schema{
              type: :object,
              properties: %{
                kind: %Schema{type: :string},
                state: %Schema{type: :string},
                decision: %Schema{
                  type: :object,
                  properties: %{},
                  additionalProperties: true,
                  nullable: true
                },
                decided_at: %Schema{type: :string, format: :"date-time", nullable: true}
              }
            }
          }
        },
        meta: %Schema{
          type: :object,
          properties: %{
            run: %Schema{
              type: :object,
              nullable: true,
              properties: %{
                id: %Schema{type: :string, format: :uuid},
                state: %Schema{type: :string}
              }
            }
          }
        }
      }
    }
  end

  defp path_param(name, description) do
    %Parameter{
      name: name,
      in: :path,
      required: true,
      description: description,
      schema: %Schema{type: :string}
    }
  end

  defp error(description) do
    %Response{
      description: description,
      content: %{
        @json_api => %MediaType{
          schema: %OpenApiSpex.Reference{"$ref": "#/components/schemas/errors"}
        }
      }
    }
  end
end
