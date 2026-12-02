defmodule Lagrange.Engine.Mcp do
  @moduledoc """
  The MCP protocol for the platform's tools, as one pure function from a
  request body to a response.

  A token's grant has a scope, and the scope is the whole of what it can list
  and call (`engine/FR-414/S6`): a run's grant sees the tools its pipeline
  declares `mcp true` (`Lagrange.Engine.Tools`), in declared order; any
  other scope sees what its configured `Lagrange.Engine.Mcp.Scope` answers
  (`config :lagrange_engine, Lagrange.Engine.Mcp, scopes: [...]`). A name outside the
  scope is answered as a tool that does not exist.

  A tool may define `definition/1`, which is handed the grant: `render` takes a
  workspace `path` on a variant's grant and an application `route` on a run's.

  A tool may also define `available?(grant)`: `save_template` exists only for
  a design in a template-editing conversation. Both
  `tools/list` and `tools/call` ask it, so where it is false the tool is
  answered exactly as a name that does not exist. So is a tool the grant's
  allowlist leaves out (`Grants.allow/2`, the launch's profile).

  Streamable HTTP, answered with plain JSON: a request with an `id` gets a
  JSON-RPC response, a notification gets `202` and no body. The server never
  opens an SSE stream (`GET` is `405`), which the transport allows and the
  CLI's client accepts.

  A token `<grant>/<server>` names a stage's declared server
  (`model-access/FR-074`): its request is forwarded as it is to that server's
  process, and its reply returned.

  ⚠️ A tool's failure is a result (`isError: true`), never a JSON-RPC error: the CLI reads
  that as a broken server and drops the tool for the rest of the turn.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Roles.Context, as: RoleContext
  alias Lagrange.Engine.RunWorkspace
  alias Lagrange.Engine.Tool.Context
  alias Lagrange.Engine.Tools
  alias Lagrange.Engine.Grants

  # lint.comments:allow (a protocol version, not history)
  @protocol "2025-06-18"

  # What a grant's work is called in the sentence a spent ceiling answers.
  @spent_in %{variant: "this design", run: "this stage", capture: "this pass"}

  @doc """
  Answers one HTTP request for `token`. Returns `{status, body}`, where `body`
  is `nil` for an empty response.
  """
  @spec handle(String.t(), String.t(), binary(), keyword()) :: {pos_integer(), binary() | nil}
  def handle(method, token, body, opts \\ [])

  def handle("POST", token, body, opts) do
    case Grants.lookup(token) do
      {:ok, %{scope: :server, forward: forward}} -> forward.(body)
      {:ok, grant} -> answer(Jason.decode(body), token, grant, opts)
      :error -> {404, nil}
    end
  end

  def handle("DELETE", _token, _body, _opts), do: {200, nil}
  def handle(_method, _token, _body, _opts), do: {405, nil}

  defp answer({:ok, %{"id" => id, "method" => method} = request}, token, grant, opts) do
    {200, Jason.encode!(respond(id, method, Map.get(request, "params", %{}), token, grant, opts))}
  end

  defp answer({:ok, %{"method" => _notification}}, _token, _grant, _opts), do: {202, nil}
  defp answer({:ok, list}, _token, _grant, _opts) when is_list(list), do: {202, nil}
  defp answer(_unreadable, _token, _grant, _opts), do: {400, nil}

  defp respond(id, "initialize", params, _token, _grant, _opts) do
    result(id, %{
      "protocolVersion" => Map.get(params, "protocolVersion", @protocol),
      "capabilities" => %{"tools" => %{}},
      "serverInfo" => %{"name" => Lagrange.Config.product_name(), "version" => "1"}
    })
  end

  defp respond(id, "ping", _params, _token, _grant, _opts), do: result(id, %{})

  defp respond(id, "tools/list", _params, _token, grant, _opts),
    do: result(id, %{"tools" => for({_tool, definition} <- tools(grant), do: definition)})

  defp respond(id, "tools/call", %{"name" => name} = params, token, grant, opts) do
    arguments = Map.get(params, "arguments") || %{}
    result(id, call(name, arguments, token, grant, opts))
  end

  defp respond(id, method, _params, _token, _grant, _opts),
    do: %{
      "jsonrpc" => "2.0",
      "id" => id,
      "error" => %{"code" => -32_601, "message" => "no method #{method}"}
    }

  defp call(name, arguments, token, grant, opts) do
    case Enum.find(tools(grant), fn {_tool, definition} -> definition["name"] == name end) do
      nil -> failure("there is no tool named #{name}")
      {tool, _definition} -> spend_and_call(tool, name, arguments, token, grant, opts)
    end
  end

  # The grant's scope's tools, less any whose `available?/1` says no or its
  # allowlist leaves out.
  defp tools(grant) do
    for tool <- scope(grant),
        available?(tool, grant),
        definition = definition(tool, grant),
        Grants.allows?(grant, definition["name"]),
        do: {tool, definition}
  end

  defp scope(%{scope: :run} = grant),
    do: Tools.exposed(Pipelines.for_run(%{pipeline: Map.get(grant, :pipeline)}))

  defp scope(%{scope: scope} = grant) do
    case Lagrange.Config.get_env(:lagrange_engine, __MODULE__, [])[:scopes][scope] do
      nil -> []
      module -> module.tools(grant)
    end
  end

  defp definition(tool, grant) do
    if function_exported?(tool, :definition, 1),
      do: tool.definition(grant),
      else: tool.definition()
  end

  defp available?(tool, grant) do
    Code.ensure_loaded(tool)
    not function_exported?(tool, :available?, 1) or tool.available?(grant)
  end

  defp spend_and_call(tool, name, arguments, token, grant, opts) do
    with {:ok, opts} <- run_scope(grant, opts) do
      spend_and_run(tool, name, arguments, token, grant, opts)
    end
  end

  # A run's grant calls its tools as the run's person (`engine/FR-555`). A
  # grant whose run is gone keeps the opts it was given.
  # ⚠️ `authorize?: false`: the grant names this one run; its scope is
  # rebuilt from the run's own reference.
  defp run_scope(%{run_id: run_id}, opts) when is_binary(run_id) do
    with {:ok, %Lagrange.Engine.Run{} = run} <-
           Ash.get(Lagrange.Engine.Run, run_id, authorize?: false, not_found_error?: false),
         {:ok, scope} <- RoleContext.scope_for(run) do
      {:ok, Keyword.put(opts, :scope, scope)}
    else
      {:ok, nil} -> {:ok, opts}
      {:error, _reason} -> unavailable()
    end
  end

  defp run_scope(_grant, opts), do: {:ok, opts}

  defp unavailable, do: failure("the person this run acts for is no longer available")

  defp spend_and_run(tool, name, arguments, token, grant, opts) do
    case Grants.spend(token, name) do
      :ok ->
        try do
          tool.call(arguments, grant, opts)
        rescue
          error ->
            Logger.error(
              "mcp: #{name} raised: " <> Exception.format(:error, error, __STACKTRACE__)
            )

            failure("#{name} failed: #{Exception.message(error)}")
        end

      {:over, ceiling, left} ->
        failure(
          "#{name} has been used #{ceiling} times in #{@spent_in[grant.scope]}, " <>
            "which is its ceiling. " <> still_open(left, grant)
        )
    end
  end

  defp still_open(left, grant) do
    case for({_tool, %{"name" => name}} <- tools(grant), left[name], do: name) do
      [] -> "Carry on with what you have."
      open -> "Still open: " <> Enum.map_join(open, ", ", &"#{&1} (#{left[&1]} left)") <> "."
    end
  end

  @doc """
  Runs an MCP tool as a stage body: `consumed` are its arguments, under its
  run's grant. A result marked `isError` fails the stage with that result.
  """
  @spec run_tool(module(), map(), Context.t()) ::
          {:ok, %{result: term()}} | {:failed, :tool_failed, map()}
  def run_tool(module, consumed, %Context{run_id: run_id} = context) do
    grant = %{scope: :run, run_id: run_id, environment_id: environment_id(run_id)}
    arguments = Map.new(consumed, fn {key, value} -> {to_string(key), value} end)

    case run_scope(grant, context, []) do
      {:ok, opts} -> module.call(arguments, grant, opts) |> tool_answer()
      failure -> tool_answer(failure)
    end
  end

  defp tool_answer(%{"isError" => true} = failure), do: {:failed, :tool_failed, failure}
  defp tool_answer(result), do: {:ok, %{result: result}}

  defp run_scope(_grant, %Context{scope: %Lagrange.Scope{} = scope}, opts),
    do: {:ok, Keyword.put(opts, :scope, scope)}

  defp run_scope(grant, _context, opts), do: run_scope(grant, opts)

  # ⚠️ `authorize?: false`: the stage running the tool was admitted under its
  # run's scope; this reads that one run's environment.
  defp environment_id(run_id) do
    case Ash.get(Lagrange.Engine.Run, run_id, authorize?: false) do
      {:ok, run} -> RunWorkspace.environment_id(run)
      {:error, _reason} -> nil
    end
  end

  @doc "A tool result the model reads as a failure it can route around."
  @spec failure(String.t()) :: map()
  def failure(text), do: %{"content" => [text(text)], "isError" => true}

  @doc "One text content block."
  @spec text(String.t()) :: map()
  def text(text), do: %{"type" => "text", "text" => text}

  @doc "One image content block."
  @spec image(binary(), String.t()) :: map()
  def image(bytes, mime),
    do: %{"type" => "image", "data" => Base.encode64(bytes), "mimeType" => mime}

  defp result(id, result), do: %{"jsonrpc" => "2.0", "id" => id, "result" => result}
end
