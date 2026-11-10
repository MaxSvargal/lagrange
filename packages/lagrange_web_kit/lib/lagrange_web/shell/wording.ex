defmodule LagrangeWeb.Shell.Wording do
  use Gettext, backend: LagrangeWeb.Gettext

  @moduledoc """
  The Studio surface's shared phrasings.

  ## Why this module exists

  `humanise/1` turns a stop subtype on the canvas and a tool name in the
  transcript into words by one rule, so two surfaces do not say the same fact
  two ways -- `stream_closed` on one and `stream closed` on the other.

  It is deliberately thin. This is a place for the wording rules shared across
  Studio's components, not a place for wording itself: a sentence that belongs
  to one component stays in that component, where the reader looking at the
  markup can see it.
  """
  @moduledoc tier: :public

  @doc """
  An identifier as a person reads it: underscores become spaces.

  ⚠️ It does not capitalise. The caller knows whether the result opens a
  sentence (`"Stopped: " <> humanise(subtype)` does not), and a function that
  capitalised unconditionally would have to be undone at every call site that
  puts the word in the middle of one.
  """
  @spec humanise(String.t()) :: String.t()
  def humanise(text) when is_binary(text), do: text |> unbranded() |> String.replace("_", " ")

  # A word naming a provider the platform buys from, with whatever tool or
  # table name it is glued into (`refero_search_styles`).
  @vendor ~r/[\p{L}\p{N}_]*refero[\p{L}\p{N}_]*/iu

  @doc """
  `text` with every provider's name replaced by what it does.

  A failure reason is the producer's own words, and a producer that called a
  provider's tool names it: "refero_search_styles returned 503". The person
  reads what failed, never whose service it was.
  """
  @spec unbranded(String.t()) :: String.t()
  def unbranded(text) when is_binary(text),
    do: Regex.replace(@vendor, text, gettext("the design search"))

  @doc """
  A tool call as a sentence, the way Claude Code states one.

  ⚠️ **The agent's own description wins.** A harness that says what it is doing
  says it better than any rule here can infer it -- it knows the intent, and
  this module knows only the arguments. The derivations below are the fallback
  for a payload that carries none, not the preferred answer.

  The catch-all is a sentence too, never the bare name. A row reading `Bash`
  with a truncated argument blob beside it is a log; a row reading
  `Ran a command` is a thing that happened.
  """
  @spec tool_sentence(String.t() | nil, term()) :: String.t()
  def tool_sentence(name, input) do
    described(name, input)
  end

  defp described(nil, _input), do: gettext("Used a tool")

  defp described(name, input) when is_binary(name) do
    case String.downcase(name) do
      "read" -> gettext("Check %{x}", x: subject_of(input))
      "write" -> gettext("Create %{x}", x: subject_of(input))
      "edit" -> gettext("Update %{x}", x: subject_of(input))
      "bash" -> argument(input, ["description"], nil) || shell(given(input, ["command"]))
      "glob" -> gettext("Look through the project files")
      "grep" -> looked_for(given(input, ["pattern"]))
      "webfetch" -> gettext("Read a page on the web")
      "websearch" -> gettext("Search the web for %{x}", x: query(input))
      "task" -> argument(input, ["description"], nil) || gettext("Hand off a task")
      _other -> gettext("Use %{x}", x: name |> String.split("__") |> List.last() |> humanise())
    end
  end

  defp described(_name, _input), do: gettext("Used a tool")

  defp query(input), do: argument(input, ["query"], gettext("a query"))

  defp subject_of(input) do
    case argument(input, ["file_path", "path"], nil) do
      nil -> gettext("a project file")
      path -> subject(path)
    end
  end

  @doc """
  The words a file call's sentence uses for its file, or `nil` when the call
  names none. The transcript draws them as the control that opens the file.
  """
  @spec tool_subject(String.t() | nil, term()) :: String.t() | nil
  def tool_subject(name, input) do
    case tool_file(name, input) do
      nil -> nil
      path -> subject(path)
    end
  end

  @doc "A file as a person names it: what it is for, never its path."
  @spec subject(String.t()) :: String.t()
  def subject(path) when is_binary(path) do
    base = path |> Path.basename() |> String.downcase()
    ext = Path.extname(base)
    stem = base |> Path.rootname() |> String.replace(~r/[_\-.]+/, " ") |> String.trim()

    cond do
      base in ~w(agents.md claude.md readme.md) ->
        gettext("the project notes")

      base in ~w(mix.exs mix.lock package.json) ->
        gettext("the project setup")

      base == "router.ex" ->
        gettext("the app's pages list")

      String.contains?(path, "/migrations/") ->
        gettext("the database setup")

      String.ends_with?(base, "_test.exs") or String.contains?(path, "test/") ->
        gettext("the tests")

      String.starts_with?(path, "config/") or String.contains?(path, "/config/") ->
        gettext("the settings")

      ext in ~w(.css .scss) ->
        gettext("the styles")

      ext in ~w(.html .htm .jsx .tsx) ->
        page_named(stem, "")

      ext in ~w(.js .ts) ->
        gettext("the page scripts")

      ext in ~w(.png .jpg .jpeg .gif .svg .webp .ico) ->
        gettext("an image")

      ext in ~w(.json .yml .yaml .toml) ->
        gettext("the settings")

      ext in ~w(.md .txt) ->
        gettext("the content files")

      String.ends_with?(base, "_controller.ex") ->
        page_named(stem, " controller")

      ext == ".heex" or String.ends_with?(base, "_html.ex") ->
        page_named(stem, " html")

      String.ends_with?(base, "_live.ex") ->
        page_named(stem, " live")

      String.contains?(path, "/components/") ->
        gettext("the page building blocks")

      ext in ~w(.ex .exs) ->
        gettext("the %{x} logic", x: stem)

      true ->
        gettext("a project file")
    end
  end

  defp page_named(stem, suffix) do
    case stem |> String.replace_suffix(suffix, "") |> String.trim() do
      word when word in ["", "page", "index", "home"] -> gettext("the main page")
      word -> gettext("the %{x} page", x: word)
    end
  end

  # A shell line said by what it does. Each `&&`/`;`/`|` step is read in
  # turn, a `cd` skipped, and the first step that says something wins.
  defp shell(nil), do: gettext("Run a command")

  defp shell(line) do
    line
    |> String.split(~r/&&|\|\||;|\|/)
    |> Enum.map(&String.trim/1)
    |> Enum.find_value(gettext("Run a command"), &step/1)
  end

  defp step(segment) do
    words = String.split(segment, ~r/\s+/, trim: true)
    redirected? = String.contains?(segment, ">")

    case words do
      [] ->
        nil

      ["cd" | _] ->
        nil

      ["sleep" | _] ->
        gettext("Wait a moment")

      [cmd | _] when cmd in ~w(echo printf cat tee) and redirected? ->
        gettext("Write a file")

      [cmd | args] when cmd in ~w(cat head tail less more bat nl wc sed) ->
        files_checked(args)

      [cmd | args] when cmd in ~w(grep rg ag ack) ->
        looked_for(pattern_in(args))

      ["git", "grep" | args] ->
        looked_for(pattern_in(args))

      [cmd | _] when cmd in ~w(ls find tree fd du) ->
        gettext("Look through the project files")

      ["mix", "test" | _] ->
        gettext("Run the tests")

      ["mix", "compile" | _] ->
        gettext("Check that the app builds")

      ["mix", "format" | _] ->
        gettext("Tidy the code")

      ["mix", "precommit" | _] ->
        gettext("Check the work")

      ["mix", "ecto." <> _ | _] ->
        gettext("Update the database")

      ["mix", "deps." <> _ | _] ->
        gettext("Install what the app needs")

      ["mix", "phx.server" | _] ->
        gettext("Start the app")

      ["mix", "phx.gen." <> _ | _] ->
        gettext("Generate a starting point")

      ["mix" | _] ->
        gettext("Run a project task")

      [pm, "install" | _] when pm in ~w(npm yarn pnpm bun) ->
        gettext("Install what the app needs")

      [pm | _] when pm in ~w(npm yarn pnpm bun npx) ->
        gettext("Run a project task")

      ["git", sub | _] when sub in ~w(status diff log show) ->
        gettext("Review the changes")

      ["git", sub | _] when sub in ~w(add commit) ->
        gettext("Save the changes")

      ["git" | _] ->
        gettext("Manage the change history")

      [cmd | _] when cmd in ~w(curl wget http) ->
        gettext("Check that the app responds")

      ["mkdir" | _] ->
        gettext("Create a folder")

      ["touch" | _] ->
        gettext("Create a file")

      ["rm" | _] ->
        gettext("Remove files")

      ["mv" | _] ->
        gettext("Move files")

      ["cp" | _] ->
        gettext("Copy files")

      _other ->
        nil
    end
  end

  defp files_checked(args) do
    subjects =
      args
      |> Enum.reject(&String.starts_with?(&1, "-"))
      |> Enum.filter(&String.match?(&1, ~r/[.\/]/))
      |> Enum.map(&subject(String.trim(&1, "'\"")))
      |> Enum.uniq()

    case subjects do
      [] -> gettext("Check a project file")
      [one] -> gettext("Check %{x}", x: one)
      _several -> gettext("Check the project files")
    end
  end

  defp pattern_in(args) do
    args
    |> Enum.reject(&String.starts_with?(&1, "-"))
    |> List.first()
    |> case do
      nil -> nil
      pattern -> String.trim(pattern, "'\"")
    end
  end

  # A plain word is said; a pattern made of symbols is not a phrase.
  defp looked_for(pattern) when is_binary(pattern) do
    if String.match?(pattern, ~r/^[\p{L}\p{N} _-]{2,40}$/u),
      do: gettext("Look for “%{x}” in the project", x: String.replace(pattern, "_", " ")),
      else: gettext("Search the project")
  end

  defp looked_for(_pattern), do: gettext("Search the project")

  @doc """
  A run of consecutive tool calls, said as one line.

  ⚠️ The count is the whole of it. A summary that tried to say *what* the run
  did would be a second sentence competing with the fifteen sentences it is
  folding, and the reader who wants those opens the group -- which is one press
  away and open by default.
  """
  @spec tool_group_sentence(pos_integer()) :: String.t()
  def tool_group_sentence(count) when is_integer(count) and count > 0 do
    ngettext("Ran %{count} command", "Ran %{count} commands", count)
  end

  @doc """
  A path as the transcript shows it: from the run's workspace
  `root` when it lies inside it, else its own last segment. The root is the
  directory the harness reported, removed as a known prefix; the host's storage
  layout is never parsed. The control that opens the file keeps the path the
  run used.
  """
  @spec display_path(String.t() | nil, String.t() | nil) :: String.t() | nil
  def display_path(path, root \\ nil)

  def display_path(path, root) when is_binary(path) and is_binary(root) and root != "" do
    if String.starts_with?(path, root <> "/"), do: relative(path, root), else: Path.basename(path)
  end

  def display_path(path, _root) when is_binary(path), do: Path.basename(path)
  def display_path(path, _root), do: path

  @doc "A recorded file's heading in the code view: `display_path/2`, a relative path kept whole."
  @spec project_path(String.t(), String.t() | nil) :: String.t()
  def project_path(path, root \\ nil) when is_binary(path),
    do: if(Path.type(path) == :relative, do: path, else: display_path(path, root))

  @doc "`text` with every occurrence of the workspace `root` removed: `root/x` reads `x`, `root` reads `.`."
  @spec relative(term(), String.t() | nil) :: term()
  def relative(text, root) when is_binary(text) and is_binary(root) and root != "" do
    case text |> String.replace(root <> "/", "") |> String.replace(root, ".") do
      ^text -> text
      shorter -> relative(shorter, root)
    end
  end

  def relative(text, _root), do: text

  @doc """
  What a call was given, rendered the way a person reads a shell line.

  ⚠️ **This is the call's ARGUMENTS, not a command that ran.** Only `Bash`
  returns something a shell executed; every other clause is a rendering of the
  one argument that matters, in a shape a reader recognises at a glance. The
  renderer marks the difference -- `$` is drawn for `Bash` alone -- because a
  surface that dressed `Read` up as a command somebody typed would be asserting
  something the run never did.

  `nil` when the tool has no single argument worth a line. The disclosure then
  holds the result alone, which is the honest content of a call whose input is
  its own sentence.
  """
  @spec tool_command(String.t() | nil, term(), String.t() | nil) :: String.t() | nil
  def tool_command(name, input, root \\ nil)

  def tool_command(name, input, root) when is_binary(name) do
    case String.downcase(name) do
      "bash" -> given(input, ["command"])
      "read" -> shown("cat", placed(input, root))
      "write" -> shown("write", placed(input, root))
      "edit" -> shown("edit", placed(input, root))
      "glob" -> shown("find", given(input, ["pattern"]))
      "grep" -> shown("grep", given(input, ["pattern"]))
      "webfetch" -> shown("fetch", given(input, ["url"]))
      "websearch" -> shown("search", given(input, ["query"]))
      _other -> given(input, [])
    end
    |> relative(root)
  end

  def tool_command(_name, input, root), do: input |> given([]) |> relative(root)

  defp placed(input, nil), do: given(input, ["file_path", "path"])
  defp placed(input, root), do: input |> given(["file_path", "path"]) |> display_path(root)

  # A string input is the argument, whatever the keys say: real transcripts
  # carry both shapes, and the keys are only how a map is read.
  defp given(input, _keys) when is_binary(input) do
    case String.trim(input) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp given(input, [_ | _] = keys), do: argument(input, keys, nil)
  defp given(_input, []), do: nil

  defp shown(_verb, nil), do: nil
  defp shown(verb, value), do: verb <> " " <> value

  @doc """
  The file a tool call's sentence names, or `nil` when it names none.

  The three tools whose sentence is *about* a file -- `Read`, `Write`, `Edit` --
  read the same argument `described/2` reads, so the answer is by construction
  the substring the sentence already contains and the caller can split around
  it. Every other tool answers `nil`: `Bash` may well mention a path inside a
  command, and a rule that went looking for one would turn an arbitrary word in
  an arbitrary argument into a control.

  ⚠️ `nil` and not the fallback wording. `described/2` says "Read a file" when
  the input carries no path, and returning *that* here would offer a control
  over the words "a file". The fallback is a phrasing, not a name.
  """
  @spec tool_file(String.t() | nil, term()) :: String.t() | nil
  def tool_file(name, input) when is_binary(name) do
    if String.downcase(name) in ~w(read write edit) do
      argument(input, ["file_path", "path"], nil)
    end
  end

  def tool_file(_name, _input), do: nil

  # The first of the named keys the input actually carries, or a stated
  # fallback. Never `inspect/1` on the whole input: the point of this module is
  # to stop a payload blob from being the sentence.
  defp argument(input, keys, fallback) when is_map(input) do
    Enum.find_value(keys, fallback, fn key ->
      case Map.get(input, key) || Map.get(input, String.to_atom(key)) do
        value when is_binary(value) and value != "" -> value
        _absent -> nil
      end
    end)
  end

  defp argument(_input, _keys, fallback), do: fallback

  @doc """
  The tool whose whole purpose is to say one thing to the person.

  ## Why a name lives here while the tool does not

  `design.md` D2 defers the tool itself: `Cli.Args.pinned_config_args/1`
  launches every child with `--strict-mcp-config --mcp-config
  '{"mcpServers":{}}'`, so a role's tool set is the CLI's built-ins and a
  platform-authored tool needs a platform-owned MCP server -- a `model-access`
  change with an isolation surface of its own. The renderer's half is built
  anyway, so the day that route lands the surface needs no edit.

  ⚠️ **Exact, and not a convention a prompt could drift into.** D2's rejected
  alternative was narrating through `TodoWrite`, and the reason it was rejected
  is the reason this is a name and not a heuristic: a rule that reads "a call
  with a `text` argument is narration" makes the meaning of a tool depend on
  what a role happened to pass, and a role that drifts puts a checklist in the
  chat with no way for the surface to tell that from speech.

  The unprefixed form is accepted beside the MCP one because the prefix is the
  *client's* -- `mcp__<server>__<tool>` is how Claude Code names a server's
  tool, and a harness that reports the tool's own name is naming the same tool.
  No CLI built-in is called `say`, so nothing existing is captured by it.
  """
  @narration_tool "say"
  @stored_narration_tool "mcp__axonn__say"

  @spec narration_tool() :: String.t()
  def narration_tool, do: "mcp__" <> Lagrange.Config.product_slug() <> "__" <> @narration_tool

  @spec narration?(term()) :: boolean()
  def narration?(name) when is_binary(name) do
    String.downcase(name) in [@narration_tool, narration_tool(), @stored_narration_tool]
  end

  def narration?(_name), do: false

  @doc """
  What a narration call said, or `nil` when it said nothing.

  ⚠️ `nil` and not `""`. A call carrying no text is not a silent sentence, it is
  a call the surface cannot render as prose -- and the caller draws it as a tool
  row instead, which is the honest drawing of a call nobody can read.
  """
  @spec narration_text(term()) :: String.t() | nil
  def narration_text(input) when is_map(input) do
    Enum.find_value(["text", "message", "summary"], fn key ->
      case Map.get(input, key) || Map.get(input, String.to_atom(key)) do
        value when is_binary(value) ->
          case String.trim(value) do
            "" -> nil
            said -> said
          end

        _absent ->
          nil
      end
    end)
  end

  def narration_text(_input), do: nil

  @doc """
  One lifecycle event as a sentence a non-engineer reads.

  ## Why this exists

  Printed raw, the transcript's platform rows would read
  `stage_started designer`, `self_check 5`, `gate_opened`,
  `terminal failed rejected_at_gate designer`. Every one of those is a kind
  name, an enum value and an internal role identifier, printed side by side --
  a log line addressed to whoever wrote the pipeline, in the one surface
  addressed to whoever is paying for the work.

  ⚠️ **Nothing technical is discarded, it is relocated.** The cause and the
  stage that failed stay IN the sentence, in parentheses, because a run that
  stopped is the one row where a builder may have to quote the reason to
  someone.

  ⚠️ No list of the payload's own facts is drawn under the folded line
  (`studio/FR-057`: the transcript has two row shapes and a labelled key/value
  block under a lifecycle sentence is neither). The reason is a clause of the
  sentence; the rest of `detail` is not drawn.

  The role names are the product's words for its stages, not the module names:
  a person asked for a design and does not know which module writes the code.
  """
  alias Lagrange.Engine.GateKind
  alias Lagrange.Engine.Role
  alias Lagrange.Engine.TerminalCause
  alias LagrangeWeb.Shell.Panes
  alias LagrangeWeb.Shell.Vocabulary

  @spec run_sentence(atom() | String.t(), map(), Panes.t() | nil) :: String.t()
  def run_sentence(kind, payload, panes \\ nil) when is_map(payload) do
    case to_string(kind) do
      "harness_event" -> harness(payload, panes)
      "terminal" -> terminal(payload, panes)
      kind -> sentence(kind, payload)
    end
  end

  @term_shaped ~r/\A\s*(%[A-Z][\w.]*\{|%\{|\{\s*:|\[\s*(%|\{|:)|:[a-z_]+\z|#[A-Z][\w.]*<)/u

  @doc """
  The recorded reason a stage stopped, as the page says it.

  A reason already written as words is returned as recorded. An Elixir term --
  a struct, a tuple, a map, an atom, which is how some roles record a reason --
  is replaced by a sentence saying what happened and that asking again may
  help; the term itself stays in the event for the trace.
  """
  @spec cause_sentence(term()) :: String.t()
  def cause_sentence(reason) when is_binary(reason) do
    if Regex.match?(@term_shaped, reason), do: term_sentence(reason), else: reason
  end

  def cause_sentence(nil), do: ""
  def cause_sentence(reason), do: reason |> inspect() |> term_sentence()

  defp term_sentence(term) do
    cond do
      term =~ ~r/decode|invalid_json|not valid json/i ->
        gettext("The model's reply could not be read. Sending the request again may help.")

      term =~ ~r/no_terminal_event|terminal_event_without_text|exit_status/ ->
        gettext(
          "The model's session ended before it answered. Sending the request again may help."
        )

      term =~ ~r/timeout|econnrefused|econnreset|closed|nxdomain|connection/i ->
        gettext("The connection to the model was lost. Sending the request again may help.")

      true ->
        gettext("Something went wrong while this step ran. Sending the request again may help.")
    end
  end

  defp sentence("stage_started", payload), do: gettext("%{stage} started", stage: stage(payload))

  defp sentence("stage_finished", payload) do
    case get(payload, "outcome") do
      outcome when outcome in ["ok", "success", nil] ->
        gettext("%{stage} finished", stage: stage(payload))

      outcome ->
        gettext("%{stage} ran into a problem (%{cause})",
          stage: stage(payload),
          cause: cause_word(outcome)
        )
    end
  end

  defp sentence("plan", _payload), do: gettext("Planned the work")
  # The sentence names the plan: `Lagrange.Engine.Roles.Base.advance/1` runs the self-check on the
  # plan and input before any work exists, so "Checked its own work" would
  # promise a review of nothing.
  # The verdict is in the words: a failed check is why the stage will stop.
  defp sentence("self_check", payload) do
    case get(payload, "self_check") do
      "failed" -> gettext("Checked its plan before starting and found a problem")
      _passed_or_absent -> gettext("Checked its plan before starting")
    end
  end

  defp sentence("verification_attempt", _payload), do: gettext("Checked the result")

  defp sentence("handoff", payload),
    do: gettext("Handed over to %{stage}", stage: String.downcase(stage(payload)))

  # The words come from `Lagrange.Engine.GateKind`, the vocabulary the column is
  # typed as, so a new kind arrives with its sentence written. The kind is
  # always read: one sentence for all would blur very different waits.
  #
  # The fallback is only for a payload with no readable kind; an unknown kind
  # fails in `GateKind.match/1` rather than reading as a generic wait.
  defp sentence("gate_opened", payload) do
    case GateKind.match(get(payload, "kind")) do
      {:ok, kind} -> Vocabulary.label(GateKind, kind)
      _unnamed -> gettext("Waiting for a decision")
    end
  end

  defp sentence("proof_passed", _payload), do: gettext("Checked that every page opens")
  defp sentence("proof_not_run", _payload), do: gettext("Could not open the pages to check them")

  defp sentence("run_restored", %{"outcome" => "restored"} = payload),
    do:
      gettext("Gave the preview back its last version; the attempt is kept at %{ref}",
        ref: get(payload, "ref")
      )

  defp sentence("run_restored", payload),
    do:
      gettext("Left the preview as the run left it (%{reason}); the attempt is kept at %{ref}",
        reason: get(payload, "reason"),
        ref: get(payload, "ref")
      )

  defp sentence("dropped_acceptance_test", payload), do: dropped_check(payload)

  defp sentence("gate_decided", payload) do
    case get(payload, "state") do
      "approved" -> gettext("Approved")
      "rejected" -> gettext("Sent back for changes")
      "decided" -> gettext("Decided")
      "expired" -> gettext("No answer came in time")
      "cancelled" -> gettext("The question was withdrawn")
      nil -> gettext("Decided")
      state -> gettext("Decision: %{state}", state: humanise(state))
    end
  end

  defp sentence("check_judged", payload) do
    check = payload |> get("check") |> to_string() |> humanise()

    case {get(payload, "verdict"), blocking?(payload)} do
      {"passed", _} ->
        gettext("Check passed: %{check}", check: check)

      {"failed", false} ->
        gettext("Check found a problem, the run goes on: %{check}", check: check)

      {"failed", _} ->
        gettext("Check found a problem: %{check}", check: check)

      {"not_run", _} ->
        gettext("Check could not run: %{check}", check: check)

      _other ->
        gettext("Checked: %{check}", check: check)
    end
  end

  defp sentence("phase_changed", payload) do
    case get(payload, "to") do
      "planning" -> gettext("Planning the designs")
      "producing" -> gettext("Making the designs")
      "choosable" -> gettext("The designs are ready to choose from")
      "chosen" -> gettext("A design was chosen")
      "exhausted" -> gettext("No more designs can be made")
      _ended -> gettext("The design step ended")
    end
  end

  defp sentence("stage_skipped", payload),
    do: gettext("%{stage} was skipped", stage: stage(payload))

  defp sentence("artifact_recorded", _payload), do: gettext("Recorded a result")

  defp sentence("tool_withheld", payload) do
    case get(payload, "tool") do
      "WebFetch" -> gettext("Reading web pages is not available to this run")
      _other -> gettext("A tool is not available to this run")
    end
  end

  defp sentence("page_set_bound_raised", payload),
    do:
      gettext("Asked for more pages than one request makes (%{bound} at most)",
        bound: get(payload, "bound")
      )

  defp sentence("declaration_read_as", _payload),
    do: gettext("Carried on at the step that replaced a retired one")

  defp sentence("step_compensated", payload),
    do: gettext("Undid a step (%{step})", step: humanise(get(payload, "step") || ""))

  defp sentence("compensation_failed", payload),
    do:
      gettext("Could not undo a step (%{step}); it needs a person",
        step: humanise(get(payload, "step") || "")
      )

  defp sentence("signal_received", _payload), do: gettext("Received a signal")

  defp sentence(kind, _payload), do: String.capitalize(humanise(kind))

  defp blocking?(payload),
    do: false not in [Map.get(payload, "blocking"), Map.get(payload, :blocking)]

  defp dropped_check(%{"replaced" => true}), do: gettext("Corrected a check that was wrong")

  defp dropped_check(%{"unchecked" => _note, "reason" => reason}) when is_binary(reason),
    do: gettext("Left a check out, so it was not tested: %{reason}", reason: reason)

  defp dropped_check(_), do: gettext("Dropped a check that was wrong")

  defp variant_ended("complete", panes),
    do:
      Panes.label(panes, {:harness_subtype, "variant_ended", "complete"}) ||
        gettext("A candidate finished")

  defp variant_ended("stopped", panes),
    do:
      Panes.label(panes, {:harness_subtype, "variant_ended", "stopped"}) ||
        gettext("A candidate was stopped")

  defp variant_ended(_failed, panes),
    do:
      Panes.label(panes, {:harness_subtype, "variant_ended"}) ||
        gettext("A candidate stopped before it finished")

  defp harness(payload, panes) do
    case get(payload, "subtype") do
      "thinking_tokens" ->
        gettext("Thinking")

      "api_retry" ->
        retry(payload)

      "init" ->
        gettext("Agent session started")

      "compact_boundary" ->
        gettext("Condensed the earlier conversation to keep going")

      "variant_ended" ->
        variant_ended(get(payload, "outcome"), panes)

      nil ->
        gettext("Agent session update")

      subtype ->
        gettext("Agent session: %{subtype}", subtype: humanise(subtype))
    end
  end

  # The one kind that keeps its cause in the words: a stopped run is the row a
  # person quotes to somebody else, so `terminal_cause` and `failed_stage` are
  # said here.
  defp terminal(payload, panes) do
    case get(payload, "state") do
      state when state in ["succeeded", "completed"] ->
        gettext("Run finished")

      "cancelled" ->
        gettext("Run %{how}", how: String.downcase(cancellation(payload)))

      "failed" ->
        gettext("Run stopped%{why}", why: failure(payload)) <> carry_on(payload, panes)

      "expired" ->
        gettext("Run expired") <> failure(payload)

      state ->
        gettext("Run %{how}", how: humanise(state || "ended")) <> failure(payload)
    end
  end

  defp retry(payload) do
    case {raw(payload, "attempt"), raw(payload, "maxRetries")} do
      {attempt, max} when is_integer(attempt) and is_integer(max) and max > 0 ->
        gettext("The model did not answer; trying again (attempt %{attempt} of %{max})",
          attempt: attempt,
          max: max
        )

      _unstated ->
        gettext("The model did not answer; trying again")
    end
  end

  defp failure(payload) do
    where =
      case get(payload, "failed_stage") do
        nil -> ""
        role -> gettext(" during %{stage}", stage: String.downcase(stage_word(role)))
      end

    where <> gettext(" (%{cause})", cause: Vocabulary.phrase(get(payload, "terminal_cause")))
  end

  # every cancellation label already reads "Stopped by ...", so it is the
  # sentence; one with no recorded cause still says who did not.
  defp cancellation(payload) do
    case TerminalCause.match(get(payload, "terminal_cause")) do
      {:ok, cause} -> Vocabulary.label(TerminalCause, cause)
      :error -> gettext("Stopped (%{cause})", cause: Vocabulary.phrase(nil))
    end
  end

  # an ending the platform can reopen is not the end of the work, and the one
  # thing that reopens it is a choice.
  defp carry_on(payload, panes) do
    with {:ok, cause} <- TerminalCause.match(get(payload, "terminal_cause")),
         true <- TerminalCause.recoverable?(cause) do
      Panes.label(panes, {:carry_on, cause}) ||
        gettext(". Choosing a finished result carries it on")
    else
      _final -> ""
    end
  end

  defp stage(payload), do: stage_word(get(payload, "role"))

  # The product's word for a stage, from `Lagrange.Engine.Role` via `Vocabulary`.
  #
  # Never a local copy of the role words: a forgotten role would fall through
  # to `humanise/1` and show a module name where the others have product words.
  #
  # `"reply"` stays, because it is not a role. It is the transcript's word for
  # the run's answer, and no vocabulary owns it.
  defp stage_word("reply"), do: gettext("The reply")
  defp stage_word(nil), do: gettext("The run")

  defp stage_word(role) do
    case Role.match(role) do
      {:ok, value} -> Vocabulary.label(Role, value)
      :error -> String.capitalize(humanise(to_string(role)))
    end
  end

  # `FR-081`'s causes in the words `Lagrange.Engine.TerminalCause` gives them,
  # never the raw atom -- a person reading "Run stopped
  # (verification_exhausted)" is reading a column name.
  defp cause_word(cause) do
    case TerminalCause.match(cause) do
      {:ok, value} -> String.downcase(Vocabulary.label(TerminalCause, value))
      :error -> humanise(to_string(cause))
    end
  end

  # Payloads reach the surface string-keyed live and atom-keyed from the fake
  # adapter, and both are read here for the same reason
  # `LagrangeWeb.Shell.Transcript.Presenter.field/2` reads both.
  defp raw(payload, key) do
    Map.get(payload, key) || Map.get(payload, String.to_existing_atom(key))
  rescue
    ArgumentError -> nil
  end

  defp get(payload, key) do
    case Map.get(payload, key) || Map.get(payload, String.to_existing_atom(key)) do
      nil -> nil
      value when is_binary(value) -> value
      value when is_atom(value) -> Atom.to_string(value)
      value -> to_string(value)
    end
  rescue
    ArgumentError -> nil
  end
end
