defmodule Lagrange.Engine.Roles.PromptSections do
  @moduledoc """
  The sections `Lagrange.Engine.Roles.Model.complete/4` appends to a role's
  prompt before it reaches the harness: the continuation note on a resumed
  execute, the person's directives, the run's render and items, the chosen
  direction, the conversation, and the sections of every module the role
  names in its `prompt_sections` option.

  Each `with_*` function answers the prompt unchanged when the stage carries
  nothing for its section. Public only so `Model` can call it; not an API.

  A product's section module implements this behaviour: `sections/0` names
  each section and the engine section it is sent before, and `section/2`
  renders it, `""` when the stage carries nothing for it.

  `build/3` assembles them. An execute call continuing its plan call's
  session (`agents/FR-323`) is told its task block stands. A resumed
  `:execute` turn continues a session
  that already holds what it was sent, so it carries the note, a sent-back
  stage's followed by its `"sent_back_failures"`, then only the
  sections whose digest differs from the one recorded on the stage
  (`Stage.sent_sections`), and only the directives not delivered to that
  session before. A stage with no digests recorded is sent
  every section.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Conversation
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.CapabilitiesDeclared
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Prompt.Fragment
  alias Lagrange.Engine.Prompt.Markers
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model
  alias Lagrange.Engine.Roles.OutputContract

  @doc "Each section the module renders, and the engine section it is sent before."
  @callback sections() :: [{name :: atom(), before :: atom()}]

  @doc "Section `name`'s text for `context`, or `\"\"` when the stage carries nothing for it."
  @callback section(name :: atom(), context :: Context.t()) :: String.t()

  @doc """
  How every role and item is asked to label each tool call (`agents/FR-307`),
  in the person's language, `locale` being the run's recorded one.
  """
  @spec tool_labels(Lagrange.Engine.Profiles.Context.t() | nil, String.t() | atom() | nil) ::
          String.t()
  def tool_labels(profiles \\ nil, locale \\ nil) do
    language = OutputContract.language_name(locale) || ""
    Fragment.render("fragment.section.tool_labels", "text", %{language: language}, profiles)
  end

  @doc false
  def with_tool_labels(prompt, %Context{profiles: profiles} = context),
    do: prompt <> "\n\n" <> tool_labels(profiles, Context.locale(context))

  @doc "How every role speaks to the person."
  @spec voice(Lagrange.Engine.Profiles.Context.t() | nil) :: String.t()
  def voice(profiles \\ nil), do: Fragment.render("fragment.section.voice", "text", %{}, profiles)

  @doc false
  def with_voice(prompt, %Context{profiles: profiles}), do: prompt <> "\n\n" <> voice(profiles)

  # The resume notes (`fragment.resume.out_of_room`, `fragment.resume.paused`,
  # `fragment.resume.sent_back`)
  # are kept beside `preset_session/2` and asked of the same fact -- with one
  # deliberate narrowing: the `:execute` phase, where the launch's session
  # resumes on any. The out-of-room wording is about running out of room
  # mid-build, and a planning call that a person stopped did not. A turn a
  # person stopped did not run out of room, and being told it did sends the
  # model looking for a limit it never hit.

  # In the order they are appended; the directives come last, so the
  # person's own words close the prompt.
  @sections [
    build: &__MODULE__.with_items/2,
    direction: &__MODULE__.with_choice/2,
    conversation: &__MODULE__.with_conversation/2,
    tool_labels: &__MODULE__.with_tool_labels/2,
    voice: &__MODULE__.with_voice/2
  ]

  @doc """
  The prompt `prompt` becomes for `phase`, and the digests of the sections
  the session holds once it is sent, for `Stage.sent_sections`.

  `prompt` is a call's method as `Lagrange.Engine.Prompt.message/3` rendered
  it, with its task block and runtime slot marked
  (`Lagrange.Engine.Prompt.Markers`): the runtime sections fill the slot, and
  the task block is recorded under `"task"`, so a resumed session that
  holds it is told it stands instead of being sent it again. What is
  returned holds no marker.
  """
  @spec build(String.t(), Context.t(), atom()) :: {String.t(), map()}
  def build(prompt, %Context{} = context, phase) do
    sections = sections(context)
    directives = directives(context)
    task = Markers.task_of(prompt)

    digests =
      sections
      |> Map.new(fn {name, text} -> {name, digest(text)} end)
      |> Map.put("directives", Enum.map(directives, &directive_digest/1))
      |> then(&if(task, do: Map.put(&1, "task", digest(task)), else: &1))

    sent = sent(context, phase)
    {sections, directives, lead} = unsent(sections, directives, sent, context)
    runtime = lead <> Enum.map_join(sections, &elem(&1, 1))

    prompt =
      case continuation(context, phase) do
        nil -> Markers.fill(prompt, & &1, runtime)
        :plan -> Markers.fill(prompt, fn _task -> String.trim(task_stands(context)) end, runtime)
        note -> note <> task_on_resume(task, sent, context) <> runtime
      end

    {prompt <> directives_text(directives, context), digests}
  end

  @doc "The runtime sections `context` carries, by name, in the order they are sent."
  @spec sections(Context.t()) :: [{String.t(), String.t()}]
  def sections(%Context{} = context) do
    declared = declared(context)

    for {anchor, with_section} <- @sections,
        {name, text} <-
          declared_before(declared, anchor, context) ++ [{anchor, with_section.("", context)}],
        text != "",
        do: {Atom.to_string(name), text}
  end

  defp declared(%Context{run: run, stage: %{role: role}}) when is_atom(role) and role != nil do
    for module <- Pipelines.capability(run, role, :prompt_sections),
        module not in CapabilitiesDeclared.prompt_sections(),
        {name, before} <- module.sections(),
        do: {before, module, name}
  end

  defp declared(_context), do: []

  defp declared_before(declared, anchor, context) do
    for {^anchor, module, name} <- declared do
      case module.section(name, context) do
        "" -> {name, ""}
        text -> {name, "\n\n" <> text}
      end
    end
  end

  @doc """
  Whether the stage's session already held section `name` with `text`, by
  the digest recorded on the stage (`Stage.sent_sections`).
  """
  @spec held?(Context.t(), String.t(), String.t()) :: boolean()
  def held?(%Context{stage: %{sent_sections: %{} = sent}}, name, text),
    do: sent[name] == digest(text)

  def held?(_context, _name, _text), do: false

  defp task_on_resume(nil, _sent, _context), do: ""

  defp task_on_resume(task, %{"task" => recorded}, context) when is_binary(recorded) do
    if recorded == digest(task),
      do: task_stands(context),
      else: changed_lead(context) <> "\n\n" <> task
  end

  defp task_on_resume(_task, _sent, context), do: task_stands(context)

  defp task_stands(context),
    do: "\n\n" <> String.trim(fragment("fragment.task.stands", %{}, context))

  defp changed_lead(context), do: "\n\n" <> fragment("fragment.section.changed", %{}, context)

  defp fragment(subject, assigns, %Context{profiles: profiles}),
    do: Fragment.render(subject, "text", assigns, profiles)

  defp fragment(subject, assigns, _context), do: Fragment.render(subject, "text", assigns)

  # What the session lacks: on a resumed execute with digests on record, the
  # sections whose digest moved and the directives it was never sent.
  defp unsent(sections, directives, nil, _context), do: {sections, directives, ""}

  defp unsent(sections, directives, sent, context) do
    changed = Enum.reject(sections, fn {name, text} -> sent[name] == digest(text) end)
    lead = if changed == [], do: "", else: changed_lead(context)
    {changed, fresh(directives, sent), lead}
  end

  defp fresh(directives, sent) do
    delivered = MapSet.new(List.wrap(sent["directives"]))
    Enum.reject(directives, &MapSet.member?(delivered, directive_digest(&1)))
  end

  @doc "The messages of the directives `build/3` sends `phase` of `context`."
  @spec sent_message_ids(Context.t(), atom()) :: [String.t()]
  def sent_message_ids(%Context{} = context, phase) do
    directives =
      case sent(context, phase) do
        nil -> directives(context)
        sent -> fresh(directives(context), sent)
      end

    for %{"message_id" => id} <- directives, is_binary(id), do: id
  end

  defp sent(%Context{stage: stage} = context, :execute) do
    sent =
      cond do
        is_nil(Model.resumable_session(context)) -> nil
        earlier = Model.sent_back_from(context) -> earlier.sent_sections
        true -> stage.sent_sections
      end

    if is_map(sent), do: sent
  end

  defp sent(_context, _phase), do: nil

  defp directives(%Context{stage: %{input: %{"directives" => [_ | _] = directives}}}),
    do: directives

  defp directives(_context), do: []

  defp directive_digest(directive),
    do: digest(directive["id"] || "#{directive["role"]}:#{directive["body"]}")

  defp digest(text) do
    text |> Lagrange.Engine.Digest.bytes() |> binary_part(0, 24)
  end

  defp continuation(%Context{} = context, :execute) do
    cond do
      is_nil(Model.resumable_session(context)) -> nil
      Model.continues_plan?(context) -> :plan
      Model.sent_back_from(context) -> sent_back(context)
      context.resumed_from == :pause -> fragment("fragment.resume.paused", %{}, context)
      true -> fragment("fragment.resume.out_of_room", %{}, context)
    end
  end

  defp continuation(_context, _phase), do: nil

  defp sent_back(%Context{stage: stage} = context) do
    note = fragment("fragment.resume.sent_back", %{}, context)

    case stage.input do
      %{"sent_back_failures" => [_ | _] = failures} ->
        note <> "\n\n" <> Enum.map_join(failures, "\n", &"- #{&1}")

      _none ->
        note
    end
  end

  # A person's sentences, delivered at the boundary this invocation is the
  # other side of.
  #
  # ⚠️ Appended to every prompt of the stage, continuations included: delivery
  # is the stamp on the row, taken once, and a sentence stands for as long as
  # its stage runs.
  #
  # The addressed role is stated rather than filtered on; see
  # `Lagrange.Engine.Directives.fold/2`.
  @doc false
  def with_directives(prompt, %Context{} = context),
    do: prompt <> directives_text(directives(context), context)

  defp directives_text([], _context), do: ""

  defp directives_text(directives, context) do
    directives = Enum.map(directives, &%{"role" => to_string(&1["role"]), "body" => &1["body"]})
    "\n\n" <> fragment("fragment.section.directives", %{directives: directives}, context)
  end

  # The one design direction the person chose (`agents/FR-288`), for the
  # build roles. The other directions are never sent: a model that has read
  # three directions can mix in one the person rejected.
  @doc false
  def with_choice(
        prompt,
        %Context{stage: %{input: %{"direction" => %{} = direction}}} = context
      ) do
    lines =
      if project_items?(context),
        do: direction_lines(direction),
        else: ""

    if lines == "" do
      prompt
    else
      prompt <> "\n\n" <> fragment("fragment.section.direction", %{direction: lines}, context)
    end
  end

  def with_choice(prompt, _context), do: prompt

  defp direction_lines(direction) do
    [direction["label"], direction["detail"]]
    |> Enum.filter(&(is_binary(&1) and String.trim(&1) != ""))
    |> Enum.join("\n")
  end

  @doc false
  def with_items(prompt, %Context{run: run} = context) when is_map(run) do
    case build_facts(run) do
      %{render: render} = facts when render in [:plain, :live] ->
        with_items(prompt, context, render, facts[:items] || [])

      _no_render ->
        prompt
    end
  end

  def with_items(prompt, _context), do: prompt

  defp with_items(prompt, %Context{run: run} = context, render, items) do
    if project_items?(context) do
      prompt <>
        "\n\n" <> items_section(render, items, context) <> missing_items(run, items, context)
    else
      prompt
    end
  end

  defp build_facts(%Lagrange.Engine.Run{} = run),
    do: Lagrange.Engine.run_facts(run, authorize?: false)

  defp build_facts(run), do: run

  @doc false
  def items_section(render, items, context \\ nil) do
    assigns = %{
      render: render_line(render),
      items: if(items == [], do: "none", else: Enum.map_join(items, ", ", &"`#{&1}`"))
    }

    fragment("fragment.section.build", assigns, context)
  end

  defp missing_items(%{project_id: project_id} = run, [_ | _] = items, context)
       when is_binary(project_id) do
    with :writes <- Pipelines.capability(run, context.stage.role, :workspace),
         {:ok, installations} <-
           Lagrange.Engine.Workspace.list_installations(project_id, authorize?: false),
         [_ | _] = missing <- items -- Enum.map(installations, & &1.item) do
      "\n\n" <>
        fragment(
          "fragment.section.build.missing",
          %{missing: Enum.map_join(missing, ", ", &"`#{&1}`")},
          context
        )
    else
      _none -> ""
    end
  end

  defp missing_items(_run, _items, _context), do: ""

  defp project_items?(%Context{run: run, stage: %{role: role}}),
    do: :project_items in Pipelines.capability(run, role, :prompt_sections)

  defp render_line(:plain), do: "`plain`, a website: pages rendered on the server, with no socket"
  defp render_line(:live), do: "`live`, a web app: LiveView pages kept live over a socket"

  # Before the directives, so what the person said during this
  # run is the last thing the prompt says.
  @doc false
  def with_conversation(
        prompt,
        %Context{stage: %{input: %{"conversation" => conversation}}} = context
      ) do
    case Conversation.prompt(conversation, context.profiles) do
      nil -> prompt
      said -> prompt <> "\n\n" <> said
    end
  end

  def with_conversation(prompt, _context), do: prompt
end
