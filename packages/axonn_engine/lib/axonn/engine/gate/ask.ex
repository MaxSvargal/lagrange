defmodule Axonn.Engine.Gate.Ask do
  @moduledoc """
  What an open gate asks, read from its declaration with every default and
  option resolved against the run (`agents/FR-455`).
  """

  alias Axonn.Engine.Pipeline.Dsl
  alias Axonn.Engine.Pipelines

  defstruct [
    :gate_id,
    :kind,
    :as,
    :label,
    :render,
    description: "",
    inputs: [],
    choices: [],
    actions: []
  ]

  @type t :: %__MODULE__{}

  defmodule Input do
    @moduledoc "A typed value the gate asks for, its default resolved."
    defstruct [:name, :label, :type, :default, constraints: [], optional?: false]
    @type t :: %__MODULE__{}
  end

  defmodule Choice do
    @moduledoc "A pick among the run's options, each `%{id, label, preview}`."
    defstruct [:name, :label, :default, many?: false, optional?: false, options: []]
    @type t :: %__MODULE__{}
  end

  defmodule Action do
    @moduledoc "A way to answer the gate, with the fields it takes."
    defstruct [:name, :label, style: :secondary, effect: :resume, inputs: []]
    @type t :: %__MODULE__{}
  end

  @doc """
  The Ask of gate `kind` declared by `pipeline` (or the engine), resolved
  against `run`; `nil` when the gate declares no action.
  """
  @spec of(Pipelines.pipeline(), atom(), map()) :: t() | nil
  def of(pipeline, kind, run) do
    case Pipelines.gate_declaration(pipeline, kind) do
      %Dsl.Gate{actions: [_ | _]} = gate -> build(gate, run)
      _no_ask -> nil
    end
  end

  defp build(gate, run) do
    inputs = Enum.map(gate.inputs, &input(&1, run))
    choices = Enum.map(gate.choices, &choice(&1, run))
    fields = Enum.map(gate.inputs ++ gate.choices, & &1.name)

    %__MODULE__{
      kind: gate.name,
      as: gate.as,
      label: gate.label,
      description: gate.description,
      render: gate.render,
      inputs: inputs,
      choices: choices,
      actions: Enum.map(gate.actions, &action(&1, fields))
    }
  end

  defp input(%Dsl.Gate.Input{} = input, run) do
    %Input{
      name: input.name,
      label: input.label || words(input.name),
      type: input.type,
      constraints: input.constraints,
      default: resolve(input.default, run),
      optional?: input.optional?
    }
  end

  defp choice(%Dsl.Gate.Choice{} = choice, run) do
    options = Enum.map(resolve(choice.from, run) || [], &option/1)

    default =
      case choice.default do
        :all -> Enum.map(options, & &1.id)
        other -> resolve(other, run)
      end

    %Choice{
      name: choice.name,
      label: choice.label || words(choice.name),
      many?: choice.many?,
      optional?: choice.optional?,
      default: default,
      options: options
    }
  end

  defp action(%Dsl.Gate.Action{} = action, fields) do
    %Action{
      name: action.name,
      label: action.label,
      style: action.style,
      effect: action.effect,
      inputs: if(action.inputs == :all, do: fields, else: action.inputs)
    }
  end

  defp option(option) do
    %{
      id: to_string(field(option, :id)),
      label: field(option, :label) || to_string(field(option, :id)),
      preview: field(option, :preview)
    }
  end

  defp field(map, key), do: Map.get(map, key, Map.get(map, Atom.to_string(key)))

  @doc "A declared `{module, function}` called with the run, or the value itself."
  @spec resolve(term(), map()) :: term()
  def resolve({module, function}, run) when is_atom(module) and is_atom(function),
    do: apply(module, function, [run])

  def resolve(value, _run), do: value

  defp words(name), do: name |> to_string() |> String.replace("_", " ") |> String.capitalize()
end
