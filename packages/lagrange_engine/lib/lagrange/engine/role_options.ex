defmodule Lagrange.Engine.RoleOptions do
  @moduledoc """
  Every option a pipeline may declare for a role (`engine/FR-470`): its
  type, default, meaning, its concern and the requirement that introduced
  it (`engine/FR-472`), with the engine function that reads it as the host
  configures it under `:readers` (`engine/FR-470`). The model DSL's
  schema, `Lagrange.Engine.Flow.Step.model_options/0` and the engine's
  defaults are built from this list.

  A model option is declared under its concern in `model`'s
  `role_options`, as its `key` (its name unless the entry gives one). A
  `concern: :role` option is written on the role entity. The list's length
  equals the number in `ops/baselines/role_options.ceiling`.
  """

  @concerns [:tools, :escalation, :prompt, :watch]
  @ceiling "ops/baselines/role_options.ceiling"

  @type concern :: :tools | :escalation | :prompt | :watch | :role
  @type option :: %{
          required(:name) => atom(),
          required(:concern) => concern(),
          required(:requirement) => String.t(),
          optional(:key) => atom(),
          required(:type) => term(),
          required(:default) => term(),
          required(:doc) => String.t(),
          required(:reader) => {module(), atom(), arity()} | nil
        }

  @options [
    %{
      name: :subjects,
      concern: :tools,
      requirement: "engine/FR-428",
      type: {:list, :string},
      default: [],
      doc: "Profile subjects the role's stages are configured under, beside its own."
    },
    %{
      name: :grants,
      concern: :tools,
      requirement: "engine/FR-428",
      type: {:in, [:run, :none]},
      default: :none,
      doc: "`:run` grants the role's stages every platform tool, run tools included."
    },
    %{
      name: :mcp_servers,
      concern: :tools,
      requirement: "model-access/FR-073",
      key: :servers,
      type: {:custom, Lagrange.Engine.McpServer, :validate, []},
      default: [],
      doc:
        "Modules implementing `Lagrange.Engine.McpServer`: the product's own MCP servers " <>
          "the role's stages hold beside their grant, each started confined per invocation."
    },
    %{
      name: :measured_by,
      concern: :escalation,
      requirement: "engine/FR-428",
      type: {:in, [:size, nil]},
      default: nil,
      doc: "`:size` measures the role's plan against the escalation bounds."
    },
    %{
      name: :judges,
      concern: :escalation,
      requirement: "engine/FR-428",
      type: :boolean,
      default: false,
      doc: "The role returns verdicts; its second send-back brings the escalation target in."
    },
    %{
      name: :escalates_to,
      concern: :escalation,
      requirement: "engine/FR-428",
      type: :any,
      default: nil,
      doc: "The `{role, pass}` an escalation of this role's stage hands the run to."
    },
    %{
      name: :draft_keys,
      concern: :prompt,
      requirement: "engine/FR-428",
      type: {:list, :string},
      default: [],
      doc: "The plan keys an escalation hands to its target as the draft."
    },
    %{
      name: :continues_plan,
      concern: :prompt,
      requirement: "engine/FR-428",
      type: :boolean,
      default: false,
      doc: "The execute call continues the session its plan call opened."
    },
    %{
      name: :resumes_role_session,
      concern: :prompt,
      requirement: "engine/FR-428",
      type: :boolean,
      default: false,
      doc:
        "A new stage of the role resumes the session of the run's latest finished stage " <>
          "of the same role, and is sent what changed since."
    },
    %{
      name: :prompt_sections,
      concern: :prompt,
      requirement: "engine/FR-428",
      key: :sections,
      type: {:list, :atom},
      default: [],
      doc:
        "Extra prompt sections; `:project_items` adds the run's build and items, " <>
          "a module implementing `Lagrange.Engine.Roles.PromptSections` adds its own."
    },
    %{
      name: :suggests_profile,
      concern: :watch,
      requirement: "engine/FR-428",
      type: :boolean,
      default: false,
      doc: "The role's stages may suggest profile changes."
    },
    %{
      name: :droughts,
      concern: :watch,
      requirement: "engine/FR-428",
      type: :boolean,
      default: false,
      doc: "The role's stages are watched for tool droughts."
    },
    %{
      name: :workspace,
      concern: :role,
      requirement: "engine/FR-428",
      type: {:in, [:writes, :reads]},
      default: :reads,
      doc: "`:writes` marks the role that edits the run's workspace."
    },
    %{
      name: :run_kind,
      concern: :role,
      requirement: "engine/FR-428",
      type: :atom,
      default: nil,
      doc: "The kind of a run that reached a stage of this role."
    }
  ]

  @readers %{
    subjects: {"Lagrange.Engine.Pipelines", :subjects, 1},
    grants: {"Lagrange.Engine.StageTools", :granted, 2},
    mcp_servers: {"Lagrange.Engine.StageTools", :servers, 2},
    measured_by: {"Lagrange.Engine.Escalation", :check, 2},
    judges: {"Lagrange.Engine.Escalation", :at_send_back, 4},
    escalates_to: {"Lagrange.Engine.Escalation", :at_send_back, 4},
    draft_keys: {"Lagrange.Engine.Pipeline", :escalate, 2},
    continues_plan: {"Lagrange.Engine.Roles.Model", :continues_plan?, 1},
    resumes_role_session: {"Lagrange.Engine.Roles.Model", :sent_back_from, 1},
    prompt_sections: {"Lagrange.Engine.Roles.PromptSections", :with_items, 2},
    suggests_profile: {"Lagrange.Engine.Profiles.Defaults", :for, 1},
    droughts: {"Lagrange.Engine.Walls.Detect", :new, 1},
    workspace: {"Lagrange.Engine.StageExecution", :execute, 2},
    run_kind: {"Lagrange.Engine.Run.Kind", :expression, 2}
  }

  @reader_mfas Map.new(@readers, fn {name, {module, function, arity}} ->
                 {name, {Module.concat([module]), function, arity}}
               end)

  @doc "Every role option, in declaration order, with its reader: the host's `:readers` over the engine's."
  @spec all() :: [option()]
  def all do
    readers = Map.merge(@reader_mfas, Lagrange.Config.get_env(:lagrange_engine, :readers, %{}))
    for option <- @options, do: Map.put(option, :reader, Map.get(readers, option.name))
  end

  @doc "The concerns a role's model options are declared under."
  @spec concerns() :: [concern()]
  def concerns, do: @concerns

  @doc "The model options: every option but those written on the role entity."
  @spec model() :: [option()]
  def model, do: for(option <- @options, option.concern != :role, do: option)

  @doc "The options of `concern`."
  @spec of(concern()) :: [option()]
  def of(concern), do: for(%{concern: ^concern} = option <- @options, do: option)

  @doc "The name `option` is written as under its concern."
  @spec key(option()) :: atom()
  def key(option), do: Map.get(option, :key, option.name)

  @doc "Each option's name and default."
  @spec defaults() :: keyword()
  def defaults, do: for(option <- @options, do: {option.name, option.default})

  @doc "The Spark schema of the role entity's options (`:role`) or of `role_options` (`:model`)."
  @spec schema(:model | :role) :: keyword()
  def schema(:role), do: for(option <- of(:role), do: {option.name, spec(option)})

  def schema(:model) do
    grouped =
      for concern <- @concerns do
        {concern,
         [
           type: {:custom, __MODULE__, :validate, [concern]},
           default: [],
           doc: Enum.map_join(of(concern), ", ", &"`#{key(&1)}`")
         ]}
      end

    flat =
      for option <- model(),
          do: {option.name, [type: :any, doc: "Refused: declared under `#{option.concern}:`."]}

    grouped ++ flat
  end

  defp spec(option) do
    spec = [type: option.type, doc: option.doc]
    if option.default == nil, do: spec, else: spec ++ [default: option.default]
  end

  @doc "Validates the options declared under `concern`; a misplaced one is told its concern."
  @spec validate(term(), concern()) :: {:ok, keyword()} | {:error, String.t()}
  def validate(value, concern) do
    schema = for option <- of(concern), do: {key(option), spec(option)}

    cond do
      not Keyword.keyword?(value) ->
        {:error, "`#{concern}:` takes a keyword list, got #{inspect(value)}"}

      (misplaced = misplaced(Keyword.keys(value), concern)) != [] ->
        {:error, Enum.join(misplaced, "; ")}

      true ->
        case Spark.Options.validate(value, schema) do
          {:ok, validated} -> {:ok, validated}
          {:error, error} -> {:error, "`#{concern}:`: #{Exception.message(error)}"}
        end
    end
  end

  defp misplaced(keys, concern) do
    own = Enum.map(of(concern), &key/1)

    for key <- keys, key not in own do
      case Enum.find(model(), &(key(&1) == key or &1.name == key)) do
        nil -> "#{inspect(key)} is no option of `#{concern}:`"
        option -> "#{key(option)} belongs under `#{option.concern}:`, not `#{concern}:`"
      end
    end
  end

  @doc """
  `:ok` when the list holds exactly `ceiling` options, the number recorded
  in `ops/baselines/role_options.ceiling` (`engine/FR-472`).
  """
  @spec within_ceiling(non_neg_integer()) :: :ok | {:error, String.t()}
  def within_ceiling(ceiling) do
    count = length(@options)

    cond do
      count > ceiling ->
        {:error,
         "#{count} role options exceed the ceiling of #{ceiling} in #{@ceiling}: " <>
           "fold the new option into an existing concern's, or raise the ceiling " <>
           "beside the requirement that needs it"}

      count < ceiling ->
        {:error, "#{count} role options are under the ceiling of #{ceiling}: lower #{@ceiling}"}

      true ->
        :ok
    end
  end
end
