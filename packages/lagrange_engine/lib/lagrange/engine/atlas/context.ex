defmodule Lagrange.Engine.Atlas.Context do
  @moduledoc """
  What a recorded stage's model saw, layer by layer (`admin-console/FR-026`): the prompt rebuilt by the assembly a launch uses from the
  stage's input and the prompt version its manifest names, each layer with
  its source and an estimated share of the stage's input tokens, and
  whether the instruction layers still digest to what the manifest recorded.
  """

  alias Lagrange.Engine.Prompt
  alias Lagrange.Engine.Prompt.Boundary
  alias Lagrange.Engine.Prompt.Markers
  alias Lagrange.Engine.Prompt.Preview
  alias Lagrange.Engine.Prompt.Selected
  alias Lagrange.Engine.Roles.Context, as: RoleContext
  alias Lagrange.Engine.Roles.PromptSections

  defstruct [
    :stage,
    :tenant_id,
    :call,
    :version,
    :layers,
    :recorded_digest,
    :rebuilt_digest,
    :changed?,
    :input_tokens,
    calls: []
  ]

  @type layer :: %{
          name: String.t(),
          source: String.t(),
          owner: :platform | :role | :run | :person,
          text: String.t(),
          held?: boolean(),
          share: non_neg_integer()
        }

  @type t :: %__MODULE__{
          stage: map(),
          tenant_id: Ash.UUID.t() | nil,
          call: atom(),
          version: String.t(),
          layers: [layer()],
          recorded_digest: String.t() | nil,
          rebuilt_digest: String.t() | nil,
          changed?: boolean(),
          input_tokens: non_neg_integer() | nil,
          calls: [String.t()]
        }

  @labels %{plan_steps: "plan", verification_failures: "failures", prior_files: "prior files"}

  @doc """
  The context of stage `stage_id` for `call` (default: the last call its
  manifest records), read with `opts` (`actor:`), so an operator who may
  not read the stage's tenant gets `{:error, :not_readable}`.
  """
  @spec view(Ash.UUID.t(), String.t() | nil, keyword()) ::
          {:ok, t()} | {:error, :not_readable | :no_role}
  def view(stage_id, call, opts) do
    with {:ok, context} <- Preview.stage_context(stage_id, opts) do
      account = Map.get(Lagrange.Engine.Invocations.account([stage_id], opts), stage_id, %{})
      {:ok, layers(context, call, account[:input_tokens])}
    end
  end

  @doc """
  The layers of `context`'s stage for `call`, rebuilt and checked, their
  shares scaled to the stage's `input_tokens` when it reported them.
  """
  @spec layers(RoleContext.t(), String.t() | nil, non_neg_integer() | nil) :: t()
  def layers(%RoleContext{stage: stage} = context, call \\ nil, input_tokens \\ nil) do
    manifest = stage.manifest || %{}
    call = pick(manifest, call)
    entry = Map.get(manifest, call, %{})
    selected = selected(stage.role, entry["prompt"], context)
    call_atom = String.to_existing_atom(call)
    layers = shares(build(stage.role, call_atom, selected, context), input_tokens)
    recorded = entry["instruction_digest"]
    rebuilt = Prompt.digest(stage.role, call_atom, selected)

    %__MODULE__{
      stage: stage,
      tenant_id: context.run.tenant_id,
      call: call_atom,
      version: label(selected),
      layers: layers,
      recorded_digest: recorded,
      rebuilt_digest: rebuilt,
      changed?: changed?(recorded, rebuilt),
      input_tokens: input_tokens,
      calls: manifest |> Map.keys() |> Enum.sort()
    }
  end

  @doc false
  @spec changed?(String.t() | nil, String.t() | nil) :: boolean()
  def changed?(nil, _rebuilt), do: false
  def changed?(recorded, rebuilt), do: recorded != rebuilt

  defp pick(manifest, call) when is_binary(call) and call != "" do
    if Map.has_key?(manifest, call), do: call, else: pick(manifest, nil)
  end

  defp pick(manifest, _call) do
    Enum.find(~w(repair execute plan), &Map.has_key?(manifest, &1)) || "plan"
  end

  defp selected(role, version, %RoleContext{prompt: current}) do
    subject = Atom.to_string(role)

    base =
      case version do
        version when is_integer(version) ->
          case Preview.source(subject, version) do
            {:ok, selected} -> selected
            {:error, _unreadable} -> %Selected{subject: subject}
          end

        _shipped ->
          %Selected{subject: subject}
      end

    case current do
      %Selected{partials: partials} -> %{base | partials: partials}
      nil -> base
    end
  end

  defp label(%Selected{version: :shipped}), do: "shipped"
  defp label(%Selected{version: version}), do: "v#{version}"

  defp build(role, call, %Selected{} = selected, %RoleContext{} = context) do
    module = Map.fetch!(Prompt.roles(), role)
    declared = Keyword.get(module.__calls__(), call, [])
    assigns = Map.new(assigns(module, call, declared, context))
    [preamble, identity] = Prompt.system(role, selected)
    method = Prompt.message(role, call, Map.to_list(assigns), selected)
    task = Markers.task_of(method) || ""
    version = label(selected)

    [
      layer("preamble", preamble_source(selected), :platform, preamble),
      layer("identity", version, :role, identity),
      layer("method", version, :role, method_source(module, call, selected)),
      layer("instruction", "person", :person, task, held?(context, call, "task", task))
    ] ++
      inputs(assigns, declared) ++
      sections(context, call) ++
      [
        layer("contract", "shipped", :platform, contract(assigns)),
        layer("directives", "person", :person, directives(context))
      ]
  end

  defp assigns(module, call, declared, context) do
    named = Enum.map(declared, &{&1, ""})

    if function_exported?(module, :preview_assigns, 2),
      do: module.preview_assigns(call, context) || named,
      else: named
  end

  defp preamble_source(%Selected{partials: %{"partial.platform.preamble" => partial}}),
    do: label(partial)

  defp preamble_source(_shipped), do: "shipped"

  defp method_source(module, call, %Selected{loaded: %{sources: sources}}),
    do: Map.get(sources, to_string(call)) || Map.fetch!(module.__sources__(), call)

  defp method_source(module, call, _shipped), do: Map.fetch!(module.__sources__(), call)

  defp inputs(assigns, declared) do
    for name <- declared,
        name not in [:objective, :constraints, :contract],
        text = show(Map.get(assigns, name)),
        String.trim(text) != "",
        do:
          layer(
            Map.get(@labels, name, name |> to_string() |> String.replace("_", " ")),
            "run",
            :run,
            text
          )
  end

  defp sections(context, call) do
    for {name, text} <- PromptSections.sections(context) do
      layer(
        String.replace(name, "_", " "),
        "run",
        :run,
        String.trim(text),
        held?(context, call, name, text)
      )
    end
  end

  defp held?(context, :execute, name, text), do: PromptSections.held?(context, name, text)
  defp held?(_context, _call, _name, _text), do: false

  defp contract(assigns),
    do:
      String.trim(Boundary.statement()) <>
        "\n\n" <> String.trim(show(Map.get(assigns, :contract, "")))

  defp directives(context), do: "" |> PromptSections.with_directives(context) |> String.trim()

  defp show(value) when is_binary(value), do: value
  defp show(nil), do: ""
  defp show(value), do: inspect(value)

  defp layer(name, source, owner, text, held? \\ false) do
    %{name: name, source: source, owner: owner, text: text, held?: held?, share: 0}
  end

  defp shares(layers, input_tokens) do
    sizes = Enum.map(layers, &byte_size(&1.text))
    total = Enum.sum(sizes)

    budget =
      if is_integer(input_tokens) and input_tokens > 0, do: input_tokens, else: div(total + 3, 4)

    Enum.zip_with(layers, sizes, fn layer, size ->
      %{layer | share: if(total == 0, do: 0, else: round(size * budget / total))}
    end)
  end
end
