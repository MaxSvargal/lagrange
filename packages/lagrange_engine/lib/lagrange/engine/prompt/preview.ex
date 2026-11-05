defmodule Lagrange.Engine.Prompt.Preview do
  @moduledoc """
  A role's call as a version of its prompt would send it, layer by layer
  (`admin-console/FR-029`): the admin's prompt page and
  a product's render task print the same thing.

  The source is the shipped text, a published version, or a draft that is
  not saved anywhere. Against a recorded stage the run's slots hold what
  that stage was sent: its objective, its plan, its directives. Without
  one, or for a role that cannot rebuild its assigns, each slot shows its
  variable's name, so the method still reads; the reply's keys, which are
  the role's and not the run's, show either way.

  Layers 1 to 3 are what a version edits; 4 to 8 are filled by the run and
  the platform, and are shown locked with their owner. The boundary note
  a confined launch ends with (`Lagrange.Engine.Prompt.Boundary`) and
  the reply's keys are platform text no version changes (`agents/FR-294`).
  Token counts are an estimate, four characters to a token. A version
  tuned for another tier than the subject resolves to carries a warning
  (`agents/FR-294/S3`).
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Prompt
  alias Lagrange.Engine.Prompt.Boundary
  alias Lagrange.Engine.Prompt.Markers
  alias Lagrange.Engine.Prompt.Selected
  alias Lagrange.Engine.Prompt.Versions
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.OutputContract
  alias Lagrange.Engine.Roles.PromptSections
  alias Lagrange.Engine.Stage

  defstruct [
    :subject,
    :call,
    :layers,
    :system,
    :message,
    :tokens,
    stage_id: nil,
    tier_warning: nil
  ]

  @typedoc "One layer: its name, owner, whether a version may edit it, and its text."
  @type layer :: %{
          name: atom(),
          owner: :platform | :role | :run | :person,
          locked?: boolean(),
          text: String.t(),
          tokens: non_neg_integer()
        }

  @type t :: %__MODULE__{
          subject: String.t(),
          call: atom(),
          layers: [layer()],
          system: [String.t()],
          message: String.t(),
          tokens: non_neg_integer(),
          stage_id: Ash.UUID.t() | nil,
          tier_warning: String.t() | nil
        }

  @doc """
  The version a preview renders: `:shipped`, a published version's number,
  or a draft, a map holding `identity` and `methods` by call name.
  """
  @spec source(String.t(), :shipped | pos_integer() | map()) ::
          {:ok, Selected.t()} | {:error, String.t()}
  def source(subject, :shipped), do: {:ok, %Selected{subject: subject}}

  def source(subject, version) when is_integer(version) do
    with {:ok, loaded} <- Versions.fetch(subject, version) do
      {:ok, %Selected{subject: subject, version: version, loaded: loaded}}
    end
  end

  def source(subject, %{} = draft) do
    draft = Map.new(draft, fn {key, value} -> {to_atom(key), value} end)

    with {:ok, loaded} <- Versions.parse(Map.put(draft, :subject, subject)) do
      {:ok, %Selected{subject: subject, version: :draft, loaded: loaded}}
    end
  end

  defp to_atom(key) when is_atom(key), do: key
  defp to_atom(key) when is_binary(key), do: String.to_existing_atom(key)

  @doc """
  The context of the recorded stage `stage_id`, read with `opts` (the
  admin passes `actor: operator`), so a reader who may not see the tenant
  gets `{:error, :not_readable}` and the person's words stay hidden.
  """
  @spec stage_context(Ash.UUID.t(), keyword()) ::
          {:ok, Context.t()} | {:error, :not_readable | :no_role}
  def stage_context(stage_id, opts) do
    with {:ok, %Stage{} = stage} <- read(Stage, stage_id, opts),
         {:ok, %Run{} = run} <- read(Run, stage.run_id, opts),
         {:ok, module} <- Map.fetch(Prompt.roles(), Lagrange.Engine.Role.current(stage.role)),
         {:ok, context} <- Context.new(run, stage, module) do
      {:ok, context}
    else
      :error -> {:error, :no_role}
      _unreadable -> {:error, :not_readable}
    end
  end

  defp read(resource, id, opts) do
    Ash.get(resource, id, opts)
  rescue
    _invalid -> {:error, :not_readable}
  end

  @doc """
  `role`'s `call` as `selected` sends it, against `context` (a recorded
  stage's, from `stage_context/2`) or, with `nil`, with each slot named.
  The stage's own partials stand: only the subject's version is swapped.
  """
  @spec render(atom(), atom(), Selected.t(), Context.t() | nil) :: t()
  def render(role, call, %Selected{} = selected, context) do
    module = Map.fetch!(Prompt.roles(), role)
    selected = with_partials(selected, context)
    declared = Keyword.fetch!(module.__calls__(), call)
    assigns = assigns(module, call, declared, context)
    [preamble, identity] = Prompt.system(role, selected)
    method = Prompt.message(role, call, assigns, selected)

    layers = [
      layer(:preamble, :platform, false, preamble),
      layer(:identity, :role, false, identity),
      layer(:method, :role, false, method_source(module, call, selected)),
      layer(:task, :run, true, Markers.task_of(method) || ""),
      layer(:inputs, :run, true, inputs(assigns, declared)),
      layer(:runtime, :run, true, runtime(context, call)),
      layer(:contract, :platform, true, contract(assigns)),
      layer(:directives, :person, true, directives(context))
    ]

    %__MODULE__{
      subject: selected.subject,
      call: call,
      layers: layers,
      system: [preamble, identity],
      message: message(method, context, call),
      tokens: layers |> Enum.map(& &1.tokens) |> Enum.sum(),
      stage_id: context && context.stage.id,
      tier_warning: Prompt.tier_warning(tuned_for(selected), tier(selected.subject, context))
    }
  end

  defp tuned_for(%Selected{loaded: %{tuned_for: tuned_for}}), do: tuned_for
  defp tuned_for(_shipped), do: nil

  defp tier(subject, context) do
    profiles =
      case context do
        %Context{profiles: %Profiles.Context{} = profiles} -> profiles
        _none -> Loader.context(nil, nil)
      end

    Profiles.resolve(subject, profiles).tier
  end

  @doc "An estimate of `text`'s tokens: four characters to one."
  @spec tokens(String.t()) :: non_neg_integer()
  def tokens(text), do: div(String.length(text) + 3, 4)

  @doc """
  The lines of `old` and `new` as `{:eq | :del | :ins, line}`, in order.
  """
  @spec diff(String.t(), String.t()) :: [{:eq | :del | :ins, String.t()}]
  def diff(old, new) do
    old
    |> String.split("\n")
    |> List.myers_difference(String.split(new, "\n"))
    |> Enum.flat_map(fn {op, lines} -> Enum.map(lines, &{op, &1}) end)
  end

  defp with_partials(selected, %Context{prompt: %Selected{partials: partials}}),
    do: %{selected | partials: partials}

  defp with_partials(selected, _context), do: selected

  defp assigns(module, call, declared, %Context{} = context) do
    if function_exported?(module, :preview_assigns, 2),
      do: module.preview_assigns(call, context) || named(declared, module, call),
      else: named(declared, module, call)
  end

  defp assigns(module, call, declared, nil), do: named(declared, module, call)

  defp named(declared, module, call) do
    declared
    |> named()
    |> Enum.map(fn
      {:contract, placeholder} -> {:contract, reply_form(module, call) || placeholder}
      assign -> assign
    end)
  end

  defp named(declared), do: Enum.map(declared, &{&1, "«#{&1}»"})

  defp reply_form(module, call) do
    with true <- function_exported?(module, :contracts, 0),
         {:ok, contract} <- Map.fetch(module.contracts(), call) do
      OutputContract.form(contract, nil, nil, reply(module)) <> reply_keys(contract)
    else
      _none -> nil
    end
  end

  defp reply_keys(%{keys: [_ | _] = keys}) do
    lines =
      Enum.map_join(keys, "\n", fn key ->
        ~s(  "#{key.name}"#{if Map.get(key, :required, true) == false, do: " (optional)"})
      end)

    "\n\nReply keys the harness enforces:\n" <> lines
  end

  defp reply_keys(_contract), do: ""

  defp reply(module) do
    if function_exported?(module, :role, 0),
      do: Lagrange.Engine.Pipeline.reply(module.role()),
      else: :text
  end

  defp method_source(module, call, selected) do
    case selected do
      %Selected{loaded: %{sources: sources}} -> Map.get(sources, to_string(call))
      _shipped -> nil
    end || Map.fetch!(module.__sources__(), call)
  end

  defp inputs(assigns, declared) do
    assigns = Map.new(assigns)

    declared
    |> Enum.reject(&(&1 in [:objective, :constraints, :contract]))
    |> Enum.map_join("\n\n", fn name -> "#{name}:\n#{show(Map.get(assigns, name))}" end)
  end

  defp show(value) when is_binary(value), do: value
  defp show(value), do: inspect(value)

  defp runtime(nil, _call), do: "«runtime»"

  defp runtime(%Context{} = context, call) do
    {text, _sent} = PromptSections.build(Markers.runtime(), without_directives(context), call)
    String.trim(text)
  end

  defp directives(nil), do: "«directives»"

  defp directives(%Context{} = context),
    do: "" |> PromptSections.with_directives(context) |> String.trim()

  defp without_directives(%Context{stage: %{input: %{} = input} = stage} = context),
    do: %{context | stage: %{stage | input: Map.delete(input, "directives")}}

  defp without_directives(context), do: context

  defp contract(assigns) do
    keys = assigns |> Map.new() |> Map.get(:contract, "")
    String.trim(Boundary.statement()) <> "\n\n" <> String.trim(show(keys))
  end

  defp message(method, nil, _call), do: Markers.strip(method)

  defp message(method, %Context{} = context, call) do
    {message, _sent} = PromptSections.build(method, context, call)
    message
  end

  defp layer(name, owner, locked?, text) do
    %{name: name, owner: owner, locked?: locked?, text: text, tokens: tokens(text)}
  end
end
