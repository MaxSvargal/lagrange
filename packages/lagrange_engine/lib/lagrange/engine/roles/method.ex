defmodule Lagrange.Engine.Roles.Method do
  @moduledoc """
  A role's prompt text, beside its module and compiled into it.

  The prose a model is sent is Markdown, in a file an author can read end to
  end, read by `File.read!/1` at compile time under `@external_resource`, so
  editing it recompiles the module.

  ⚠️ Never a runtime read: a release ships `ebin` and no sources, so it would
  find nothing, only in production.

  ## What a `method.md` looks like

  One file per role at `roles/<role>/method.md`, cut into named passes by a
  delimiter comment. Markdown renders the comment as nothing, so the file still
  reads as one document:

      <!-- prompt: plan -->
      You are the Planner ...

      <!-- prompt: execute -->
      ...

  Each pass is Liquid (`Lagrange.Engine.Prompt.Template`), parsed when the role
  compiles, so a value the prompt needs is `{{ objective }}`. The role
  declares each call's variables (`variables:`), and a template that uses one
  it did not declare fails the build, naming it (`agents/FR-279/S2`). Each
  call becomes `defp <name>_prompt(assigns)`, rendered strictly. Each call
  places its slots exactly once: the `{% task %}` block, `{{ runtime }}` and
  `{{ contract }}` (`default_slots/0`), or what the role names for it.

  The role's identity ("You are the Coder.") is `roles/<role>/identity.md`,
  sent in the system prompt with the platform preamble, never in a call's
  message (`Lagrange.Engine.Prompt`).
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Prompt.Template

  @delimiter ~r/^<!--\s*prompt:\s*([a-z_]+)\s*-->\s*$/m

  @doc """
  Reads a `method.md` and returns its passes as `{name, source}`, in file order.

  Raises when the file declares no pass: a method whose delimiter was mistyped
  would otherwise compile to a module with no prompt in it, and the run that
  discovered it would be the first one in production.
  """
  @spec passes(Path.t()) :: [{atom(), String.t()}]
  def passes(path) do
    text = File.read!(path)

    case Regex.split(@delimiter, text, include_captures: true, trim: true) do
      [_preamble | _] = parts -> cut(parts, path)
      [] -> raise ArgumentError, "#{path} declares no `<!-- prompt: name -->` pass"
    end
  end

  defp cut(parts, path) do
    passes =
      parts
      |> Enum.chunk_every(2)
      |> Enum.flat_map(fn
        [marker, body] ->
          case Regex.run(@delimiter, marker) do
            # ⚠️ Trimmed to exactly one trailing newline, which is what the
            # heredocs these replace produced. The blank line before the next
            # delimiter is the file's punctuation, not the prompt's.
            [_whole, name] -> [{String.to_atom(name), String.trim(body) <> "\n"}]
            nil -> []
          end

        [_trailing] ->
          []
      end)

    if passes == [] do
      raise ArgumentError, "#{path} declares no `<!-- prompt: name -->` pass"
    end

    passes
  end

  @doc """
  The instruction digest of every pass of a `method.md`, keyed by pass.

  Each pass digests its own section only, so editing one pass's wording moves
  that pass's digest and no other (`agents/FR-290`).
  """
  @spec digests(Path.t()) :: %{atom() => String.t()}
  def digests(path) do
    Map.new(passes(path), fn {pass, source} ->
      {pass, Lagrange.Engine.Digest.canonical(source)}
    end)
  end

  @doc """
  The instruction digest of `role`'s `pass` on the shipped text: layers 1
  to 3 as templates (`Lagrange.Engine.Prompt.digest/3`), or `nil` for a role
  or pass with no method text.
  """
  @spec digest(atom(), atom()) :: String.t() | nil
  def digest(role, pass) when is_atom(role) and is_atom(pass),
    do: Lagrange.Engine.Prompt.digest(role, pass)

  @doc """
  The slots a call must place exactly once unless the role says otherwise:
  the task block, the runtime sections and the output contract
  (`agents/FR-279`, layers 4, 6 and 7).
  """
  @spec default_slots() :: [atom()]
  def default_slots, do: [:task, :runtime, :contract]

  @doc """
  Parses every pass of the `method.md` at `path` and holds each to the
  variables `declared` names for it, and to the slots `slots` requires of it
  (`default_slots/0` for a call `slots` does not name). Raises
  `CompileError` naming the call and the variable that is not declared, a
  slot not placed exactly once, or a call that declares nothing.

  `runtime` is declared for every call: it is where the launch's sections
  go, and only the launch knows them.
  """
  @spec compile!(Path.t(), keyword([atom()]), keyword([atom()])) :: %{atom() => Template.t()}
  def compile!(path, declared, slots \\ []) do
    Map.new(passes(path), fn {call, source} ->
      variables =
        case Keyword.fetch(declared, call) do
          {:ok, variables} -> [:runtime | names(variables)]
          :error -> compile_error!(path, "the call `#{call}` declares no variables")
        end

      template = Template.parse!(source, "#{path} (#{call})")

      case check(template, variables, Keyword.get(slots, call, default_slots())) do
        :ok -> {call, template}
        {:error, description} -> compile_error!(path, "the call `#{call}` #{description}")
      end
    end)
  end

  @doc """
  Holds `template` to the `variables` its call declares and the `slots` it
  must place exactly once. Answers `{:error, description}`, the description
  completing "the call `x` ...", for the first rule it breaks.

  The same check a shipped method passes at compile time and a registry
  version passes at publish (`agents/FR-280`).
  """
  @spec check(Template.t(), [atom() | String.t()], [atom()]) :: :ok | {:error, String.t()}
  def check(template, variables, slots) do
    with [] <- Template.undeclared(template, variables),
         [] <- misplaced(template, slots) do
      :ok
    else
      [{_slot, _count} | _] = misplaced ->
        {:error, Enum.map_join(misplaced, "; ", &describe_slot/1)}

      undeclared ->
        {:error, "uses #{Enum.map_join(undeclared, ", ", &"`#{&1}`")}, which it does not declare"}
    end
  end

  @doc false
  @spec names([atom() | {atom(), Lagrange.Engine.Prompt.DataClass.source()}]) :: [atom()]
  def names(variables), do: Enum.map(variables, &name/1)

  defp name({name, _source}), do: name
  defp name(name), do: name

  @doc false
  @spec sources([atom() | {atom(), Lagrange.Engine.Prompt.DataClass.source()}]) :: %{
          String.t() => Lagrange.Engine.Prompt.DataClass.source()
        }
  def sources(variables),
    do: for({name, source} <- variables, into: %{}, do: {Atom.to_string(name), source})

  @doc false
  @spec render!(Template.t(), map(), map(), [atom()], String.t()) :: String.t()
  def render!(template, assigns, sources, sends, origin) do
    case Lagrange.Engine.Prompt.DataClass.unsent(template, sources, sends) do
      [] ->
        Template.render!(template, assigns, origin)

      unsent ->
        raise ArgumentError,
              "#{origin} did not render: " <>
                Enum.map_join(unsent, "; ", fn {path, class} ->
                  "`#{path}` is #{inspect(class)} data, which the call does not send"
                end)
    end
  end

  defp misplaced(template, slots) do
    for slot <- slots,
        (count = Template.placements(template, slot)) != 1,
        do: {slot, count}
  end

  defp describe_slot({:task, 0}), do: "has no `{% task %}` block"
  defp describe_slot({slot, 0}), do: "has no `{{ #{slot} }}` slot"
  defp describe_slot({:task, n}), do: "places the `{% task %}` block #{n} times, not once"
  defp describe_slot({slot, n}), do: "places `{{ #{slot} }}` #{n} times, not once"

  defp compile_error!(path, description),
    do: raise(CompileError, file: path, line: 1, description: description)

  @doc """
  Compiles `roles/<dir>/method.md` into one private function per pass, and
  `roles/<dir>/identity.md` into the role's identity (layer 2).

  `use Lagrange.Engine.Roles.Method, dir: "planner", variables: [plan: [...]]`
  names each after its pass with a `_prompt` suffix, each taking the stage's
  context, whose `prompt` is the version the stage runs (`agents/FR-280`),
  and the assigns its prose reads, as a keyword list. `slots:` names a call's required slots
  when they are not `default_slots/0`: a re-ask places only `prompt`.
  `sends:` names the data classes a call sends, `[]` for a call it does not
  name (`model-access/FR-064`).

  The text a call renders still carries the task and runtime markers
  (`Lagrange.Engine.Prompt.Markers`); `Lagrange.Engine.Roles.PromptSections`
  fills them at launch.
  """
  defmacro __using__(opts) do
    dir = Keyword.fetch!(opts, :dir)
    variables = Keyword.fetch!(opts, :variables)
    slots = Keyword.get(opts, :slots, [])
    sends = Keyword.get(opts, :sends, [])

    quote bind_quoted: [dir: dir, variables: variables, slots: slots, sends: sends] do
      @method_path Path.join([__DIR__, dir, "method.md"])
      @external_resource @method_path
      @identity_path Path.join([__DIR__, dir, "identity.md"])
      @external_resource @identity_path

      @method_templates Lagrange.Engine.Roles.Method.compile!(@method_path, variables, slots)
      @method_identity File.read!(@identity_path)
      @method_calls for {call, _source} <- Lagrange.Engine.Roles.Method.passes(@method_path),
                        do:
                          {call,
                           Lagrange.Engine.Roles.Method.names(Keyword.fetch!(variables, call))}
      @method_sources_by_call for {call, _names} <- @method_calls,
                                  into: %{},
                                  do:
                                    {call,
                                     Lagrange.Engine.Roles.Method.sources(
                                       Keyword.fetch!(variables, call)
                                     )}
      @method_sends for {call, _names} <- @method_calls,
                        into: %{},
                        do: {call, Keyword.get(sends, call, [])}
      @method_slots for {call, _variables} <- @method_calls,
                        do:
                          {call,
                           Keyword.get(slots, call, Lagrange.Engine.Roles.Method.default_slots())}

      @doc false
      @spec __method__(atom(), keyword() | map(), Lagrange.Engine.Prompt.Selected.t() | nil) ::
              String.t()
      def __method__(call, assigns, selected \\ nil) do
        Lagrange.Engine.Roles.Method.render!(
          Lagrange.Engine.Prompt.template(selected, call) || Map.fetch!(@method_templates, call),
          Map.put(Map.new(assigns), :runtime, Lagrange.Engine.Prompt.Markers.runtime()),
          Map.fetch!(@method_sources_by_call, call),
          Map.fetch!(@method_sends, call),
          "#{inspect(__MODULE__)} #{call}"
        )
      end

      @doc false
      @spec __sends__(atom()) :: [atom()]
      def __sends__(call), do: Map.get(@method_sends, call, [])

      @doc false
      @spec __calls__() :: keyword([atom()])
      def __calls__, do: @method_calls

      @method_sources Map.new(Lagrange.Engine.Roles.Method.passes(@method_path))

      @doc false
      @spec __sources__() :: %{atom() => String.t()}
      def __sources__, do: @method_sources

      @doc false
      @spec __slots__() :: keyword([atom()])
      def __slots__, do: @method_slots

      @doc false
      @spec __identity__() :: String.t()
      def __identity__, do: @method_identity

      for {call, _template} <- @method_templates do
        defp unquote(:"#{call}_prompt")(context, assigns),
          do: __method__(unquote(call), assigns, context.prompt)
      end

      @method_digests Lagrange.Engine.Roles.Method.digests(@method_path)

      @doc false
      # The instruction digest of one pass, fixed at compile time
      # (`Lagrange.Engine.Roles.Method.digest/2`).
      @spec __method_digest__(atom()) :: String.t() | nil
      def __method_digest__(pass), do: Map.get(@method_digests, pass)
    end
  end
end
