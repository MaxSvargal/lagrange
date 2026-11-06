if Mix.env() == :test do
  defmodule LagrangeWeb.Surface.Test.Generators do
    @moduledoc """
    StreamData asks for the gate kind of `LagrangeWeb.Surface.Test`
    (`verification/FR-030`): every `as`, inputs of each declared type with
    constraints and defaults, choices of one to four options, and actions of
    each effect. An ask `as: :buttons` asks for nothing but its actions.
    """
    @moduledoc tier: :public
    use ExUnitProperties

    alias Lagrange.Engine.Gate.Ask

    @input_types [:integer, :float, :string, :boolean]
    @field_names ~w(copies note tone count title ratio public pages size reason)a
    @action_names ~w(approve skip redo discard retry publish hold back)a
    @styles [:primary, :secondary, :danger]

    @doc "Every input type a gate may declare."
    @spec input_types() :: [atom()]
    def input_types, do: @input_types

    @doc "Every effect shape an action may declare, one sample each."
    @spec effects() :: [term()]
    def effects,
      do: [:resume, :cancel, {:skip_to, :publish}, {:reruns, :draft}, {:reruns, :origin}]

    @doc "An ask over every `as`, with 0-4 inputs, 0-2 choices and 1-4 actions."
    @spec ask() :: StreamData.t(Ask.t())
    def ask do
      gen all(
            as <- member_of(LagrangeWeb.Surface.Test.Gate.presentations()),
            names <- map(list_of(member_of(@field_names), max_length: 6), &Enum.uniq/1),
            input_count <- integer(0..min(4, length(names))),
            inputs <- fields(Enum.take(names, input_count), &input/1),
            choices <- fields(names |> Enum.drop(input_count) |> Enum.take(2), &choice/1),
            actions <-
              map(list_of(member_of(@action_names), min_length: 1, max_length: 4), &Enum.uniq/1),
            actions <- fixed_list(Enum.map(actions, &action(&1, inputs ++ choices))),
            label <- string(:alphanumeric, min_length: 1, max_length: 30)
          ) do
        fields? = as != :buttons

        %Ask{
          gate_id: "generated",
          kind: :generated,
          as: as,
          label: label,
          inputs: if(fields?, do: inputs, else: []),
          choices: if(fields?, do: choices, else: []),
          actions: actions
        }
      end
    end

    defp fields(names, generator), do: fixed_list(Enum.map(names, generator))

    defp input(name) do
      gen all(
            type <- member_of(@input_types),
            {constraints, default} <- constrained(type),
            optional? <- boolean()
          ) do
        %Ask.Input{
          name: name,
          label: words(name),
          type: type,
          constraints: constraints,
          default: default,
          optional?: optional?
        }
      end
    end

    defp constrained(:integer) do
      gen all(
            min <- integer(0..10),
            span <- integer(0..20),
            default <- one_of([constant(nil), integer(min..(min + span))])
          ) do
        {[min: min, max: min + span], default}
      end
    end

    defp constrained(:float) do
      gen all(default <- one_of([constant(nil), float(min: 0.0, max: 1.0)])) do
        {[min: 0, max: 1], default}
      end
    end

    defp constrained(:string) do
      gen all(
            max <- integer(1..400),
            default <- one_of([constant(nil), string(:alphanumeric, max_length: max)])
          ) do
        {[max_length: max], if(default == "", do: nil, else: default)}
      end
    end

    defp constrained(:boolean), do: map(boolean(), &{[], &1})

    defp choice(name) do
      gen all(
            ids <-
              map(
                list_of(string(:alphanumeric, min_length: 1, max_length: 8),
                  min_length: 1,
                  max_length: 4
                ),
                &Enum.uniq/1
              ),
            many? <- boolean(),
            default <- one_of([constant(nil), member_of(ids)])
          ) do
        %Ask.Choice{
          name: name,
          label: words(name),
          many?: many?,
          default: if(many? and default, do: [default], else: default),
          options: for(id <- ids, do: %{id: id, label: id, preview: nil})
        }
      end
    end

    defp action(name, fields) do
      gen all(
            effect <- member_of(effects()),
            style <- member_of(@styles),
            takes? <- boolean()
          ) do
        %Ask.Action{
          name: name,
          label: words(name),
          style: style,
          effect: effect,
          inputs: if(takes?, do: Enum.map(fields, & &1.name), else: [])
        }
      end
    end

    defp words(name), do: name |> to_string() |> String.replace("_", " ") |> String.capitalize()
  end
end
