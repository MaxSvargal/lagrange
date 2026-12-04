defmodule Lagrange.Engine.StageTools do
  @moduledoc """
  The platform tools a build stage holds while it runs.

  A stage that runs against the materialized application (`FullstackStage`'s
  roles) holds `inspect_app` and `render` on its run's environment only while
  the stage runs; a role declaring `grants: :run` holds the run ceilings
  (`engine/FR-428`). The token rides on the context, and `Lagrange.Engine.Roles.Model`
  launches the CLI with it, confined to the egress proxy.

  ⚠️ Granted and revoked in the worker's process, around the whole invocation: an
  `after` in the role's task would not run when the worker kills it.

  A worker killed outright leaves a grant the run's next stage clears before its own.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Grants
  alias Lagrange.Engine.Grants, as: Ceilings
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Profiles.Resolved
  alias Lagrange.Engine.PromptSource
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.RunWorkspace

  @run_only ~w(test compile check generate scaffold install set_setting vendor_js)

  @doc "Runs `fun` with `context` holding the stage's tools, and revokes them after."
  @spec holding(Context.t(), (Context.t() -> result)) :: result when result: term()
  def holding(%Context{run: run, stage: stage} = context, fun) do
    Grants.revoke_run(run.id)

    case grant(run, {stage.role, Map.get(stage, :pass)}) do
      nil ->
        fun.(context)

      token ->
        try do
          fun.(%{context | tools: token})
        after
          Grants.revoke(token)
        end
    end
  end

  @doc """
  The platform tools `step`'s stage is granted, each with its per-grant
  ceiling. `step` is a `{role, pass}` or a role, which is its unnamed pass.
  """
  @spec granted(atom() | {atom(), atom() | nil}) :: %{String.t() => pos_integer()}
  def granted(step), do: granted(Pipelines.owner(role(step)), step)

  @doc "The platform tools `step`'s stage of `pipeline` is granted; see `granted/1`."
  @spec granted(Pipelines.pipeline() | nil, atom() | {atom(), atom() | nil}) ::
          %{String.t() => pos_integer()}
  def granted(pipeline, step) do
    cond do
      Pipelines.capability(pipeline, role(step), :grants) == :run ->
        Ceilings.ceilings(:run)

      RunWorkspace.needed?(pipeline, step) ->
        Map.drop(Ceilings.ceilings(:run), ["generate_image" | @run_only])

      true ->
        %{}
    end
  end

  @doc """
  The MCP server modules `step`'s stage of `pipeline` declares
  (`model-access/FR-073`), `[]` for none.
  """
  @spec servers(Pipelines.pipeline() | nil, atom() | {atom(), atom() | nil}) :: [module()]
  def servers(pipeline, step), do: Pipelines.capability(pipeline, role(step), :mcp_servers)

  @doc "Every MCP server module a registered pipeline's role declares, once each."
  @spec declared_servers() :: [module()]
  def declared_servers do
    for pipeline <- Pipelines.names(),
        role <- Pipelines.roles_with(pipeline, :mcp_servers),
        module <- servers(pipeline, role),
        uniq: true,
        do: module
  end

  defp role({role, _pass}), do: role
  defp role(role), do: role

  defp grant(run, step) do
    with true <- RunWorkspace.needed?(Map.get(run, :pipeline), step),
         environment_id when is_binary(environment_id) <- RunWorkspace.environment_id(run) do
      Grants.grant({:run, run.id, environment_id, Map.get(run, :pipeline)})
    else
      _no_grant -> nil
    end
  end

  @doc """
  Whether a launch holds `WebFetch` (`model-access/FR-030`): the resolved
  profile's `web_fetch`, with `:first_reader` granting it to the stage that
  first reads the person's words.
  """
  @spec web_fetch?(Resolved.t(), boolean()) :: boolean()
  def web_fetch?(%Resolved{profile: %{web_fetch: :always}}, _first_reader?), do: true

  def web_fetch?(%Resolved{profile: %{web_fetch: :first_reader}}, first_reader?),
    do: first_reader?

  def web_fetch?(%Resolved{}, _first_reader?), do: false

  @fetch_ceiling 10

  @doc """
  The turns a launch holding `WebFetch` needs (`agents/FR-285`): one per
  link in the person's words and delivered directives, up to the tool's
  ceiling, plus one for the reply.
  """
  @spec fetch_turns(Context.t()) :: pos_integer()
  def fetch_turns(%Context{stage: stage}) do
    input = Map.get(stage, :input) || %{}

    links =
      [said(input) | directive_bodies(input)]
      |> Enum.flat_map(&links/1)
      |> Enum.uniq_by(&String.downcase(&1["url"]))

    min(length(links), @fetch_ceiling) + 1
  end

  defp directive_bodies(%{"directives" => directives}) when is_list(directives),
    do: for(%{"body" => body} when is_binary(body) <- directives, do: body)

  defp directive_bodies(_input), do: []

  defp said(input), do: PromptSource.said(Pipelines.prompt_source(), input)

  defp links(text), do: PromptSource.links(Pipelines.prompt_source(), text)

  @doc """
  Whether `context`'s stage is the first to read the person's words: the
  run's first stage to run, or one delivered a directive with a link.
  """
  @spec first_reader?(Context.t()) :: boolean()
  def first_reader?(%Context{} = context),
    do: linked_directive?(context.stage) or first_stage?(context)

  defp linked_directive?(%{input: %{"directives" => directives}}) when is_list(directives) do
    Enum.any?(directives, fn
      %{"body" => body} when is_binary(body) -> links(body) != []
      _other -> false
    end)
  end

  defp linked_directive?(_stage), do: false

  defp first_stage?(%Context{run: %{id: run_id}, stage: %{id: stage_id} = stage, scope: scope})
       when is_binary(run_id) and is_binary(stage_id) do
    run_id
    |> Lagrange.Engine.list_stages_for_run!(scope: scope)
    |> Enum.filter(&(&1.id < stage_id))
    |> Enum.all?(&(&1.role == stage.role and Map.get(&1, :pass) == Map.get(stage, :pass)))
  rescue
    _unreadable -> false
  end

  defp first_stage?(_context), do: false
end
