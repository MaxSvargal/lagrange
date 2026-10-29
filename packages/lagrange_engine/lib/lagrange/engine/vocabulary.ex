defmodule Lagrange.Engine.Vocabulary do
  @moduledoc """
  A type over Ash's `:atom` whose words the configured pipeline registry
  holds, read when called rather than when the type compiles
  (`engine/FR-475`). `use Lagrange.Engine.Vocabulary, read: :role_values` names
  the registry table. A write is checked: input the registry does not list is
  refused. A read is tolerant: a listed word reads through the registry, so
  before the module that declares it loads, and any other stored atom reads
  as one.
  Storage is `:string`.
  """
  @moduledoc tier: :internal

  defmacro __using__(opts) do
    quote bind_quoted: [read: Keyword.fetch!(opts, :read)] do
      use Ash.Type

      @behaviour Ash.Type.Enum

      @type t :: atom()

      @lagrange_vocabulary read

      defp vocabulary, do: Lagrange.Engine.Pipelines.vocabulary(@lagrange_vocabulary)

      @impl Ash.Type.Enum
      def values, do: vocabulary().values

      @impl Ash.Type.Enum
      def details(value), do: Lagrange.Engine.Vocabulary.details(vocabulary(), value)

      @impl Ash.Type.Enum
      def label(value), do: details(value).label

      @impl Ash.Type.Enum
      def description(value), do: details(value).description

      @impl Ash.Type.Enum
      def match(value), do: Lagrange.Engine.Vocabulary.match(vocabulary(), value)

      @impl Ash.Type.Enum
      def match?(value), do: match(value) != :error

      @impl Ash.Type
      def storage_type(_constraints), do: :string

      @impl Ash.Type
      def acts_as(_constraints), do: :atom

      @impl Ash.Type
      def generator(_constraints), do: StreamData.member_of(values())

      @impl Ash.Type
      def matches_type?(value, _constraints), do: is_atom(value)

      @impl Ash.Type
      def cast_input(nil, _constraints), do: {:ok, nil}
      def cast_input(value, _constraints), do: match(value)

      @impl Ash.Type
      def cast_stored(value, constraints),
        do: Lagrange.Engine.Vocabulary.cast_stored(vocabulary(), value, constraints)

      @impl Ash.Type
      defdelegate dump_to_native(value, constraints), to: Ash.Type.Atom

      @impl Ash.Type
      def cast_atomic(value, constraints) do
        if Ash.Expr.expr?(value) do
          {:atomic, value}
        else
          case cast_input(value, constraints) do
            {:ok, cast} -> {:atomic, cast}
            :error -> {:error, "is not one of #{inspect(values())}"}
          end
        end
      end

      defoverridable label: 1, description: 1
    end
  end

  @doc "The words of `value`; an unlisted stored value is labelled from its name."
  @spec details(map(), term()) :: %{label: String.t() | nil, description: String.t() | nil}
  def details(%{details: details}, value) do
    Map.get_lazy(details, value, fn ->
      %{
        label: value |> to_string() |> String.replace(~r/[^A-Za-z]/, " ") |> String.capitalize(),
        description: nil
      }
    end)
  end

  @doc "`value` as one of the vocabulary's atoms, case folded; `:error` when it lists none."
  @spec match(map(), term()) :: {:ok, atom()} | :error
  def match(%{details: details, strings: strings, folded: folded}, value) do
    cond do
      is_map_key(details, value) -> {:ok, value}
      is_binary(value) and is_map_key(strings, value) -> {:ok, Map.fetch!(strings, value)}
      true -> fold(folded, value)
    end
  end

  @doc "A stored `value`: a listed word by its string, anything else as `Ash.Type.Atom` reads it."
  @spec cast_stored(map(), term(), keyword()) :: {:ok, atom() | nil} | :error
  def cast_stored(%{strings: strings}, value, constraints) do
    case is_binary(value) and Map.fetch(strings, value) do
      {:ok, atom} -> {:ok, atom}
      _unlisted -> Ash.Type.Atom.cast_stored(value, constraints)
    end
  end

  defp fold(folded, value) do
    Map.fetch(folded, value |> to_string() |> String.downcase())
  rescue
    _ -> :error
  end
end
