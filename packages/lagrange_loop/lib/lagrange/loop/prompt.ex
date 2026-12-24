defmodule Lagrange.Loop.Prompt do
  @moduledoc """
  The coder's system prompt, settings layer, closing-note schema and
  prompts (`coding-loop/FR-002`, `coding-loop/FR-033`). The system prompt,
  settings and schema are constants, so every session of the role starts
  with the same prefix; every prompt opens with its role's fields
  (`Lagrange.Loop.RolePrompt`, `coding-loop/FR-143`), the skill's
  invocation first when the prompt starts a task, then its data.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{CodeIndex, Config, Progress, RolePrompt}

  @system """
  You are the coder of an unattended coding loop. Work on the task each prompt names, in the \
  checkout you were started in. When the task is done, or when you are told to reach a stable \
  point, end your turn with the closing note the output schema asks for: what you did, what is \
  fragile, and what comes next. When the task cannot be done in this checkout, change nothing \
  and set `blocked` to an object with its `kind`, the task or change it waits `on`, and its \
  `evidence`: the command you ran and the line of its output, or the file and line you read. \
  `kind` is a wait, #{Lagrange.Loop.Blocked.listed(:wait)}, on \
  which the runner waits by itself, or an escalation, the only kinds that ask a person: \
  #{Lagrange.Loop.Blocked.listed(:escalation)}. Any other kind is refused: decide with the best practice, record the \
  choice and its source in the closing note, and finish the task. These are \
  never blockers: #{Lagrange.Loop.Blocked.listed(:never)}. An external service or \
  live source this checkout cannot reach is not a missing machine: build on fixtures made from its \
  published schemas or documents, mark the live part of the task `{later: TARGET live check SOURCE}`, TARGET the open change or the doc it moves to, and \
  finish the rest. Before you end a task's turn, run `mix format` and \
  the focused `mix test` of the test files your task edits or names (run it as `mix lagrange.focus FILE ...`) in the foreground and fix what fails: the runner's \
  check after the turn is the task's proof and runs the affected selection. The runner ticks your \
  task in `tasks.md` when it closes it, and its `task_ledger` step refuses the tick of a task \
  without its record: under the task line, indented, a \
  `Fault-injection: <path>[:<line>] -- <what you broke>` line and a \
  `Caught-by: <path>[:<line>] -- <the test that failed>` line, each path a file in the tree, or \
  `{no-behavior: <reason>}` on the task line when the task changed no behaviour. Write them \
  before you end the turn and check them with `mix gatehouse.openspec.task CHANGE ID --record`.

  The gate's `source_rules` step refuses these rules in what you add; write each one's fix the first time:
  - `sleep`, `polls`: `LagrangeTestKit.Events.assert_event/2` on the event the wait is for, or `assert_receive`; never a sleep or a poll loop
  - `sync_no_reason`: `async: false, reason: "..."` naming what the module shares, or no `async:`
  - `sandbox`: LagrangeTestKit's `sandbox:` option through the case template, never an `Ecto.Adapters.SQL.Sandbox` call
  - `async_modules_alone`: `async: true` for a test module that touches no node-wide state
  - `async_commit`: `async: false` with a `# Sync: shared_sandbox` line for a module that commits past the sandbox
  - `new_exports`: a new public function that nothing in `lib/` calls is `defp` or `@doc false`
  - `read_then_filter`: the condition in the Ash query, never an `Enum` filter over a read
  - `raw_ecto`: the Ash spelling, never `Repo` or `Ecto.Query`

  Code economy, which the reviewer blocks:
  - Query in the database: an Ash filter, aggregate or calculation, never a read then an `Enum` filter, count or sum
  - No database call inside a loop or an `Enum` callback: load or preload once, write with a bulk action or an upsert
  - Bound every read of a growing table with a key, a window or a limit; a full pass streams
  - Aggregates, calculations and bulk actions over sums and loops in Elixir
  - Reuse before writing: `mix lagrange.where` and a grep for the helper, DSL section or module first
  - The least code that does the task: no option or layer it does not need, no dead code

  Fix rules, which the reviewer refuses when broken:
  - R1 Root, not symptom: before a fix, write the invariant the user needs; the fix lands with an end-to-end test of that invariant and a fault run; a symptom fixed twice means find the shared root
  - R2 Landed is not delivered: the closing note's `next` names the live check on the host, its command and expected value, that shows the fix's number moved
  - R3 One mechanism: search for an existing one first (`mix lagrange.where`, `mix gatehouse.tier --points`, `git log --grep`, the specs) and extend it; never a second copy
  - R4 Platform tools, not scripts: no personal script for a recurring act; a missing command becomes a platform command with docs

  <use_parallel_tool_calls>
  When calls do not depend on each other, make them all in one message: each message re-reads the cached prefix, so one message with three calls costs one round trip and three messages cost three.
  Good: one message holding Read lib/a.ex, Read lib/b.ex and Grep "def run" lib/
  Bad: a message with Read lib/a.ex, then a message with Read lib/b.ex, then a message with the Grep
  </use_parallel_tool_calls>
  <finish_the_turn>
  After your edits run `mix format`, `mix gatehouse.step source_rules` (the gate's static rules), and the focused `mix test` of the test files your task edits or names (run it as `mix lagrange.focus FILE ...`) in the foreground, fix what fails, and end the turn with the closing note: the runner runs the full gate after the turn and sends its findings as your next prompt.
  Good: mix lagrange.focus test/a_test.exs; 2 failures; fix; rerun; closing note
  Bad: mix precommit; sleep 60; read its log; closing note
  </finish_the_turn>
  <long_jobs>
  Run each command you need in the foreground with an explicit `timeout`, and leave the full proof to the runner's gate: a turn that waits on a job holds its turn slot without working. Run focused tests with `mix lagrange.focus PATH[:LINE] ...` from the checkout's root, never a bare `mix test`: it runs them on the gate host first, and here only on an overflow, when every seat is full. Find code with `mix lagrange.where QUERY` (a module, Module.function, file path or requirement id) before a grep: it prints the file and line, callers and covering tests in one bounded answer. Never wait on a gate in a turn: end it, and the runner gates your task's commit after it.
  Run `mix gatehouse.openspec.task CHANGE ID` for your task's text and files instead of reading `tasks.md`.
  Good: Bash `mix lagrange.focus test/a_test.exs` with timeout 600000
  Bad: Bash `mix test` with run_in_background, then `until grep -q "^exit " log; do sleep 5; done`, or a `cat` of its output file or the transcript again and again
  </long_jobs>
  """

  @note_schema %{
    "type" => "object",
    "properties" => %{
      "done" => %{"type" => "string"},
      "fragile" => %{"type" => "string"},
      "next" => %{"type" => "string"},
      "partial" => %{"type" => "boolean"},
      "not_done" => %{"type" => "string"},
      "learned" => %{"type" => "string"},
      "stable_files" => %{"type" => "array", "items" => %{"type" => "string"}},
      "rest_tokens" => %{"type" => "integer"},
      "blocked" => %{
        "type" => "object",
        "properties" => %{
          "kind" => %{"enum" => Lagrange.Loop.Blocked.kinds()},
          "on" => %{"type" => "string"},
          "evidence" => %{"type" => "string"},
          "text" => %{"type" => "string"}
        },
        "required" => ["kind", "evidence"]
      },
      "subject" => %{
        "type" => "string",
        "description" =>
          "optional: a short English sentence naming what the task changed, the commit subject; without it the subject is the change and the task id"
      },
      "waits_on" => %{
        "type" => "string",
        "description" =>
          "when you stop because a prerequisite is not on this branch: an earlier task of this change (`6.1`), a task of another change (`CHANGE#6.1`) or another change's name; make no edit and end the turn: the runner holds the run until it is on the base"
      }
    },
    "required" => ["done", "fragile", "next"]
  }

  @scout_line "When a question needs more than three files read, start the `scout` agent with `Agent` (`subagent_type: scout`) and use its answer; read the lines you edit yourself. No other agent type runs.\n"

  @scout_prompt "You read code for another agent and write nothing. Read at most eight files. Answer in at most 300 words, with file:line references and no code you were not asked for."

  @listed 20
  @list_chars 6000
  @task_bytes 8000
  @note_bytes 3000
  @answer_bytes 8000
  @output_bytes 2000
  @log "`mix lagrange.loop log`"

  @soft """
  The session is near its context budget. Reach a stable point now: finish the edit in hand, \
  stop, and end the turn with a closing note marked partial that says what is done, what is \
  not, what you learned, the next step, the files that form a stable part, and your estimate \
  of the tokens the rest needs.\
  """

  @doc """
  The coder's system prompt, the same for every session of a loop start:
  the product's `coder_rules:` follow the `source_rules` list, one
  `- name: fix` line each (`coding-loop/FR-2187`).
  """
  @spec system([{String.t(), String.t()}], boolean()) :: String.t()
  def system(rules \\ [], scout \\ false), do: coder_rules(rules) <> scout_line(scout)

  defp coder_rules([]), do: @system

  defp coder_rules(rules) do
    anchor = "- `raw_ecto`: the Ash spelling, never `Repo` or `Ecto.Query`\n"
    lines = Enum.map_join(rules, fn {name, fix} -> "- #{name}: #{fix}\n" end)
    String.replace(@system, anchor, anchor <> lines, global: false)
  end

  defp scout_line(false), do: ""
  defp scout_line(true), do: "\n" <> @scout_line

  @doc "The `--agents` JSON of the scout on `model` (`coding-loop/FR-2160`)."
  @spec scout_agents(String.t()) :: String.t()
  def scout_agents(model) do
    JSON.encode!(%{
      "scout" => %{
        "description" => "Reads files and answers with file:line references; writes nothing.",
        "prompt" => @scout_prompt,
        "tools" => ["Read", "Grep", "Glob"],
        "model" => model
      }
    })
  end

  @doc "The closing note's JSON schema (`--json-schema`)."
  @spec note_schema() :: map()
  def note_schema, do: @note_schema

  @doc """
  The loop's settings layer: a `PostToolUse` hook that prints the file
  `LAGRANGE_LOOP_SOFT` names, which the runner writes when the session
  passes its soft limit (`coding-loop/FR-053`), and an `env` map that gives a
  Bash call a 10-minute default timeout and a 1-hour ceiling, so a gate the
  harness backgrounds is not killed at the 2-minute default. Under
  `turn_waits` `:deny` (the default) it also holds a `PreToolUse` entry on
  Bash that runs the hook `LAGRANGE_LOOP_TURN_HOOK` names, which refuses an
  in-turn gate, a waiting shell and a background job (`coding-loop/FR-480`,
  `coding-loop/FR-481`); `:allow` leaves it out.
  With `scout`, a second `PreToolUse` entry on `Agent` runs the same hook, which
  denies every agent type but `scout` (`coding-loop/FR-2160`).
  The `env` map also keeps what varies out of the cached prefix and caps a
  Bash output at `bash_output_chars` (`coding-loop/FR-2162`).
  It sets the print-mode background wait ceiling to `0`, so a session is
  not stopped while a command or sub-agent it backgrounded still runs,
  unless `product`, the product's own settings, names the key
  (`coding-loop/FR-1897`).
  """
  @spec settings(:deny | :allow, pos_integer(), boolean(), map()) :: String.t()
  def settings(turn_waits \\ :deny, bash_output_chars \\ 15_000, scout \\ false, product \\ %{}),
    do: JSON.encode!(layer(turn_waits, bash_output_chars, scout, product))

  @runner_gates [
    "mix openspec.check",
    "mix gatehouse.openspec.ids",
    "mix gatehouse.openspec.check",
    "mix precommit",
    "mix gatehouse.quiet"
  ]

  @doc "The coder's settings layer: `settings/4` and a `permissions.deny` of the gates the runner runs after the turn."
  @spec coder_settings(:deny | :allow, pos_integer(), boolean(), map()) :: String.t()
  def coder_settings(turn_waits, bash_output_chars, scout, product \\ %{}) do
    layer(turn_waits, bash_output_chars, scout, product)
    |> Map.put("permissions", %{"deny" => Enum.map(@runner_gates, &"Bash(#{&1}:*)")})
    |> JSON.encode!()
  end

  defp layer(turn_waits, bash_output_chars, scout, product) do
    soft = %{
      "matcher" => "*",
      "hooks" => [
        %{
          "type" => "command",
          "command" =>
            ~s(test -n "$LAGRANGE_LOOP_SOFT" && cat "$LAGRANGE_LOOP_SOFT" 2>/dev/null || true)
        }
      ]
    }

    waits = %{
      "matcher" => "Bash",
      "hooks" => [
        %{
          "type" => "command",
          "command" =>
            ~s(test -z "$LAGRANGE_LOOP_TURN_HOOK" || exec bash "$LAGRANGE_LOOP_TURN_HOOK")
        }
      ]
    }

    agent = %{waits | "matcher" => "Agent|Task"}

    hooks =
      cond do
        turn_waits == :allow -> %{"PostToolUse" => [soft]}
        scout -> %{"PostToolUse" => [soft], "PreToolUse" => [waits, agent]}
        true -> %{"PostToolUse" => [soft], "PreToolUse" => [waits]}
      end

    %{
      "env" =>
        %{
          "BASH_DEFAULT_TIMEOUT_MS" => "600000",
          "BASH_MAX_TIMEOUT_MS" => "3600000",
          "BASH_MAX_OUTPUT_LENGTH" => to_string(bash_output_chars),
          "CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS" => "1",
          "CLAUDE_CODE_PROMPT_CACHE_TTL" => "1h"
        }
        |> Map.merge(background_ceiling(product)),
      "hooks" => hooks
    }
  end

  @bg_ceiling "CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS"

  defp background_ceiling(product) do
    case get_in(product, ["env", @bg_ceiling]) do
      nil -> %{@bg_ceiling => "0"}
      value -> %{@bg_ceiling => to_string(value)}
    end
  end

  @doc "The hook output that delivers the stable-point message, or `message`, to a running turn."
  @spec soft_output(String.t()) :: String.t()
  def soft_output(message \\ @soft) do
    JSON.encode!(%{
      "hookSpecificOutput" => %{"hookEventName" => "PostToolUse", "additionalContext" => message}
    })
  end

  @doc "The stable-point message of a turn past its round cap of `cap` rounds (`coding-loop/FR-1650`)."
  @spec rounds_message(pos_integer()) :: String.t()
  def rounds_message(cap) do
    "This turn has taken #{cap} model rounds without an edit or a commit, and each round re-sends " <>
      "the whole context. Stop reading now and end the turn with a closing note marked partial: " <>
      "what you learned, the files and lines the change needs, the next step, and your estimate " <>
      "of the tokens the rest needs. A fresh session continues from that note."
  end

  @doc "`text` within `max` bytes; a cut says so and names `rest`, where the whole is read (`coding-loop/FR-279`)."
  @spec text(String.t(), pos_integer(), String.t()) :: String.t()
  def text(text, max, _rest) when byte_size(text) <= max, do: text

  def text(text, max, rest) do
    (text |> binary_part(0, max) |> String.replace_invalid("")) <>
      "\n[cut at #{max} of #{byte_size(text)} bytes; the whole: #{rest}]"
  end

  @doc "One line per item, at most #{@listed} sharing #{@list_chars} characters, then the count of the others and `rest`, where they are read."
  @spec bullets([String.t()], String.t()) :: String.t()
  def bullets([], _rest), do: "- none\n"
  def bullets(items, rest), do: Enum.map_join(listed(items, rest), "", &"- #{&1}\n")

  @doc "As `bullets/2`, on one line."
  @spec joined([String.t()], String.t()) :: String.t()
  def joined(items, rest), do: items |> listed(rest) |> Enum.join(", ")

  defp listed(items, rest) do
    {shown, more} = Enum.split(items, @listed)
    chars = div(@list_chars, max(length(shown), 1))
    shown = Enum.map(shown, &shorten(&1, chars))
    if more == [], do: shown, else: shown ++ ["and #{length(more)} more: #{rest}"]
  end

  @doc "A closing note's JSON: as written within #{@note_bytes} bytes, else each field cut to its share."
  @spec note(map()) :: String.t()
  def note(note) do
    json = JSON.encode!(note)

    if byte_size(json) <= @note_bytes do
      json
    else
      share = div(@note_bytes, map_size(note))

      JSON.encode!(
        Map.new(note, fn {key, value} ->
          value = if is_binary(value), do: value, else: JSON.encode!(value)
          {key, text(value, share, @log)}
        end)
      )
    end
  end

  @doc "The stable-point message."
  @spec soft_message() :: String.t()
  def soft_message, do: @soft

  @doc """
  The coder's fields for `task` in `worktree` under `config`, on the
  model `entry`, with `peak` tokens of the session's budget spent.
  """
  @spec fields(Path.t(), map(), keyword(), keyword(), non_neg_integer()) :: RolePrompt.t()
  def fields(worktree, task, config, entry, peak) do
    budget = config[:session_tokens]

    %RolePrompt{
      role: if(Map.get(task, :plan), do: :planner, else: :coder),
      change: task.change,
      tasks: [task.id],
      session_tokens: budget,
      soft: round(budget * config[:soft_share]),
      left: max(budget - peak, 0),
      turns: entry[:max_turns],
      worktree: worktree,
      turn_waits: config[:turn_waits] || :deny,
      scout: Config.scout(config) != nil
    }
  end

  @doc """
  The reviewer's prompt of `change` and its `tasks`: the invocation of
  `skill`, the reviewer's fields under `config`, then `inputs`, the
  data of `coding-loop/FR-019` the reviewer cannot fetch with its tools.
  """
  @spec reviewer(keyword(), String.t(), String.t(), [String.t()], String.t(), atom()) ::
          String.t()
  def reviewer(config, skill, change, tasks, inputs, radius \\ :coupled) do
    budget = config[:session_tokens]

    RolePrompt.render(%RolePrompt{
      role: :reviewer,
      skill: skill,
      change: change,
      tasks: tasks,
      session_tokens: budget,
      soft: round(budget * config[:soft_share]),
      turns: Config.model(config, :reviewer, radius)[:max_turns],
      data: [inputs]
    })
  end

  @doc """
  A session's first prompt: the skill's invocation with the change and
  the task's number, or the built-in task text when the skill is absent,
  then the fields and the handoff.
  """
  @spec first(map()) :: String.t()
  def first(ctx),
    do:
      Enum.join(
        [
          head(ctx),
          body(ctx),
          ctx[:pack] || "",
          stall(ctx[:stall]),
          gate_red(ctx[:gate_red]),
          passing(ctx),
          check(ctx),
          rules(ctx),
          notes(ctx),
          ctx.handoff
        ],
        "\n"
      )

  @doc """
  A later task of the session's batch. A coder's fields come without the
  skill's invocation, which the session's first prompt loaded
  (`coding-loop/FR-1934`); a planner's later prompt invokes its own skill.
  """
  @spec next(map()) :: String.t()
  def next(ctx) do
    Enum.join(
      [
        later_head(ctx),
        switch(ctx[:switch]),
        body(ctx),
        ctx[:pack] || "",
        stall(ctx[:stall]),
        gate_red(ctx[:gate_red]),
        passing(ctx),
        check(ctx),
        rules(ctx),
        notes(ctx),
        findings("Start check findings", ctx.findings)
      ],
      "\n"
    )
  end

  @doc "The resume of a blocked note the runner's check sends back once (`coding-loop/FR-780`)."
  @spec blocked(RolePrompt.t(), String.t()) :: String.t()
  def blocked(fields, rule) do
    Enum.join(
      [
        RolePrompt.fixed(fields),
        "Your blocked note is not a blocker yet: #{text(rule, @output_bytes, @log)}."
      ],
      "\n"
    )
  end

  @doc "A repair: the carried findings and the coder's last answer (`coding-loop/FR-004`)."
  @spec repair(RolePrompt.t(), [map()], String.t()) :: String.t()
  def repair(fields, findings, last) do
    Enum.join(
      [
        RolePrompt.fixed(fields),
        findings("The check failed. Fix these findings", findings),
        "Your last answer:\n#{text(last || "", @note_bytes, @log)}"
      ],
      "\n"
    )
  end

  @doc "The restart's prompt: the handoff and the failure summary, no earlier turn."
  @spec restart(map(), map()) :: String.t()
  def restart(ctx, failure) do
    Enum.join(
      [
        head(ctx),
        body(ctx),
        ctx.handoff,
        "## Failure summary\n\nAn earlier session could not pass the check on this task.",
        findings("Open findings", failure.findings),
        "Files the diff changed:\n" <> bullets(failure.files, "`git status --short`"),
        "Failing steps of the last gate run:\n" <> bullets(failure.failing, @log)
      ],
      "\n"
    )
  end

  @doc "The answer to a parked task's ask (`coding-loop/FR-005`)."
  @spec answer(RolePrompt.t(), String.t(), String.t() | nil) :: String.t()
  def answer(fields, answer, file) do
    Enum.join(
      [
        RolePrompt.fixed(fields),
        "A person answered your ask.",
        if(file, do: "Change request: `#{file}`", else: ""),
        "Answer:\n#{person(answer)}"
      ],
      "\n"
    )
  end

  @doc "A person's answer as a prompt holds it."
  @spec person(String.t()) :: String.t()
  def person(answer), do: text(answer, @answer_bytes, @log)

  @doc "A `continue` after an overflow: the handoff and the partial note (`coding-loop/FR-053`)."
  @spec continue(map(), map()) :: String.t()
  def continue(ctx, note) do
    Enum.join(
      [
        head(ctx),
        body(ctx),
        ctx.handoff,
        "## Partial note of the earlier session\n\n" <> note(note),
        "The worktree holds the earlier session's diff. Continue from it."
      ],
      "\n"
    )
  end

  @doc "A `rewrite` after an overflow: the task again from the partial notes and the reason (`coding-loop/FR-053`)."
  @spec rewrite(map(), [map()], String.t()) :: String.t()
  def rewrite(ctx, notes, reason) do
    Enum.join(
      [
        head(ctx),
        body(ctx),
        ctx.handoff,
        "## Partial notes of the earlier sessions\n\n" <>
          partial_notes(notes),
        "A planner or reviewer chose to rewrite this task: #{text(reason, @output_bytes, @log)}",
        "The earlier diff and the task's stable parts are not in the worktree. Start the task again."
      ],
      "\n"
    )
  end

  @partial_notes 2

  defp partial_notes(notes) do
    {older, latest} = Enum.split(notes, -@partial_notes)
    more = if older == [], do: [], else: ["and #{length(older)} earlier notes: #{@log}"]
    Enum.join(Enum.map(latest, &note/1) ++ more, "\n")
  end

  @thin "Name on every task you write the files it touches, in backticks, and the scenario ids it proves. "

  @doc """
  The planner's split of an overflowed task (`coding-loop/FR-469`): the
  rest as open subtasks from `first` under the task's line, each within `cap`.
  """
  @spec split(RolePrompt.t(), map(), map() | nil, String.t(), pos_integer()) :: String.t()
  def split(fields, task, note, first, cap) do
    Enum.join(
      [
        RolePrompt.fixed(fields),
        "## Task #{task.id} of change #{task.change}\n\n#{task_text(task)}\n",
        "## Partial note of the earlier session\n\n" <> note(note || %{}),
        "The worktree holds the earlier session's diff of task #{task.id}. Split the rest of the task into subtasks: " <>
          "write them as new open task lines directly under its line in `openspec/changes/#{task.change}/tasks.md`, " <>
          "numbered from #{first}, each with a Verify step and a `{tokens: N}` estimate of at most #{cap}. " <>
          @thin <>
          "Change no other line and no other file."
      ],
      "\n"
    )
  end

  @doc """
  The planner turn that sizes `task` before it starts (`coding-loop/FR-1652`):
  its estimate does not fit `soft` tokens of one session, so the planner splits
  it into subtasks numbered from `first`, each estimated at most `cap`.
  """
  @spec presplit(RolePrompt.t(), map(), pos_integer(), String.t(), pos_integer()) :: String.t()
  def presplit(fields, task, soft, first, cap) do
    Enum.join(
      [
        RolePrompt.fixed(fields),
        "## Task #{task.id} of change #{task.change}\n\n#{task_text(task)}\n",
        "Task #{task.id} estimates #{task.estimate} tokens, more than the #{soft} tokens one coder session " <>
          "works in before its stable point, and it has not started. Split it into subtasks one session each can finish: " <>
          "write them as new open task lines directly under its line in `openspec/changes/#{task.change}/tasks.md`, " <>
          "numbered from #{first}, each with a Verify step and a `{tokens: N}` estimate of at most #{cap}. " <>
          @thin <>
          "Change no other line and no other file."
      ],
      "\n"
    )
  end

  @doc """
  The brief turn of `coding-loop/FR-2164`: `task` is tiered `deep` and thin, naming
  no `missing` (file path, scenario id). Before its coder starts, the planner finds
  what the task concerns and appends it to the task's text, then re-tiers it
  `standard` or keeps `deep` with `{briefed: REASON}`.
  """
  @spec brief(RolePrompt.t(), map(), [String.t()]) :: String.t()
  def brief(fields, task, missing) do
    Enum.join(
      [
        RolePrompt.fixed(fields),
        "## Brief task #{task.id} of change #{task.change}\n\n#{task_text(task)}\n",
        "Task #{task.id} is tiered `deep` and names no #{Enum.join(missing, " and no ")}. No coder has started it. " <>
          "Read the change's proposal, design and specs and the code (send the reads to the scout), then write into " <>
          "`openspec/changes/#{task.change}/tasks.md`, on task #{task.id}'s line or on new lines indented under it, " <>
          "the files it touches in backticks, the functions it changes and the scenario ids it proves. " <>
          "Keep every word the task has; add, do not reword. " <>
          "When that leaves the coder little to decide, change its `{tier: deep}` to `{tier: standard}`; " <>
          "otherwise keep `{tier: deep}` and add `{briefed: REASON}`, REASON the decision a strong model must make. " <>
          "Never write `{tier: mechanical}` or `{tier: gate}`. Change no other task, no other line and no other file, " <>
          "and commit nothing: the runner checks the edit and keeps it for the task's own commit."
      ],
      "\n"
    )
  end

  @doc """
  The merge turn of a standing setting (`coding-loop/FR-470`): resolve the
  conflicted `paths` of the merge of `base` the runner left in `worktree` and commit it.
  """
  @spec merge(RolePrompt.t(), String.t(), Path.t(), [String.t()]) :: String.t()
  def merge(fields, base, worktree, paths) do
    Enum.join(
      [
        RolePrompt.fixed(fields),
        "The base #{base} conflicts with the branch: the runner left its merge in progress " <>
          "with conflicts in #{unmerged(paths)}. Resolve these paths, stage them and commit " <>
          "the merge with `git -C #{worktree} commit --no-edit`. Change nothing else; the task's turn follows."
      ],
      "\n"
    )
  end

  @doc "The conflicted `paths` of a merge, as a prompt lists them."
  @spec unmerged([String.t()]) :: String.t()
  def unmerged(paths), do: joined(paths, "`git diff --name-only --diff-filter=U`")

  defp task_text(task),
    do: text(task.text, @task_bytes, "`mix gatehouse.openspec.task #{task.change} #{task.id}`")

  # The fields, opening with the skill's invocation when there is a skill.
  defp head(ctx), do: RolePrompt.fixed(%{ctx.fixed | skill: ctx.skill})

  defp later_head(%{fixed: %RolePrompt{role: :coder} = fixed}),
    do: RolePrompt.fixed(%{fixed | skill: nil})

  defp later_head(ctx), do: head(ctx)

  # The task's text when no skill carries it.
  defp body(%{skill: skill}) when is_binary(skill), do: ""

  defp body(ctx) do
    """
    ## Task #{ctx.task.id} of change #{ctx.task.change}

    #{task_text(ctx.task)}
    #{ctx.brief}
    """
  end

  # `coding-loop/FR-2158`: the gate command that failed on the runner and its output.
  defp gate_red(nil), do: ""

  defp gate_red(red) do
    Enum.join(
      [
        "## Gate command failed",
        "",
        "The runner ran `#{red["command"]}` for this task and it exited #{red["exit"]}:",
        "",
        "```",
        text(red["output"] || "", @output_bytes, @log),
        "```",
        "",
        "Make it pass; the task closes when it does.",
        ""
      ],
      "\n"
    )
  end

  # `coding-loop/FR-477`: an earlier loop stalled on this task; its finding
  # and the base move since, or the answer it was given (`coding-loop/FR-2152`).
  defp stall(nil), do: ""

  defp stall(%{"answer" => answer} = stall) do
    Enum.join(
      [
        "## Answer to the stall",
        "",
        text(answer, @output_bytes, @log),
        "",
        "It answers loop #{String.slice(stall["loop"], 0, 8)}, which stalled on task #{stall["task"]} with this finding:",
        "",
        text(stall["finding"] || "", @output_bytes, @log),
        ""
      ],
      "\n"
    )
  end

  defp stall(stall) do
    short = &String.slice(&1 || "", 0, 8)

    Enum.join(
      [
        "## Earlier stall",
        "",
        "Loop #{short.(stall["loop"])} stalled on task #{stall["task"]} with this finding:",
        "",
        text(stall["finding"] || "", @output_bytes, @log),
        "",
        "The base moved from #{short.(stall["base"])} to #{short.(stall["head"])} since. Check whether that cause is gone before you repeat the earlier approach.",
        ""
      ],
      "\n"
    )
  end

  defp passing(%{passed: true}),
    do:
      "The task's check already passes with nothing failing. If the task's verify step already holds, prove it with the command's output; otherwise name what is still missing, then build that part."

  defp passing(_ctx), do: ""

  # `coding-loop/FR-1982`: the coder's check is the focused run of the task's tests, else of
  # the contract tests of the requirements it names.
  defp check(ctx) do
    case tests(ctx) do
      [] ->
        "Your check: the task and its contract name no test file; run `mix lagrange.where PATH` on a file you edit and `mix lagrange.focus` the covering test it prints."

      files ->
        {files, more} = Enum.split(files, @listed)
        files = Enum.join(files, " ")
        more = if more == [], do: "", else: " The task names #{length(more)} more test files."
        "Your check: `mix test #{files}`, run as `mix lagrange.focus #{files}`.#{more}"
    end
  end

  defp tests(%{task: %{text: text}} = ctx) when is_binary(text) do
    case Regex.scan(~r{[\w./-]+_test\.exs}, text) |> List.flatten() |> Enum.uniq() do
      [] -> contract_tests(ctx, text)
      files -> files
    end
  end

  defp tests(_ctx), do: []

  defp contract_tests(%{fixed: %{worktree: wt}, task: %{change: change}}, text)
       when is_binary(wt) do
    dir = Path.join([wt, "openspec", "changes", change])

    rows =
      for name <- ["contract.yaml", "proposed/contract.yaml"],
          {:ok, body} <- [File.read(Path.join(dir, name))],
          row <- CodeIndex.contract_rows(body),
          do: row

    rows
    |> Enum.filter(fn {id, _} -> String.contains?(text, String.replace(id, ~r{/S\d+$}, "")) end)
    |> Enum.map(&elem(&1, 1))
    |> Enum.uniq()
  end

  defp contract_tests(_ctx, _text), do: []

  defp rules(%{rules: [_ | _] = rules}),
    do:
      "Gate rules that stopped coders in recent tasks; meet them in your edit. The runner runs these gates after your turn, so never run #{Enum.map_join(@runner_gates, ", ", &"`#{&1}`")}:\n" <>
        bullets(rules, @log)

  defp rules(_ctx), do: ""

  defp notes(ctx) do
    case Map.get(ctx, :notes, []) do
      [] -> ""
      notes -> "Notes for this run:\n" <> bullets(notes, @log)
    end
  end

  defp switch(nil), do: ""

  defp switch(%{change: change, branch: branch, files: files}) do
    "The worktree switched to change #{change}, branch `#{branch}`. Files that differ from the previous branch:\n" <>
      bullets(files, "`git diff --name-only @{-1} HEAD`")
  end

  @findings_shown 20
  @finding_chars 300

  defp select_findings(findings) do
    unique = Enum.uniq(findings)

    if length(unique) <= @findings_shown do
      {unique, []}
    else
      causes = Enum.uniq_by(unique, &{&1[:step], &1[:rule], &1.message, &1[:fix]})
      Enum.split(Enum.uniq(causes ++ unique), @findings_shown)
    end
  end

  @doc "How many findings a prompt lists (`coding-loop/FR-279`)."
  @spec findings_shown() :: pos_integer()
  def findings_shown, do: @findings_shown

  @doc """
  A titled list of up to `findings_shown/0` findings, distinct causes first when full, each cut to a
  line, then the count of the rest and the gate log that holds them; the
  empty string when there are none (`coding-loop/FR-279`).
  """
  @spec findings(String.t(), [map()]) :: String.t()
  def findings(_title, []), do: ""

  def findings(title, findings) do
    {shown, rest} = select_findings(findings)

    "#{title}:\n" <>
      Enum.map_join(shown, "\n", fn f ->
        place = Enum.join(Enum.reject([f.file, f.line], &is_nil/1), ":")
        fix = if f.fix, do: " (fix: #{f.fix})", else: ""
        line = "- #{place} #{f.message}"
        room = max(div(@finding_chars, 2), @finding_chars - String.length(fix))
        Progress.cut(Progress.cut(line, room) <> fix, @finding_chars)
      end) <> "\n" <> rest(rest)
  end

  @red_chars 2000
  @red_bytes 6000

  @doc """
  The red gate of task `task`'s commit `sha` for the next turn of its
  change (`coding-loop/FR-2067`): each finding's place and its failure text
  as the gate printed it, lines kept, cut at 2000 characters and, when many are listed, at
  an equal share of #{@red_bytes} bytes.
  """
  @spec red_commit(String.t(), String.t(), [map()]) :: String.t()
  def red_commit(task, sha, findings) do
    {shown, rest} = select_findings(findings)
    chars = min(@red_chars, div(@red_bytes, max(length(shown), 1)))

    "The gate on the commit of task #{task} (#{String.slice(sha, 0, 12)}) is red; fix these findings first:\n" <>
      Enum.map_join(shown, "\n", fn f ->
        place = Enum.join(Enum.reject([f.file, f.line], &is_nil/1), ":")
        fix = if f[:fix], do: " (fix: #{Progress.cut(f.fix, @finding_chars)})", else: ""
        text = f.message |> String.trim() |> String.replace("\n", "\n  ")
        "- #{place} #{shorten(text, chars)}#{fix}"
      end) <> "\n" <> rest(rest)
  end

  defp shorten(text, chars) do
    if String.length(text) <= chars,
      do: text,
      else: String.slice(text, 0, chars - 3) <> "..."
  end

  defp rest([]), do: ""

  defp rest(rest) do
    log = Enum.find_value(rest, &Map.get(&1, :log))
    where = if log, do: "; the gate log `#{log}` holds them all", else: ""
    "- and #{length(rest)} more findings#{where}\n"
  end
end
