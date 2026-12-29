defmodule Lagrange.Loop.Blocked do
  @moduledoc """
  The closing note's `blocked` field: read as a kind (`coding-loop/FR-778`),
  admitted only for the waits and the escalation list (`coding-loop/FR-10017`),
  routed to a hold or an ask (`coding-loop/FR-779`), checked before the route
  (`coding-loop/FR-780`), an ask for a contract approval refused on a
  change with no contract (`coding-loop/FR-808`), a `missing_machine` note
  on an unreachable public source sent back to build on fixtures
  (`coding-loop/FR-2636`), and the holds it places lifted when what they
  wait on reaches the base. An environment fault holds its run on `env:CAUSE`,
  which lifts on the next pass, and alerts the orchestrator at `env_limit/0`
  holds of one task (`coding-loop/FR-10018`). A note's `waits_on` is a wait
  (`coding-loop/FR-10294`), a repeated stop with no edit holds on the base
  content (`coding-loop/FR-10295`), and `status` counts the holds per
  prerequisite (`coding-loop/FR-10296`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Inbox, Tasks}
  alias Lagrange.Loop.Store.Event

  @table_file Path.expand("../../../priv/hooks/blocked-kinds.tsv", __DIR__)
  @external_resource @table_file
  @table for line <- String.split(File.read!(@table_file), "\n"),
             line != "",
             not String.starts_with?(line, "#"),
             [class, name | gloss] = String.split(line, "\t"),
             do: {class, name, Enum.join(gloss)}
  @waits for {"wait", name, _} <- @table, do: name
  @escalations for {"escalation", name, _} <- @table, do: name
  @harms ~w(data_loss money security tenant_isolation irreversible)
  @harness [
    {"slot", ~r/\bslots?\b/i},
    {"seat", ~r/\bseats?\b/i},
    {"deps", ~r/\bdeps\b/i},
    {"template", ~r/\btemplates?\b/i},
    {"compile", ~r/\bcompil/i}
  ]
  @faults [
    {"permission", ~r/\bEPERM\b|\beacces\b|not owner|operation not permitted|permission denied/i},
    {"disk", ~r/\bENOSPC\b|no space left/i},
    {"tool",
     ~r/command not found|executable (file )?not found|not installed on|is not installed/i},
    {"template", ~r/\bseat template\b|\btemplate\b[^.\n]{0,40}\bfail/i},
    {"test_db",
     ~r/\bdocker (daemon|api)\b|docker\.sock|\bdocker or postgres|\btest (database|db)\b|postgres\w* test host|test template build lost its database/i}
  ]
  @template_red ~r{the test template does not build(?: at (\S+\.exs))?}
  @template_lost "test template build lost its database"
  @migration ~r{(?:[\w.-]+/)*priv/repo/\w*migrations/\d+_\w+\.exs}
  @gate ~r/gatehouse\.heavy|queued behind|heavy_run|waiting for a seat|no gate seat|seats? (is|are) busy/
  @test_file ~r/[A-Za-z0-9_\/.-]*_test\.exs/
  @task_id ~r/\d+(?:\.\d+)+/
  @change_id ~r/(?<![\w\/.-])[a-z0-9]+(?:-[a-z0-9]+)+(?![\w\/-])/

  @no_evidence "a blocked note names its evidence: the command and its output line, or the file and line"
  @declared "`test_integrity` accepts a test edit this change declares (`verification/FR-1389`): make the edit and end the turn"
  @decide "decide with the best practice and record it: KIND is not on the escalation list (#{Enum.join(@escalations, ", ")}); take the choice the specs, the design or best practice give, write it with its source in the closing note, finish the task and end the turn; the runner gates the tree"
  @no_contract "this change has no contract and no resources; there is nothing to approve"
  @live_source "an unreachable public source is not a missing machine (`coding-loop/FR-2636`): build on fixtures made from its published schemas or documents, mark the live part of the task `{later: TARGET live check HOST}`, TARGET the open change or the doc it moves to, and end the turn"
  @network ~r/curl: \((?:5|6|7|28|35|52|56|60)\)|could not resolve host|name or service not known|temporary failure in name resolution|nxdomain|connection (?:refused|reset|timed out)|operation timed out|network is unreachable|no route to host|ssl_connect|ssl_error|tls handshake|handshake failure|econnrefused|econnreset|etimedout/i
  @host ~r/(?<![\w.@-])(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}(?![\w-])/i
  @ipv4 ~r/(?<![\d.])\d{1,3}(?:\.\d{1,3}){3}(?![\d.])/
  @file_ext ~w(ex exs md yaml yml json js ts sh txt log lock heex sql toml conf env py rb go rs)
  @gtld ~w(com net org io dev app gov edu info biz cloud ai co me site online tech xyz eu int)

  @type t :: %{
          kind: String.t(),
          on: String.t() | nil,
          evidence: String.t() | nil,
          text: String.t() | nil
        }

  @doc "The kinds a coder may name: the two waits and the escalation list."
  @spec kinds() :: [String.t()]
  def kinds, do: @waits ++ @escalations

  @doc false
  @spec table() :: [{String.t(), String.t(), String.t()}]
  def table, do: @table

  @doc """
  The kinds of `class` (`:wait` or `:escalation`) as the coder prompt names
  them, or with `:never` what is never a blocker, from `priv/hooks/blocked-kinds.tsv`.
  """
  @spec listed(:wait | :escalation | :never) :: String.t()
  def listed(:never) do
    [last | rest] = Enum.reverse(for {"never", _, gloss} <- @table, do: gloss)
    Enum.join(Enum.reverse(rest), ", ") <> ", and " <> last
  end

  def listed(class) do
    class = to_string(class)

    [last | rest] =
      Enum.reverse(
        for {^class, name, gloss} <- @table,
            do: "`#{name}`" <> if(gloss == "", do: "", else: " (#{gloss})")
      )

    Enum.join(Enum.reverse(rest), ", ") <> " or " <> last
  end

  @doc """
  The note's `blocked` as `%{kind, on, evidence, text}`, or nil when it sets
  none. A string, from a session started before the object, is kind
  `unclassified` with that text. A note with no `blocked` that names its
  unready prerequisite in `waits_on` reads as that wait
  (`coding-loop/FR-10294`): a task id or `CHANGE#ID` as `waits_on_task`,
  anything else as `waits_on_change`.
  """
  @spec read(map() | nil) :: t() | nil
  def read(note), do: blocked(note) || waits_on(note)

  defp waits_on(%{"waits_on" => on} = note) when is_binary(on) do
    case String.trim(on) do
      "" ->
        nil

      on ->
        kind = if on =~ ~r/(^|#)\d+(\.\d+)+$/, do: "waits_on_task", else: "waits_on_change"
        %{kind: kind, on: on, evidence: "waits_on: " <> on, text: field(note["not_done"])}
    end
  end

  defp waits_on(_note), do: nil

  defp blocked(%{"blocked" => text}) when is_binary(text) do
    case String.trim(text) do
      "" -> nil
      text -> %{kind: "unclassified", on: nil, evidence: nil, text: text}
    end
  end

  defp blocked(%{"blocked" => %{} = b}) do
    kind = if is_binary(b["kind"]) and b["kind"] != "", do: b["kind"], else: "unclassified"

    read = %{
      kind: kind,
      on: field(b["on"]),
      evidence: field(b["evidence"]),
      text: field(b["text"])
    }

    if kind == "unclassified" and is_nil(read.text), do: nil, else: read
  end

  defp blocked(_note), do: nil

  defp field(v) when is_binary(v) do
    case String.trim(v) do
      "" -> nil
      v -> v
    end
  end

  defp field(_v), do: nil

  @doc """
  The hold a wait places, or nil when the note asks: `after:TASK`, or
  `after:CHANGE TASK` when the wait names another change's task, and
  `change:NAME`, each read out of the coder's free text; `env:CAUSE` for an
  escalation `harness_cause/1` names; a `no_edit` stop's `base:` hold as it
  stands.
  """
  @spec hold(t()) :: String.t() | nil
  def hold(%{kind: "waits_on_task", on: on}) when is_binary(on) do
    case task_wait(on) do
      {nil, id} -> "after:" <> id
      {change, id} -> "after:#{change} #{id}"
    end
  end

  def hold(%{kind: "waits_on_change", on: on}) when is_binary(on),
    do: "change:" <> change_wait(on)

  def hold(%{kind: "no_edit", on: "base:" <> _ = on}), do: on

  def hold(b), do: if(cause = harness_cause(b), do: "env:" <> cause)

  @doc """
  The harness cause an escalation names that is no harm to a person
  (`coding-loop/FR-10182`): `slot`, `seat`, `deps`, `template` or `compile`
  in its text, `on` or evidence, else nil. The run holds on `env:CAUSE`, which
  the next pass retries, and never asks the person.
  """
  @spec harness_cause(t()) :: String.t() | nil
  def harness_cause(%{kind: kind}) when kind in @waits or kind in @harms, do: nil

  def harness_cause(b) do
    text = [b.text, b.on, b.evidence] |> Enum.reject(&is_nil/1) |> Enum.join(" ")

    if template_red(text),
      do: nil,
      else:
        env_fault(text) ||
          Enum.find_value(@harness, fn {cause, re} -> if text =~ re, do: cause end)
  end

  @doc """
  The machine fault `text` names (`coding-loop/FR-10195`): `permission`
  (EPERM, "not owner"), `disk` (ENOSPC), `tool` (a missing command),
  `template` (a seat template failure) or `test_db` (a docker daemon or test
  database, which `mix lagrange.focus` reaches on a seat), else nil.
  """
  @spec env_fault(String.t() | nil) :: String.t() | nil
  def env_fault(text) when is_binary(text),
    do:
      if(template_red(text),
        do: nil,
        else: Enum.find_value(@faults, fn {cause, re} -> if text =~ re, do: cause end)
      )

  def env_fault(_text), do: nil

  @doc """
  The migration a test template that does not build names in `text`, by the kit's line
  or a migration path beside the word template
  (`coding-loop/FR-10242`), `"migrations"` when it names none, else nil: a red of the
  tree, never an environment fault.
  """
  @spec template_red(String.t() | nil) :: String.t() | nil
  def template_red(text) when is_binary(text) do
    migration = with [file] <- Regex.run(@migration, text), do: file

    case Regex.run(@template_red, text) do
      [_, file] -> file
      [_] -> migration || "migrations"
      nil -> if text =~ ~r/\btemplate\b/i and not (text =~ @template_lost), do: migration
    end
  end

  def template_red(_text), do: nil

  defp task_wait(on) do
    case {Regex.run(~r/^([\w.-]+)#(\d+(?:\.\d+)+)$/, on), Regex.scan(@task_id, on)} do
      {[_, change, id], _} -> {change, id}
      {nil, []} -> {nil, on}
      {nil, ids} -> {List.first(Regex.run(@change_id, on) || []), ids |> List.last() |> hd()}
    end
  end

  defp change_wait(on) do
    case Regex.run(~r/^[a-z0-9][a-z0-9-]*/, on) do
      [name] -> name
      nil -> on
    end
  end

  @doc "The ask a note that is not a wait parks with."
  @spec ask(String.t(), t()) :: String.t()
  def ask(task, %{kind: "unclassified", text: text}), do: "blocked: task #{task}: #{text}"

  def ask(task, b),
    do:
      "blocked: task #{task}: #{b.kind}: #{b.text || b.on || "no text"} (evidence: #{b.evidence || "none"})"

  @doc """
  The check of `coding-loop/FR-780` and `coding-loop/FR-10017` on a note's
  `blocked`, first match wins: `:gate` judges the turn as finished,
  `{:decide, line}` refuses a kind off the escalation list and sends the
  session back with `line`, `{:resume, line}` sends it back with `line`,
  `{:ask, line}` parks it with an ask quoting `line`, `:route` routes the
  note. A test template that does not build is gated (`coding-loop/FR-10242`). `wt` is the run's worktree on its branch, `change` its change.
  """
  @spec check(t() | nil, Path.t(), String.t()) ::
          {:resume, String.t()} | {:decide, String.t()} | {:ask, String.t()} | :gate | :route
  def check(nil, _wt, _change), do: :route

  def check(b, wt, change) do
    cond do
      is_binary(b.evidence) and b.evidence =~ @gate ->
        :gate

      template_red(Enum.join(Enum.reject([b.text, b.on, b.evidence], &is_nil/1), " ")) ->
        :gate

      host = b.kind == "missing_machine" && is_binary(b.evidence) && public_source(b) ->
        {:resume, String.replace(@live_source, "HOST", host)}

      b.kind == "missing_machine" ->
        :gate

      not admitted?(b.kind) ->
        if is_binary(b.evidence) and declared_edit?(b.evidence, wt, change),
          do: {:decide, @declared},
          else: {:decide, String.replace(@decide, "KIND", "`#{b.kind}`")}

      is_nil(b.evidence) ->
        {:resume, @no_evidence}

      true ->
        here(b, wt, change)
    end
  end

  # `coding-loop/FR-10017`: a wait or an escalation.
  defp admitted?(kind), do: kind in @waits or kind in @escalations

  @doc """
  The reason a note's `blocked` that asks to approve, reapprove or amend a
  contract is refused when `change` has no contract and no resources
  (`coding-loop/FR-808`), or nil.
  """
  @spec contract_ask(t() | nil, Path.t(), String.t()) :: String.t() | nil
  def contract_ask(nil, _wt, _change), do: nil

  def contract_ask(b, wt, change) do
    text = [b.text, b.on, b.evidence] |> Enum.reject(&is_nil/1) |> Enum.join(" ")

    if text =~ ~r/\bcontract/i and text =~ ~r/\b(re)?approv|\bamend/i and
         Tasks.contract_state(wt, change) != :present and Tasks.resources(wt, change) == [],
       do: @no_contract
  end

  # `coding-loop/FR-2636`: the first public host name a network failure names,
  # when the note names no address, `localhost` nor an ssh connection.
  defp public_source(b) do
    text = Enum.join([b.on, b.text, b.evidence] |> Enum.reject(&is_nil/1), " ")
    hosts = for [h] <- Regex.scan(@host, text), public?(h), do: String.downcase(h)

    with true <- Regex.match?(@network, b.evidence),
         false <- Regex.match?(@ipv4, text),
         false <- text =~ ~r/\blocalhost\b|\bssh\b/i,
         [host | _] <- hosts do
      host
    else
      _ -> nil
    end
  end

  defp public?(name) do
    tld = name |> String.split(".") |> List.last() |> String.downcase()
    tld not in @file_ext and (byte_size(tld) == 2 or tld in @gtld)
  end

  defp here(%{kind: "waits_on_task", on: on}, wt, change) when is_binary(on) do
    {named, id} = task_wait(on)

    case task_commit(wt, "HEAD", named || change, id) do
      nil when named in [nil, change] -> elsewhere(wt, change, id)
      nil -> :route
      sha -> {:resume, "task #{id} is on this branch at #{String.slice(sha, 0, 7)}"}
    end
  end

  defp here(_b, _wt, _change), do: :route

  defp elsewhere(wt, change, id) do
    with {:ok, out} <-
           Git.run(wt, ["for-each-ref", "--format=%(refname:short)", "refs/heads/loop/#{change}/"]),
         {branch, sha} <-
           out
           |> String.split("\n", trim: true)
           |> Enum.find_value(&if sha = task_commit(wt, &1, change, id), do: {&1, sha}) do
      {:ask,
       "task #{id} of #{change} is committed at #{String.slice(sha, 0, 7)} only on #{branch}, " <>
         "which has not landed; a hold on it would not lift"}
    else
      _ -> :route
    end
  end

  defp declared_tests("tasks.md", text), do: List.flatten(Regex.scan(@test_file, text))

  defp declared_tests(_contract, text) do
    case Gatehouse.OpenSpec.Contract.parse(text) do
      {:ok, contract} -> Enum.map(contract.scenarios, & &1.test)
      {:error, _} -> []
    end
  end

  defp declared_edit?(evidence, wt, change) do
    if String.contains?(evidence, "test_integrity") do
      named = Regex.scan(@test_file, evidence) |> List.flatten()

      declared =
        for file <- ["tasks.md", "contract.yaml", "proposed/contract.yaml"],
            {:ok, text} <- [File.read(Path.join([wt, "openspec", "changes", change, file]))],
            path <- declared_tests(file, text),
            do: path

      Enum.any?(named, fn n ->
        Enum.any?(
          declared,
          &(&1 == n or String.ends_with?(&1, "/" <> n) or String.ends_with?(n, "/" <> &1))
        )
      end)
    else
      false
    end
  end

  @doc "The commit of `change`'s task `id` reachable from `ref` in `dir`, or nil."
  @spec task_commit(Path.t(), String.t(), String.t(), String.t()) :: String.t() | nil
  def task_commit(dir, ref, change, id) do
    args = [
      "log",
      "-1",
      "--format=%H",
      "--all-match",
      "--grep=^Change: #{change}$",
      "--grep=^Task: #{String.replace(id, ".", "\\.")}$",
      ref
    ]

    case Git.run(dir, args) do
      {:ok, out} -> if String.trim(out) == "", do: nil, else: String.trim(out)
      _ -> nil
    end
  end

  @doc "Whether the hold `target` of a run of `change` lifts at `commit` of `root`."
  @spec lifted?(Path.t(), String.t(), String.t(), String.t()) :: boolean()
  def lifted?(root, commit, change, "after:" <> on) do
    {named, id} = task_wait(on)
    task_commit(root, commit, named || change, id) != nil
  end

  def lifted?(root, commit, _change, "change:" <> on) do
    name = change_wait(on)
    archived?(root, commit, name) or landed?(root, commit, name)
  end

  def lifted?(root, _commit, _change, "load:" <> dir),
    do: Lagrange.Loop.LoadAdmission.lifted?(dir, root: root)

  def lifted?(_root, _commit, _change, "env:" <> _cause), do: true

  def lifted?(root, commit, _change, "base:" <> held) do
    [digest | paths] = String.split(held, " ", trim: true)
    content(root, commit, paths) not in [digest, nil]
  end

  def lifted?(_root, _commit, _change, _target), do: false

  @doc """
  The hold of a run whose turn stopped with no edit on the base content of
  its last such stop (`coding-loop/FR-10295`): `base:DIGEST PATH...`, DIGEST
  the content of `paths` at `ref` of `dir`, or of its whole tree when the
  task names no path. Nil when git cannot read it.
  """
  @spec base_hold(Path.t(), String.t(), [String.t()]) :: String.t() | nil
  def base_hold(dir, ref, paths) do
    if digest = content(dir, ref, paths), do: Enum.join(["base:" <> digest | paths], " ")
  end

  defp content(dir, ref, []), do: digest(Git.run(dir, ["rev-parse", ref <> "^{tree}"]))
  defp content(dir, ref, paths), do: digest(Git.run(dir, ["ls-tree", "-r", ref, "--" | paths]))

  defp digest({:ok, out}),
    do: :crypto.hash(:sha256, out) |> Base.encode16(case: :lower) |> binary_part(0, 12)

  defp digest(_failed), do: nil

  @doc """
  Whether the last `stopped` event of task `id` of `change` in `root` made
  no edit on the base content `hold` (`coding-loop/FR-10295`).
  """
  @spec repeat?(Path.t(), String.t(), String.t(), String.t() | nil) :: boolean()
  def repeat?(_root, _change, _id, nil), do: false

  def repeat?(root, change, id, hold) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "stopped" and change == ^change and task == ^id)
    |> Ash.Query.sort([inserted_at: :desc, seq: :desc], prepend?: true)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
    |> case do
      %{data: %{"edited" => false, "base_hold" => ^hold}} -> true
      _ -> false
    end
  end

  @doc "How many environment holds of one task alert the orchestrator (`coding-loop/FR-10018`)."
  @spec env_limit() :: pos_integer()
  def env_limit, do: 3

  @doc "The environment holds task `id` of `change` met in `root`."
  @spec env_holds(Path.t(), String.t(), String.t()) :: non_neg_integer()
  def env_holds(root, change, id) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      kind == "verdict" and change == ^change and task == ^id and
        fragment("?->>'blocked_kind'", data) == "environment"
    )
    |> Ash.count!()
  end

  @doc "Whether `commit` of `root` holds change `name` under `openspec/changes/archive/`."
  @spec archived?(Path.t(), String.t(), String.t()) :: boolean()
  def archived?(root, commit, name) do
    case Git.run(root, ["ls-tree", "--name-only", commit, "openspec/changes/archive/"]) do
      {:ok, out} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.any?(&(Path.basename(&1) == name or String.ends_with?(&1, "-" <> name)))

      _ ->
        false
    end
  end

  # Landed, not yet archived: the base's tasks.md of `name` ticks every task
  # that is not deferred (`coding-loop/FR-2635`).
  defp landed?(root, commit, name) do
    case Git.run(root, ["show", "#{commit}:openspec/changes/#{name}/tasks.md"]) do
      {:ok, text} -> all_ticked?(text)
      _ -> false
    end
  end

  # `coding-loop/FR-2045`: through the one reader, so an open or in-progress
  # task at any indent keeps the change unlanded.
  defp all_ticked?(text),
    do: text |> Gatehouse.OpenSpec.Tasks.parse() |> Gatehouse.OpenSpec.DependencyMet.finished?()

  @doc """
  The waits of `tasks` still unmet (`coding-loop/FR-10400`): `{change, id}` to
  the `after:` or `change:` hold of the task's last `held` verdict in `root`,
  met neither at `base` nor on the `HEAD` of `dir`. A withdrawal of its run
  after it reads the hold again (`coding-loop/FR-10469`).
  """
  @spec unmet(Path.t(), Path.t(), String.t(), [map()]) :: %{
          {String.t(), String.t()} => String.t()
        }
  def unmet(_root, _dir, _base, []), do: %{}

  def unmet(root, dir, base, tasks) do
    changes = tasks |> Enum.map(& &1.change) |> Enum.uniq()
    ids = tasks |> Enum.map(& &1.id) |> Enum.uniq()

    waits =
      for %{change: change, task: id, data: %{"hold" => hold}} <- last_holds(root, changes, ids),
          waits?(hold),
          do: {{change, id}, hold}

    refs = if waits == [], do: [], else: commits(dir, [base, "HEAD"])
    met = if Enum.any?(waits, &after?/1), do: task_commits(dir, refs), else: MapSet.new()

    for {{change, _id}, hold} = wait <- waits,
        not met?(
          hold,
          change,
          met,
          &Enum.any?(refs, fn ref -> lifted?(dir, ref, change, &1) end)
        ),
        into: %{},
        do: wait
  end

  defp last_holds(root, changes, ids) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(
      change in ^changes and task in ^ids and
        ((kind == "verdict" and fragment("?->>'verdict'", data) == "held") or
           (kind == "skipped" and not is_nil(fragment("?->>'withdrawn'", data))))
    )
    |> Ash.Query.distinct([:change, :task])
    |> Ash.Query.distinct_sort(inserted_at: :desc, seq: :desc)
    |> Ash.read!()
  end

  defp commits(dir, refs),
    do: refs |> Enum.map(&(Git.commit(dir, &1) || &1)) |> Enum.uniq()

  defp after?({_task, "after:" <> _}), do: true
  defp after?(_wait), do: false

  defp met?("after:" <> on, change, met, _lifted?) do
    {named, id} = task_wait(on)
    MapSet.member?(met, {named || change, id})
  end

  defp met?(hold, _change, _met, lifted?), do: lifted?.(hold)

  # The `{change, task}` of every task commit `refs` reach: one walk of the
  # history for any number of waits, where `task_commit/4` walks it for each.
  defp task_commits(dir, refs) do
    case Git.run(dir, ["log", "--format=%x00%B", "--grep=^Task: " | refs]) do
      {:ok, out} ->
        for body <- String.split(out, "\0", trim: true),
            [_, change] <- Regex.scan(~r/^Change: (.*)$/m, body),
            [_, id] <- Regex.scan(~r/^Task: (.*)$/m, body),
            into: MapSet.new(),
            do: {change, id}

      _ ->
        MapSet.new()
    end
  end

  defp waits?("after:" <> _), do: true
  defp waits?("change:" <> _), do: true
  defp waits?(_hold), do: false

  @doc "The waiting runs of `root` a blocked note holds, each with its hold's `verdict` event data."
  @spec held(Path.t()) :: [{struct(), map()}]
  def held(root) do
    for run <- Inbox.waiting(root),
        is_nil(run.ask),
        data = last_verdict(root, run),
        data["verdict"] == "held",
        do: {run, data}
  end

  defp last_verdict(root, run) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(task_run_id == ^run.id and kind == "verdict")
    |> Ash.Query.sort([inserted_at: :desc, seq: :desc], prepend?: true)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
    |> case do
      %{data: data, inserted_at: at} -> Map.put(data, "held_at", at)
      nil -> %{}
    end
  end

  @doc "The held runs of `change` in `root` whose hold is another change, by task id: `{holder, run}`."
  @spec change_holds(Path.t(), String.t()) :: %{String.t() => {String.t(), struct()}}
  def change_holds(root, change) do
    for {%{change: ^change} = run, %{"hold" => "change:" <> on}} <- held(root),
        into: %{},
        do: {run.task, {change_wait(on), run}}
  end

  @doc """
  Ends each held run of `root` whose hold lifts at `commit`, so its change
  starts again with no answer, and each run held on a change whose pins or
  cited files moved on the base since the hold (`coding-loop/FR-10469`), so
  its coder reads its evidence again and goes on or restates the hold. The
  lifted runs.
  """
  @spec lift(Path.t(), String.t()) :: [struct()]
  def lift(root, commit, opts \\ []) do
    for {run, %{"hold" => hold} = data} <- held(root),
        reason = reason(root, commit, run.change, data, opts[:known]),
        do: Inbox.withdraw_run(root, run, "the hold #{hold} #{reason}")
  end

  @reread "is read again: "

  @doc "Whether `reason` is `lift/3`'s for a hold it has read again."
  @spec reread?(String.t()) :: boolean()
  def reread?(reason), do: reason =~ ~r/\Athe hold \S+ #{@reread}/

  @doc "Reads for `lift/3` with `known: true` what `commit` says of each hold."
  @spec read(Path.t(), String.t()) :: :ok
  def read(root, commit) do
    for {run, data} <- held(root), do: reason(root, commit, run.change, data, false)
    :ok
  end

  # Only a lift read at a commit id is kept: a ref moves, and a "not yet" may be git failing.
  defp reason(root, commit, change, data, known?) do
    key = {__MODULE__, root}
    hold = {change, data["hold"], data["held_at"], data["evidence"]}

    case :persistent_term.get(key, nil) do
      {^commit, %{^hold => reason}} ->
        reason

      _ when known? ->
        nil

      kept ->
        reason = lift_reason(root, commit, change, data)

        if reason && commit =~ ~r/\A[0-9a-f]{40}\z/ do
          answers = with {^commit, answers} <- kept, do: answers, else: (_ -> %{})
          :persistent_term.put(key, {commit, Map.put(answers, hold, reason)})
        end

        reason
    end
  end

  defp lift_reason(root, commit, change, %{"hold" => hold} = data) do
    cond do
      lifted?(root, commit, change, hold) -> "lifted"
      path = moved_since(root, commit, data) -> @reread <> "#{path} moved on the base"
      true -> nil
    end
  end

  @pins ~w(mix.lock)
  @cited ~r{[\w.-]+/[\w./-]*\w|[\w-]+\.(?:ex|exs|lock|md|yaml|yml|json|toml)\b}

  defp moved_since(root, commit, %{"hold" => "change:" <> _, "held_at" => %DateTime{} = at} = d) do
    paths = Enum.uniq(@pins ++ List.flatten(Regex.scan(@cited, d["evidence"] || "")))

    with {:ok, out} <- Git.run(root, ["log", "-1", "--format=%cI %H", commit, "--" | paths]),
         [stamp, sha] <- String.split(String.trim(out), " "),
         {:ok, moved, _} <- DateTime.from_iso8601(stamp),
         true <- DateTime.compare(moved, DateTime.truncate(at, :second)) != :lt,
         {:ok, names} <- Git.run(root, ["show", "--format=", "--name-only", sha, "--" | paths]) do
      names |> String.split("\n", trim: true) |> List.first()
    else
      _ -> nil
    end
  end

  defp moved_since(_root, _commit, _data), do: nil

  @doc """
  One line per prerequisite the held runs of `root` wait on, with their
  count, for `status` (`coding-loop/FR-10296`).
  """
  @spec lines(Path.t()) :: [String.t()]
  def lines(root) do
    root
    |> held()
    |> Enum.group_by(fn {run, data} -> prerequisite(run.change, data["hold"]) end)
    |> Enum.sort()
    |> Enum.map(fn {on, [{_, data} | _] = held} ->
      runs = Enum.map_join(held, ", ", fn {run, _} -> "#{run.change} #{run.task}" end)

      "  #{on}: #{length(held)} held (#{runs}; #{data["blocked_kind"]}: #{data["evidence"]}); " <>
        "lifts itself"
    end)
  end

  defp prerequisite(change, "after:" <> on) do
    {named, id} = task_wait(on)
    "task #{named || change}##{id} ticked on the base"
  end

  defp prerequisite(_change, "change:" <> on), do: "change #{change_wait(on)} landed"

  defp prerequisite(_change, "base:" <> held) do
    case String.split(held, " ", trim: true) do
      [_digest] -> "the base moves"
      [_digest | paths] -> "the base changes #{Enum.join(paths, ", ")}"
    end
  end

  defp prerequisite(_change, hold), do: hold

  @doc """
  Per date of `dates`, then for all of them, the `blocked` figure: the count
  of blocked notes per kind among the `verdict` events of `events`.
  """
  @spec days([Date.t()], [struct()]) :: [map()]
  def days(dates, events) do
    kinds =
      for %{kind: "verdict", data: %{"blocked_kind" => kind}} = e <- events,
          do: {DateTime.to_date(e.inserted_at), kind}

    count = fn pick ->
      for {d, k} <- kinds, pick.(d), reduce: %{}, do: (acc -> Map.update(acc, k, 1, &(&1 + 1)))
    end

    Enum.map(dates, fn d -> %{"blocked" => count.(&(&1 == d))} end) ++
      [%{"blocked" => count.(&(&1 in dates))}]
  end
end
