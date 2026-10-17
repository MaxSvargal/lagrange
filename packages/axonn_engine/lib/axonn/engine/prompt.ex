defmodule Axonn.Engine.Prompt do
  @moduledoc """
  The one anatomy every role's prompt has (`agents/FR-279`), assembled here.

  | # | Layer | Owner | Where it is sent |
  |---|---|---|---|
  | 1 | platform preamble | platform | system prompt |
  | 2 | role identity | role | system prompt |
  | 3 | the call's method | role | message |
  | 4 | task: objective and constraints | run | message |
  | 5 | the inputs the call declares | run | message |
  | 6 | runtime sections | run | message |
  | 7 | output contract | platform | message |
  | 8 | the person's directives | person | message, last |

  Layers 1 and 2 are `system/1`: the same for every call of a role, so a
  resumed session and the provider's prompt cache see one system prompt.
  `Axonn.Engine.Roles.Model` hands them to the harness as `:system`, and
  `Axonn.ModelAccess.Cli.Args` puts them before the boundary note.

  Layers 3 to 5 and 7 are the call's method, which places the task block,
  its declared inputs and the contract (`Axonn.Engine.Roles.Method`). Layers
  6 and 8 are `Axonn.Engine.Roles.PromptSections`, which fills the slots the
  method left at launch.

  `assemble/4` composes all of it the way a launch does, for a preview, a
  golden fixture or a test, without launching anything.
  """

  alias Axonn.Engine.Digest
  alias Axonn.Engine.Pipelines
  alias Axonn.Engine.Profiles
  alias Axonn.Engine.Prompt.Markers
  alias Axonn.Engine.Prompt.Selected
  alias Axonn.Engine.Prompt.Template
  alias Axonn.Engine.Prompt.Versions
  alias Axonn.Engine.Roles.Context
  alias Axonn.Engine.Roles.PromptSections

  require Logger

  @enforce_keys [:system, :message, :layers]
  defstruct [:system, :message, :layers, sent: %{}]

  @typedoc """
  An assembled prompt: the system prompt's layers, the message, every layer
  with its owner, and the digests the session holds once it is sent.
  """
  @type t :: %__MODULE__{
          system: [String.t()],
          message: String.t(),
          layers: [{atom(), atom(), String.t()}],
          sent: map()
        }

  @preamble_path Path.join(__DIR__, "prompt/shipped/platform.preamble.md")
  @external_resource @preamble_path
  @preamble_source File.read!(@preamble_path)
  @preamble Template.parse!(@preamble_source, @preamble_path)
  [] = Template.undeclared(@preamble, ~w(pipeline lanes))

  @doc """
  The platform preamble (layer 1): what the pipeline is, from
  `Axonn.Engine.Pipeline.stages/0` and the shipped design lanes, so it
  cannot miscount.
  """
  @spec preamble(Selected.t() | nil) :: String.t()
  def preamble(selected \\ nil) do
    Template.render!(
      partial(selected, "partial.platform.preamble", "partial") || @preamble,
      %{pipeline: pipeline(), lanes: Enum.join(lanes(), ", ")},
      "platform.preamble"
    )
  end

  @doc """
  The warning a version earns when the tier it was tuned for is not the one
  its subject resolves to (`agents/FR-294/S3`), or `nil`. It
  warns and never refuses.
  """
  @spec tier_warning(atom() | String.t() | nil, atom() | String.t() | nil) :: String.t() | nil
  def tier_warning(tuned_for, tier) when tuned_for in [nil, ""] or tier in [nil, ""], do: nil

  def tier_warning(tuned_for, tier) do
    if to_string(tuned_for) == to_string(tier),
      do: nil,
      else: "tuned for the #{tuned_for} tier, but it resolves to #{tier}"
  end

  @doc """
  `tier_warning/2` for the version `resolved` names for `subject`, read from
  the registry; `nil` for the shipped text or a version that cannot be read.
  """
  @spec resolved_tier_warning(String.t(), Profiles.Resolved.t() | nil) :: String.t() | nil
  def resolved_tier_warning(subject, %{profile: %{prompt: version}, tier: tier})
      when is_integer(version) do
    case Versions.fetch(version_subject(subject), version) do
      {:ok, loaded} ->
        with warning when is_binary(warning) <- tier_warning(loaded.tuned_for, tier),
             do: "v#{version} was #{warning}"

      {:error, _reason} ->
        nil
    end
  end

  def resolved_tier_warning(_subject, _resolved), do: nil

  defp version_subject(subject) do
    case Axonn.Engine.Prompt.Subject.declaration(subject) do
      {:ok, _declaration} -> subject
      {:error, _reason} -> subject |> String.split(".") |> hd()
    end
  end

  @preamble_subject "partial.platform.preamble"
  @environment_subject "partial.lane.environment"

  @doc """
  The version of `subject` its resolved profile names, and of each partial
  it renders (`agents/FR-280`), from `profiles`, the registry a launch read
  once (`Axonn.Engine.Profiles.Loader.context/2`). With no registry read,
  the shipped text. A version that cannot be loaded falls back to the
  shipped text and says why; it never fails the launch.
  """
  @spec select(String.t(), Profiles.Context.t() | nil) :: Selected.t()
  def select(subject, nil), do: %Selected{subject: subject}

  def select(subject, %Profiles.Context{} = profiles) do
    partials =
      for partial <- partials_of(subject), into: %{}, do: {partial, choose(partial, profiles)}

    %{choose(subject, profiles) | partials: partials}
  end

  defp partials_of("lane." <> _method), do: [@preamble_subject, @environment_subject]

  defp partials_of(subject) do
    if Enum.any?(roles(), fn {role, _module} -> Atom.to_string(role) == subject end),
      do: [@preamble_subject],
      else: []
  end

  defp choose(subject, profiles) do
    case Profiles.resolve(subject, profiles).profile.prompt do
      version when is_integer(version) -> load(subject, version)
      _shipped -> %Selected{subject: subject}
    end
  end

  defp load(subject, version) do
    case Versions.fetch(subject, version) do
      {:ok, loaded} ->
        %Selected{subject: subject, version: version, loaded: loaded}

      {:error, reason} ->
        Logger.warning(
          "prompts: #{subject} version #{version} could not be loaded, the shipped text " <>
            "runs: #{reason}"
        )

        %Selected{
          subject: subject,
          fallback: %{"version" => version, "reason" => reason}
        }
    end
  end

  defp partial(%Selected{partials: partials}, subject, call),
    do: template(Map.get(partials, subject), call)

  defp partial(_none, _subject, _call), do: nil

  @doc """
  The design method a lane of `skill` is sent when `selected` names a
  version of its method or of the shared environment (`design/FR-310`),
  composed as the shipped one is (the product's `compose_method/2`,
  `Axonn.Engine.PromptSource`).
  `nil` when both are shipped: the skill's compiled method stands.
  """
  @spec lane_instructions(module(), Selected.t() | nil) :: String.t() | nil
  def lane_instructions(skill, %Selected{subject: subject} = selected) do
    method = template(selected, "method")
    environment = partial(selected, @environment_subject, "partial")

    if method || environment do
      mode =
        if method,
          do: Template.render!(method, %{}, subject),
          else: Axonn.Engine.Prompt.Subject.shipped("lane.#{skill.name()}").methods["method"]

      Pipelines.call(Pipelines.prompt_source(), :compose_method, [mode, environment], mode)
    end
  end

  def lane_instructions(_skill, _shipped), do: nil

  @doc """
  The research method a lane of `skill` is sent in its research rounds when
  `selected` names a version that holds one; `nil` otherwise, and the
  skill's shipped `research_instructions/0` stands.
  """
  @spec lane_research(module(), Selected.t() | nil) :: String.t() | nil
  def lane_research(_skill, %Selected{subject: subject} = selected) do
    case template(selected, "research") do
      nil -> nil
      research -> Template.render!(research, %{}, subject)
    end
  end

  def lane_research(_skill, _shipped), do: nil

  @doc false
  @spec template(Selected.t() | nil, atom() | String.t()) :: Template.t() | nil
  def template(%Selected{loaded: %{templates: templates}}, call),
    do: Map.get(templates, to_string(call))

  def template(_shipped, _call), do: nil

  @lanes_dir Application.compile_env(:axonn_engine, [__MODULE__, :lanes])

  @lane_identity_paths if(@lanes_dir,
                         do: Path.wildcard(Path.join([@lanes_dir, "*", "identity.md"])),
                         else: []
                       )

  @lane_identities (for path <- @lane_identity_paths do
                      @external_resource path
                      {path |> Path.dirname() |> Path.basename(), File.read!(path)}
                    end)

  @doc """
  The system prompt's layers for `role`, or for `{:lane, skill}`: the
  preamble, then its identity. `[]` for one with no shipped identity.
  """
  @spec system(atom() | module() | {:lane, module()}, Selected.t() | nil) :: [String.t()]
  def system(subject, selected \\ nil)

  def system({:lane, nil}, _selected), do: []

  def system({:lane, skill}, selected) when is_atom(skill) do
    case identity_source({:lane, skill}, selected) do
      nil -> []
      identity -> [String.trim_trailing(preamble(selected)), String.trim_trailing(identity)]
    end
  end

  def system(role, selected) do
    case identity_source(role, selected) do
      nil -> []
      identity -> [String.trim_trailing(preamble(selected)), String.trim_trailing(identity)]
    end
  end

  defp identity_source(_subject, %Selected{loaded: %{identity: identity}})
       when is_binary(identity),
       do: identity

  defp identity_source({:lane, skill}, _shipped) do
    case List.keyfind(@lane_identities, skill.name(), 0) do
      {_lane, identity} -> identity
      nil -> nil
    end
  end

  defp identity_source(role, _shipped) do
    case role_module(role) do
      {:ok, module} -> module.__identity__()
      :error -> nil
    end
  end

  @doc """
  The instruction digest of `role`'s `call` as `selected` sends it
  (`agents/FR-280`, `agents/FR-290`): `Axonn.Engine.Digest.canonical/1` over
  layers 1 to 3 as templates, never their rendered slots, and the version of
  each partial rendered. `nil` for a call the role has no method for.
  """
  @spec digest(atom() | module(), atom() | String.t(), Selected.t() | nil) :: String.t() | nil
  def digest(role, call, selected \\ nil) do
    with {:ok, module} <- role_module(role),
         method when is_binary(method) <- method_source(module, call, selected) do
      Digest.canonical(%{
        "preamble" => preamble_source(selected),
        "identity" => identity_source(role, selected),
        "method" => method,
        "partials" => partial_versions(selected)
      })
    else
      _none -> nil
    end
  end

  defp method_source(module, call, %Selected{loaded: %{sources: sources}}),
    do: Map.get(sources, to_string(call)) || shipped_source(module, call)

  defp method_source(module, call, _shipped), do: shipped_source(module, call)

  defp shipped_source(module, call) do
    Enum.find_value(module.__sources__(), fn {name, source} ->
      if Atom.to_string(name) == to_string(call), do: source
    end)
  end

  defp preamble_source(%Selected{
         partials: %{@preamble_subject => %{loaded: %{sources: sources}}}
       }),
       do: Map.get(sources, "partial", @preamble_source)

  defp preamble_source(_shipped), do: @preamble_source

  defp partial_versions(%Selected{partials: partials}),
    do: Map.new(partials, fn {name, partial} -> {name, version_label(partial)} end)

  defp partial_versions(_shipped), do: %{@preamble_subject => "shipped"}

  defp version_label(%Selected{version: :shipped}), do: "shipped"
  defp version_label(%Selected{version: version}), do: version

  @doc """
  The call's message before launch: `role`'s method for `call`, rendered
  with `assigns`, still carrying the slots `PromptSections` fills.
  """
  @spec message(atom() | module(), atom(), keyword() | map(), Selected.t() | nil) :: String.t()
  def message(role, call, assigns, selected \\ nil) do
    {:ok, module} = role_module(role)
    module.__method__(call, assigns, selected)
  end

  @doc """
  The whole prompt `role`'s `call` sends for `context`, with `assigns`, as a
  launch would compose it: `system/1`, then the message with its runtime
  sections and directives filled in by `PromptSections.build/3`.
  """
  @spec assemble(atom() | module(), atom(), Context.t(), keyword() | map()) :: t()
  def assemble(role, call, %Context{} = context, assigns) do
    method = message(role, call, assigns, context.prompt)
    {message, sent} = PromptSections.build(method, context, call)
    system = system(role, context.prompt)
    [preamble, identity] = system

    %__MODULE__{
      system: system,
      message: message,
      sent: sent,
      layers: [
        {:preamble, :platform, preamble},
        {:identity, :role, identity},
        {:task, :run, Markers.task_of(method) || ""},
        {:method, :role, Markers.strip(method)},
        {:message, :run, message}
      ]
    }
  end

  @doc "Each role of a pipeline that declares prompts, and the module that holds its method."
  @spec roles() :: %{atom() => module()}
  def roles do
    role_modules = Pipelines.role_modules()

    for pipeline <- Pipelines.names(),
        Pipelines.prompt_source(pipeline) != nil,
        role <- Pipelines.table!(pipeline).roles,
        into: %{},
        do: {role, Map.get(role_modules, role)}
  end

  defp role_module(role) when is_atom(role) do
    case Map.fetch(roles(), role) do
      {:ok, module} -> {:ok, module}
      :error -> identity_module(role)
    end
  end

  defp identity_module(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :__identity__, 0),
      do: {:ok, module},
      else: :error
  end

  defp pipeline do
    Axonn.Engine.Pipeline.stages()
    |> Enum.chunk_by(& &1.role)
    |> Enum.map(fn [stage | _] = stages ->
      %{
        "name" => stage.role |> Atom.to_string() |> String.capitalize(),
        "passes" => Enum.map(stages, &to_string(&1.pass))
      }
    end)
  end

  defp lanes, do: Pipelines.call(Pipelines.prompt_source(), :methods, [], [])
end
