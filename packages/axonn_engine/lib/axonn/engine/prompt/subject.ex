defmodule Axonn.Engine.Prompt.Subject do
  @moduledoc """
  The subjects a prompt version is published for, and what each declares
  (`agents/FR-280`):

    * a role (`coder`): its identity, and a method for every call its
      shipped `method.md` has, each held to the variables that call
      declares and the slots it must place;
    * a lane method (`lane.<method>`): its identity, its design method,
      `method`, and for a method that researches first its `research` rounds;
    * a partial (`partial.platform.preamble`, `partial.lane.environment`):
      one text, `partial`, and no identity;
    * a fragment, a sentence reader, a capture role or a design tool
      (`fragment.reask`, `reader.size`, `capture.adapter`,
      `tool.render`; `Axonn.Engine.Prompt.Fragment`): its calls, each held
      to the variables it declares, and no identity.

  A version is set on a role or a lane method, never on one of its passes or
  calls: every call of a stage reads one version and one identity.
  """

  alias Axonn.Engine.Prompt
  alias Axonn.Engine.Prompt.Fragment

  @typedoc "One call's rules: the variables it may use, the slots it must place."
  @type call :: %{variables: [atom()], slots: [atom()]}

  @typedoc "What a subject's version holds."
  @type declaration :: %{identity?: boolean(), calls: %{String.t() => call()}}

  @partials %{
    "partial.platform.preamble" => [:pipeline, :lanes],
    "partial.lane.environment" => [:tailwind_cdn]
  }

  @doc "The partial subjects."
  @spec partials() :: [String.t()]
  def partials, do: @partials |> Map.keys() |> Enum.sort()

  @doc "Every subject a version may be published for."
  @spec all() :: [String.t()]
  def all do
    roles = Prompt.roles() |> Map.keys() |> Enum.map(&Atom.to_string/1) |> Enum.sort()
    roles ++ Enum.map(lane_methods(), &"lane.#{&1}") ++ partials() ++ Fragment.subjects()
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
    case parts do
      ["partial" | _] when is_map_key(@partials, subject) ->
        {:ok, %{identity?: false, calls: %{"partial" => call(@partials[subject], [])}}}

      ["lane", method] ->
        if method in lane_methods(),
          do: {:ok, %{identity?: true, calls: Map.new(lane_calls(method), &{&1, call([], [])})}},
          else: {:error, "#{inspect(subject)} is not a lane method"}

      ["lane"] ->
        {:error, "a prompt version is set on a lane method, not on every lane"}

      [root | rest] ->
        role(root, rest, subject)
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

  defp lane_methods,
    do: Axonn.Engine.Pipelines.call(Axonn.Engine.Pipelines.prompt_source(), :methods, [], [])

  @shipped_lanes Application.compile_env(:axonn_engine, [Axonn.Engine.Prompt, :lanes])

  @shipped_partials (if @shipped_lanes do
                       %{
                         "partial.platform.preamble" =>
                           Path.join(__DIR__, "shipped/platform.preamble.md"),
                         "partial.lane.environment" =>
                           Path.join(@shipped_lanes, "_shared/environment.md")
                       }
                     else
                       %{
                         "partial.platform.preamble" =>
                           Path.join(__DIR__, "shipped/platform.preamble.md")
                       }
                     end)

  for {_subject, path} <- @shipped_partials, do: @external_resource(path)

  @shipped (for {subject, path} <- @shipped_partials, into: %{} do
              {subject, %{identity: nil, methods: %{"partial" => File.read!(path)}}}
            end)
           |> Map.merge(
             for path <-
                   if(@shipped_lanes,
                     do: Path.wildcard(Path.join([@shipped_lanes, "*", "method.md"])),
                     else: []
                   ),
                 lane = path |> Path.dirname() |> Path.basename(),
                 into: %{} do
               @external_resource path
               identity = File.read!(Path.join(Path.dirname(path), "identity.md"))
               research = Path.join(Path.dirname(path), "research.md")
               @external_resource research

               methods =
                 if File.exists?(research),
                   do: %{"method" => File.read!(path), "research" => File.read!(research)},
                   else: %{"method" => File.read!(path)}

               {"lane.#{lane}", %{identity: identity, methods: methods}}
             end
           )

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
        case Fragment.shipped(subject) do
          nil -> Map.get(@shipped, subject)
          methods -> %{identity: nil, methods: methods}
        end
    end
  end

  defp lane_calls(method) do
    case Map.get(@shipped, "lane.#{method}") do
      %{methods: methods} -> methods |> Map.keys() |> Enum.sort()
      nil -> ["method"]
    end
  end
end
