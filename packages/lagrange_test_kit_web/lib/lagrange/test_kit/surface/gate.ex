if Mix.env() == :test do
  defmodule LagrangeWeb.Surface.Test.Gate do
    @moduledoc """
    The `:gate_ask` kind of `LagrangeWeb.Surface.Test` (`verification/FR-030`
    to `FR-032`, `studio/FR-404`): every gate a registered pipeline or the
    engine declares, resolved against a sample run, and the four checks over
    what the person sees: `renders`, `fields`, `refusals` and `answers`.
    """

    import Phoenix.LiveViewTest, only: [render_component: 2]

    alias Lagrange.Engine.Gate.Answer
    alias Lagrange.Engine.Gate.Ask
    alias Lagrange.Engine.Gate.InvalidAnswer
    alias Lagrange.Engine.Gates
    alias Lagrange.Engine.Pipeline.Info
    alias Lagrange.Engine.Pipelines
    alias Lagrange.Engine.Run

    @presentations [:modal, :inline, :choice, :buttons]
    @sample_instruction "hello"

    @parks %{
      "Lagrange.Engine.Test.AskPipeline.review" => Lagrange.Engine.Test.AskPipeline,
      "Lagrange.Engine.Test.EchoPipeline.echo_ack" => Lagrange.Engine.Test.EchoPipeline
    }

    @doc false
    @spec label_sources() :: [{String.t(), Ask.t()}]
    def label_sources, do: declarations()

    @doc "Every `as` a gate may declare."
    @spec presentations() :: [atom()]
    def presentations, do: @presentations

    @doc false
    @spec declarations() :: [{String.t(), Ask.t()}]
    def declarations, do: for({key, module, gate} <- gates(), do: {key, ask(module, gate.name)})

    @doc false
    @spec planned() :: [{String.t(), atom()}]
    def planned do
      for {key, _module, gate} <- gates(),
          check <- [:renders, :fields, :refusals, :answers],
          planned?(check, key, gate),
          do: {key, check}
    end

    defp planned?(:refusals, _key, gate),
      do: Enum.any?(gate.inputs, &(breaks(&1) != [])) or gate.choices != []

    defp planned?(:answers, key, _gate), do: Map.has_key?(@parks, key)
    defp planned?(_check, _key, _gate), do: true

    defp gates do
      for module <- Pipelines.declarations(),
          gate <- Info.gates(module),
          gate.actions != [],
          do: {key(module, gate.name), module, gate}
    end

    defp key(module, name), do: "#{inspect(module)}.#{name}"

    defp ask(module, kind), do: %{Ask.of(module, kind, sample_run(module)) | gate_id: "sample"}

    defp sample_run(module) do
      %Run{
        pipeline: Info.pipeline_name(module) || Pipelines.default(),
        instruction: @sample_instruction
      }
    end

    defp lookup({key, %Ask{} = ask}), do: {:ok, key, module_of(key), ask}

    defp lookup(key) when is_binary(key) do
      case Enum.find(gates(), &(elem(&1, 0) == key)) do
        {key, module, gate} -> {:ok, key, module, ask(module, gate.name)}
        nil -> {:error, "#{key} is not a declared gate"}
      end
    end

    defp module_of(key) do
      case Enum.find(gates(), &(elem(&1, 0) == key)) do
        {_key, module, _gate} -> module
        nil -> Lagrange.Engine.Declaration
      end
    end

    @doc "Runs `check` over the declaration `key` (or `{key, ask}`)."
    @spec check(String.t() | {String.t(), Ask.t()}, atom(), keyword()) ::
            :ok | {:error, String.t()}
    def check(declaration, check, opts) do
      with {:ok, key, module, ask} <- lookup(declaration) do
        in_locale(opts[:locale], fn -> run_check(check, key, module, ask, opts) end)
      end
    end

    defp in_locale(nil, fun), do: fun.()

    defp in_locale(locale, fun) do
      gettext = LagrangeWeb.Surface.Test.gettext()
      previous = Gettext.get_locale(gettext)
      Gettext.put_locale(gettext, locale)

      try do
        fun.()
      after
        Gettext.put_locale(gettext, previous)
      end
    end

    defp run_check(:renders, key, _module, ask, opts) do
      html = draw(opts, %{ask: ask})
      as = to_string(ask.as || :inline)

      case attribute(html, "[data-part='gate']", "data-as") do
        [^as] -> :ok
        drawn -> {:error, "#{key}: drew data-as #{inspect(drawn)}, not #{inspect(as)}"}
      end
    end

    defp run_check(:fields, key, _module, ask, opts) do
      html = draw(opts, %{ask: ask})

      verdict(
        missing(key, "input", names(ask.inputs), attribute(html, field_part(), "data-field")) ++
          missing(key, "option", option_ids(ask), attribute(html, option_part(), "data-option")) ++
          actions(key, ask, attribute(html, action_part(), "data-action")) ++
          defaults(key, ask, html)
      )
    end

    defp run_check(:refusals, key, module, ask, opts) do
      locale = opts[:locale] || Gettext.get_locale(LagrangeWeb.Surface.Test.gettext())

      ask
      |> refusal_cases()
      |> Enum.flat_map(&refused(key, module, ask, &1, locale, opts))
      |> verdict()
    end

    defp run_check(:answers, key, _module, ask, opts) do
      ask.actions
      |> Enum.flat_map(&answered(key, &1, opts))
      |> verdict()
    end

    defp run_check(check, key, _module, _ask, _opts),
      do: {:error, "#{key}: #{inspect(check)} is not a gate check"}

    defp verdict([]), do: :ok
    defp verdict(problems), do: {:error, Enum.join(problems, "; ")}

    defp field_part, do: "[data-part='gate-field']"
    defp option_part, do: "[data-part='gate-option']"
    defp action_part, do: "[data-part='gate-action']"

    defp names(fields), do: Enum.map(fields, &to_string(&1.name))

    defp option_ids(ask), do: for(choice <- ask.choices, option <- choice.options, do: option.id)

    defp missing(key, what, declared, drawn) do
      for name <- declared, name not in drawn, do: "#{key}: #{what} #{name} is not drawn"
    end

    defp actions(key, ask, drawn) do
      declared = names(ask.actions)

      cond do
        drawn == declared ->
          []

        declared -- drawn != [] ->
          for name <- declared -- drawn, do: "#{key}: action #{name} is not drawn"

        true ->
          ["#{key}: actions drawn as #{inspect(drawn)}, declared as #{inspect(declared)}"]
      end
    end

    defp defaults(key, ask, html) do
      inputs =
        for input <- ask.inputs,
            drawn = input_value(html, input),
            drawn != expected(input),
            do: "#{key}: input #{input.name} holds #{inspect(drawn)}, not its default"

      choices =
        for choice <- ask.choices,
            picked = checked(html, choice),
            picked != choice.default |> List.wrap() |> Enum.map(&to_string/1) |> Enum.sort(),
            do: "#{key}: choice #{choice.name} picks #{inspect(picked)}, not its default"

      inputs ++ choices
    end

    defp expected(%{type: :boolean, default: default}), do: default in [true, "true"]
    defp expected(%{default: nil}), do: nil
    defp expected(%{default: default}), do: to_string(default)

    defp input_value(html, %{name: name, type: :boolean}) do
      html
      |> LazyHTML.query("#{field_part()}[data-field='#{name}'] input[type='checkbox']")
      |> LazyHTML.attribute("checked")
      |> Kernel.!=([])
    end

    defp input_value(html, %{name: name}) do
      field = LazyHTML.query(html, "#{field_part()}[data-field='#{name}']")

      case field |> LazyHTML.query("input") |> LazyHTML.attribute("value") do
        [value | _] ->
          value

        [] ->
          case field |> LazyHTML.query("textarea") |> LazyHTML.text() |> String.trim() do
            "" -> nil
            text -> text
          end
      end
    end

    defp checked(html, choice) do
      html
      |> LazyHTML.query("[data-field='#{choice.name}'] input[checked]")
      |> LazyHTML.attribute("value")
      |> Enum.sort()
    end

    # --- refusals ------------------------------------------------------------

    defp refusal_cases(ask) do
      inputs = for input <- ask.inputs, bad <- breaks(input), do: {input.name, bad}

      choices =
        for choice <- ask.choices do
          ids = Enum.map(choice.options, & &1.id)
          bad = pick(StreamData.filter(id_generator(), &(&1 not in ids)))
          {choice.name, if(choice.many?, do: [bad], else: bad)}
        end

      inputs ++ choices
    end

    defp breaks(%{type: type, constraints: constraints}) when type in [:integer, :float] do
      cond do
        max = constraints[:max] -> [pick(StreamData.integer((max + 1)..(max + 1000)))]
        min = constraints[:min] -> [pick(StreamData.integer((min - 1000)..(min - 1)))]
        true -> []
      end
    end

    defp breaks(%{type: type, constraints: constraints}) when type in [:string, :ci_string] do
      cond do
        max = constraints[:max_length] ->
          [pick(StreamData.string(:alphanumeric, length: (max + 1)..(max + 40)))]

        (min = constraints[:min_length]) && min > 1 ->
          [pick(StreamData.string(:alphanumeric, length: 1..(min - 1)))]

        true ->
          []
      end
    end

    defp breaks(_input), do: []

    defp id_generator, do: StreamData.string(:alphanumeric, min_length: 1, max_length: 12)

    defp pick(generator), do: generator |> StreamData.resize(30) |> Enum.take(1) |> hd()

    defp refused(key, module, ask, {field, bad}, locale, opts) do
      name = to_string(field)

      action =
        Enum.find(ask.actions, fn action -> name in Enum.map(action.inputs, &to_string/1) end)

      params = ask |> valid_params() |> Map.put(name, bad)

      with %{} <- action || {:none, "#{key}: no action takes #{field}"},
           {:error, %InvalidAnswer{errors: errors} = invalid} <- cast(ask, module, action, params),
           {_field, message} <- List.keyfind(errors, field, 0) || {:none, nil} do
        shown(key, ask, {field, bad}, {refusal(message), message}, locale,
          opts: opts,
          params: stringify(params),
          error: invalid
        )
      else
        {:none, nil} -> ["#{key}: #{inspect(bad)} on #{field} was refused on another field"]
        {:none, problem} -> [problem]
        {:ok, _action, _decision} -> ["#{key}: #{inspect(bad)} on #{field} was accepted"]
      end
    end

    defp refusal(message) do
      {module, function} = LagrangeWeb.Surface.Test.renderer(:refusal)
      apply(module, function, [message])
    end

    defp cast(ask, module, action, params),
      do: Answer.cast(%{id: "sample", kind: ask.kind}, sample_run(module), action.name, params)

    defp shown(key, ask, {field, bad}, {expected, english}, locale, assigns) do
      html = draw(assigns[:opts], %{ask: ask, params: assigns[:params], error: assigns[:error]})
      where = "#{key}: the refusal of #{inspect(bad)} on #{field} (#{locale})"

      message =
        html
        |> LazyHTML.query("[data-part='gate-error'][data-field='#{field}']")
        |> LazyHTML.text()

      cond do
        attribute(html, "[data-part='gate']", "data-as") == [] ->
          ["#{where}: the gate is no longer drawn"]

        message == "" ->
          ["#{where}: no message is drawn beside #{field}"]

        not String.contains?(message, expected) ->
          ["#{where}: drawn as #{inspect(message)}, not #{inspect(expected)}"]

        locale != "en" and expected == english ->
          ["#{where}: #{inspect(english)} has no #{locale} translation"]

        typed?(ask, field) and input_value(html, input(ask, field)) != to_string(bad) ->
          ["#{where}: #{field} no longer holds #{inspect(bad)}"]

        true ->
          []
      end
    end

    defp typed?(ask, field), do: Enum.any?(ask.inputs, &(&1.name == field))
    defp input(ask, field), do: Enum.find(ask.inputs, &(&1.name == field))

    defp valid_params(ask) do
      inputs =
        for input <- ask.inputs, input.default != nil, do: {to_string(input.name), input.default}

      choices =
        for choice <- ask.choices,
            value = choice_value(choice),
            value != nil,
            do: {to_string(choice.name), value}

      Map.new(inputs ++ choices)
    end

    defp choice_value(%{default: default}) when default not in [nil, []], do: default
    defp choice_value(%{options: [first | _], many?: true}), do: [first.id]
    defp choice_value(%{options: [first | _]}), do: first.id
    defp choice_value(_choice), do: nil

    defp stringify(params) do
      Map.new(params, fn
        {key, value} when is_list(value) -> {key, Enum.map(value, &to_string/1)}
        {key, value} -> {key, to_string(value)}
      end)
    end

    # --- answers -------------------------------------------------------------

    @doc false
    @spec press(String.t(), atom(), keyword()) ::
            {:ok, Lagrange.Engine.Test.Report.t()} | {:error, String.t()}
    def press(key, action, opts) do
      with {:ok, _parked, report} <- pressed(key, action, opts), do: {:ok, report}
    end

    defp pressed(key, action, opts) do
      scope = Keyword.fetch!(opts, :scope)

      with {:ok, pipeline} <- parkable(key),
           {:ok, parked} <- park(key, pipeline, scope),
           {:ok, ask} <- Gates.ask(parked.gate.id, scope: scope),
           html = draw(opts, %{ask: ask}),
           {:ok, value} <- button(key, ask, html, action) do
        params = ask |> form_values(html) |> Map.merge(Map.new(Keyword.get(opts, :inputs, %{})))

        case Gates.decide(parked.gate.id, value, params, scope: scope) do
          {:ok, _run} ->
            {:ok, parked, Lagrange.Engine.Test.resume(parked)}

          {:error, reason} ->
            {:error, "#{key}: pressing #{action} was refused: #{inspect(reason)}"}
        end
      end
    end

    defp parkable(key) do
      case Map.fetch(@parks, key) do
        {:ok, pipeline} -> {:ok, pipeline}
        :error -> {:error, "#{key}: the kit cannot park a run at this gate"}
      end
    end

    defp park(key, pipeline, scope) do
      kind = key |> String.split(".") |> List.last()
      parked = Lagrange.Engine.Test.run(pipeline, @sample_instruction, scope: scope)

      case parked.gate do
        %{kind: gate_kind} ->
          if to_string(gate_kind) == kind,
            do: {:ok, parked},
            else: {:error, "#{key}: the run parked at #{gate_kind}"}

        nil ->
          {:error, "#{key}: the run did not park (#{parked.run.state})"}
      end
    end

    defp button(key, ask, html, action) do
      index = Enum.find_index(ask.actions, &(&1.name == action))
      values = attribute(html, action_part(), "value")

      cond do
        is_nil(index) ->
          {:error, "#{key}: #{action} is not a declared action"}

        length(values) != length(ask.actions) ->
          {:error, "#{key}: #{action}'s button is not drawn"}

        true ->
          {:ok, Enum.at(values, index)}
      end
    end

    defp form_values(ask, html) do
      drawn =
        html
        |> LazyHTML.query("form input")
        |> Enum.filter(&field_value?/1)
        |> Enum.reduce(%{}, fn node, values ->
          name = node |> LazyHTML.attribute("name") |> List.first()
          value = node |> LazyHTML.attribute("value") |> List.first("")

          cond do
            name in [nil, "gate_id"] ->
              values

            String.ends_with?(name, "[]") ->
              Map.update(values, String.trim_trailing(name, "[]"), [value], &(&1 ++ [value]))

            true ->
              Map.put(values, name, value)
          end
        end)

      picks =
        for choice <- ask.choices,
            value = choice_value(choice),
            value != nil,
            do: {to_string(choice.name), value}

      Map.merge(Map.new(picks), drawn)
    end

    defp field_value?(node) do
      case LazyHTML.attribute(node, "type") do
        [type] when type in ["radio", "checkbox"] -> LazyHTML.attribute(node, "checked") != []
        _text -> true
      end
    end

    defp answered(key, action, opts) do
      case pressed(key, action.name, opts) do
        {:error, problem} ->
          [problem]

        {:ok, parked, report} ->
          decided = Enum.find(report.gates, &(&1.id == parked.gate.id))
          drawn = decided && decided.decision["action"]

          if drawn == to_string(action.name),
            do: followed(key, action, parked, report),
            else: ["#{key}: the #{action.name} button decided the gate as #{inspect(drawn)}"]
      end
    end

    defp followed(key, action, parked, report) do
      before = MapSet.new(parked.stages, & &1.id)
      new = for stage <- report.stages, stage.id not in before, do: stage.role
      origin = Enum.find_value(parked.stages, &(&1.id == parked.gate.stage_id && &1.role))

      if effect_held?(action.effect, origin, new, report.run.state),
        do: [],
        else: [
          "#{key}: #{action.name} (#{inspect(action.effect)}) ran #{inspect(new)} " <>
            "and left the run #{report.run.state}"
        ]
    end

    defp effect_held?(:cancel, _origin, new, state), do: state == :cancelled and new == []
    defp effect_held?({:skip_to, stage}, _origin, [stage | _], state), do: state != :cancelled
    defp effect_held?({:reruns, :origin}, origin, [origin | _], _state), do: true
    defp effect_held?({:reruns, role}, _origin, [role | _], _state), do: true
    defp effect_held?(:resume, _origin, [], state), do: state == :completed

    defp effect_held?(:resume, origin, [role | _], state),
      do: role != origin and state != :cancelled

    defp effect_held?(_effect, _origin, _new, _state), do: false

    # --- labels --------------------------------------------------------------

    @doc false
    @spec untranslated(String.t(), [{String.t(), Ask.t()}]) :: [
            %{msgid: String.t(), declaration: String.t()}
          ]
    def untranslated(locale, declarations) do
      translated = translated(locale)

      for {key, ask} <- declarations,
          label <- labels(ask),
          label not in translated,
          uniq: true,
          do: %{msgid: label, declaration: key}
    end

    @doc false
    @spec labels(Ask.t()) :: [String.t()]
    def labels(ask) do
      ([ask.label, ask.description] ++
         Enum.map(ask.inputs ++ ask.choices, & &1.label) ++
         Enum.map(ask.actions, &(&1.label || words(&1.name))))
      |> Enum.filter(&(is_binary(&1) and &1 != ""))
    end

    defp words(name), do: name |> to_string() |> String.replace("_", " ") |> String.capitalize()

    @doc false
    @spec translated(String.t(), String.t()) :: MapSet.t(String.t())
    def translated(locale, domain \\ "declarations") do
      gettext = LagrangeWeb.Surface.Test.gettext()

      path =
        gettext.__gettext__(:priv)
        |> Path.expand(Application.app_dir(gettext.__gettext__(:otp_app)))
        |> Path.join("#{locale}/LC_MESSAGES/#{domain}.po")

      with true <- File.exists?(path),
           {:ok, messages} <- Expo.PO.parse_file(path) do
        translated_in(messages)
      else
        _missing -> MapSet.new()
      end
    end

    @doc "The msgids of `messages` whose msgstr is neither empty nor the msgid."
    @spec translated_in(Expo.Messages.t()) :: MapSet.t(String.t())
    def translated_in(%Expo.Messages{messages: messages}) do
      for %Expo.Message.Singular{msgid: id, msgstr: str, obsolete: false} <- messages,
          id = IO.iodata_to_binary(id),
          str = IO.iodata_to_binary(str),
          str != "" and str != id,
          into: MapSet.new(),
          do: id
    end

    # --- drawing -------------------------------------------------------------

    @doc false
    @spec draw(keyword() | nil, map()) :: LazyHTML.t()
    def draw(opts, assigns) do
      renderer = (opts || [])[:renderer] || gate_renderer()
      renderer |> render_component(assigns) |> LazyHTML.from_fragment()
    end

    defp gate_renderer do
      {module, function} = LagrangeWeb.Surface.Test.renderer(:gate_ask)
      Function.capture(module, function, 1)
    end

    defp attribute(html, selector, name),
      do: html |> LazyHTML.query(selector) |> LazyHTML.attribute(name)
  end
end
