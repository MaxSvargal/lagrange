defmodule Axonn.Engine.Prompt.Subject do
  @moduledoc """
  The subjects a prompt version is published for, and what each declares
  (`agents/FR-280`):

    * a role (`coder`): its identity, and a method for every call its
      shipped `method.md` has, each held to the variables that call
      declares and the slots it must place;
    * a named method the product declares (`<root>.<method>`,
      `Axonn.Engine.PromptSource.method_subjects/0`): its identity and a
      text for each call it ships;
    * a partial the product ships (`partial.platform.preamble` and the
      ones its named methods are sent, `Axonn.Engine.PromptSource.partials/0`):
      one text, `partial`, and no identity;
    * a fragment, a sentence reader, a capture role or a design tool
      (`fragment.reask`, `reader.size`, `capture.adapter`,
      `tool.render`; `Axonn.Engine.Prompt.Fragment`): its calls, each held
      to the variables it declares, and no identity.

  A version is set on a role or a named method, never on one of its passes
  or calls: every call of a stage reads one version and one identity.
  """

  alias Axonn.Engine.Pipelines
  alias Axonn.Engine.Prompt
  alias Axonn.Engine.Prompt.Fragment

  @typedoc "One call's rules: the variables it may use, the slots it must place."
  @type call :: %{variables: [atom()], slots: [atom()]}

  @typedoc "What a subject's version holds."
  @type declaration :: %{identity?: boolean(), calls: %{String.t() => call()}}

  @doc "The partial subjects."
  @spec partials() :: [String.t()]
  def partials, do: product_partials() |> Map.keys() |> Enum.sort()

  @doc """
  The product's shipped partial `subject`: its variables, text and parsed
  template, or `nil`.
  """
  @spec partial(String.t()) :: %{variables: [atom()], source: String.t(), template: term()} | nil
  def partial(subject), do: Map.get(product_partials(), subject)

  @doc "The first segment of the product's named method subjects, or `nil`."
  @spec method_root() :: String.t() | nil
  def method_root, do: Map.get(method_subjects(), :root)

  @doc "The partials every named method is sent."
  @spec method_partials() :: [String.t()]
  def method_partials, do: Map.get(method_subjects(), :partials, [])

  @doc "Each named method's subject, `<root>.<method>`."
  @spec named_methods() :: [String.t()]
  def named_methods do
    case method_root() do
      nil ->
        []

      root ->
        Enum.map(Pipelines.call(Pipelines.prompt_source(), :methods, [], []), &"#{root}.#{&1}")
    end
  end

  @doc "Whether `subject` sits under the named methods' root."
  @spec named_method?(String.t()) :: boolean()
  def named_method?(subject) when is_binary(subject) do
    case method_root() do
      nil -> false
      root -> String.starts_with?(subject, root <> ".")
    end
  end

  @doc "Every subject a version may be published for."
  @spec all() :: [String.t()]
  def all do
    roles = Prompt.roles() |> Map.keys() |> Enum.map(&Atom.to_string/1) |> Enum.sort()
    roles ++ named_methods() ++ partials() ++ Fragment.subjects()
  end

  @doc """
  The subjects that carry only a prompt: the partials and
  `Axonn.Engine.Prompt.Fragment`'s, less those a profile already knows as
  a capture role or a reader.
  """
  @spec prompt_only() :: [String.t()]
  def prompt_only do
    Enum.reject(
      partials() ++ Fragment.subjects(),
      &String.starts_with?(&1, ["capture.", "reader."])
    )
  end

  @doc """
  What `subject`'s version holds, or why no version is published for it.
  """
  @spec declaration(String.t()) :: {:ok, declaration()} | {:error, String.t()}
  def declaration(subject) when is_binary(subject) do
    case {Fragment.declaration(subject), String.split(subject, ".")} do
      {%{} = calls, _parts} ->
        {:ok,
         %{identity?: false, calls: Map.new(calls, fn {call, vars} -> {call, call(vars, [])} end)}}

      {nil, parts} ->
        declared(subject, parts)
    end
  end

  def declaration(subject), do: {:error, "#{inspect(subject)} is not a prompt subject"}

  defp declared(subject, parts) do
    root = method_root()

    case {parts, partial(subject)} do
      {["partial" | _], %{variables: variables}} ->
        {:ok, %{identity?: false, calls: %{"partial" => call(variables, [])}}}

      {[^root, _method], _none} ->
        if subject in named_methods(),
          do:
            {:ok, %{identity?: true, calls: Map.new(method_calls(subject), &{&1, call([], [])})}},
          else: {:error, "#{inspect(subject)} is not a #{root} method"}

      {[^root], _none} ->
        {:error, "a prompt version is set on a #{root} method, not on every #{root}"}

      {[first | rest], _none} ->
        role(first, rest, subject)
    end
  end

  defp role(root, rest, subject) do
    case Enum.find(Prompt.roles(), fn {role, _module} -> Atom.to_string(role) == root end) do
      {_role, module} when rest == [] ->
        slots = module.__slots__()

        calls =
          Map.new(module.__calls__(), fn {call, variables} ->
            {Atom.to_string(call), call([:runtime | variables], Keyword.fetch!(slots, call))}
          end)

        {:ok, %{identity?: true, calls: calls}}

      {_role, _module} ->
        {:error, "the prompt version is set on the #{root}, not on #{subject}"}

      nil ->
        {:error, "#{inspect(subject)} is not a prompt subject"}
    end
  end

  defp call(variables, slots), do: %{variables: variables, slots: slots}

  @doc """
  The shipped text of `subject`: what a release sends when no version is in
  use, and what a new version starts from. `nil` for one with none.
  """
  @spec shipped(String.t()) :: %{identity: String.t() | nil, methods: map()} | nil
  def shipped(subject) do
    case Enum.find(Prompt.roles(), fn {role, _module} -> Atom.to_string(role) == subject end) do
      {_role, module} ->
        methods =
          Map.new(module.__sources__(), fn {call, text} -> {Atom.to_string(call), text} end)

        %{identity: module.__identity__(), methods: methods}

      nil ->
        shipped_elsewhere(subject)
    end
  end

  defp shipped_elsewhere(subject) do
    case {Fragment.shipped(subject), partial(subject)} do
      {nil, nil} -> Map.get(Map.get(method_subjects(), :shipped, %{}), subject)
      {nil, %{source: source}} -> %{identity: nil, methods: %{"partial" => source}}
      {methods, _partial} -> %{identity: nil, methods: methods}
    end
  end

  defp method_calls(subject) do
    case Map.get(Map.get(method_subjects(), :shipped, %{}), subject) do
      %{methods: methods} -> methods |> Map.keys() |> Enum.sort()
      nil -> ["method"]
    end
  end

  defp method_subjects,
    do: Pipelines.call(Pipelines.prompt_source(), :method_subjects, [], %{})

  defp product_partials, do: Pipelines.call(Pipelines.prompt_source(), :partials, [], %{})
end
