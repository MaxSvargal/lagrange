defmodule Gatehouse.OpenSpec.TaskCommit do
  @moduledoc """
  The one task commit shape a lane and the loop's runner both write
  (`coding-loop/FR-145`, `coding-loop/FR-237`): the subject TEXT
  alone, the `Change:` and `Task:` trailers carrying the change and the task,
  then those the caller passes from `Test-Rewrite:` and `Co-Authored-By:`.

  TEXT is the first given subject of, in this order, the `subject:` option
  (`--subject` of `mix gatehouse.openspec.task_commit`), the task's
  `{subject: TEXT}` marker and the `note:` option (the loop's closing
  note): its first sentence without `{key: value}` markers, cut at a word
  boundary to 50 characters, a backticked span counting as one word, and
  never ending on an article, preposition or conjunction. With none given,
  TEXT is the change's title and the task id: the change name without a
  leading number, hyphens read as spaces, first letter capitalised, cut at
  a whole word to fit. The task's own text is never the subject. With
  `ascii: true`, as the loop's runner passes it (`coding-loop/FR-607`), a
  marker or note subject outside printable ASCII is skipped for the next
  one, and `commit/5` names each one dropped; `--subject` never passes
  it, so a lane's subject is used as given.

  `commit/5` commits what is staged with that message through git, so the
  repository's hooks run. It reads the task from the staged `tasks.md`,
  never the working tree, and refuses, naming the cause, when nothing is
  staged, when the task is not in the change's `tasks.md`, when the staged
  `tasks.md` leaves it open, or when a trailer is outside the list. A
  refused commit names `--subject` and `{subject:}` as the ways to give
  another subject.
  """

  alias Gatehouse.OpenSpec.{CaughtBy, TaskLedger, Tasks}

  @trailers ~w(Test-Rewrite Co-Authored-By)
  @text_limit 50
  @lines ["Fault-injection:", "Caught-by:"]
  @no_behavior ~r/\{no-behavior:[^}]*\}/
  @marker ~r/\{subject:\s*([^}]*?)\s*\}/
  @dangling ~w(a an the in on at of to for from by with into and or but while than as)

  @type task :: %{
          required(:id) => String.t(),
          required(:text) => String.t(),
          optional(atom()) => term()
        }

  @doc """
  The message of `task`'s commit in `change`, with `trailers` (each
  `"Key: value"`) after `Change:` and `Task:`. `task` is a task as
  `Gatehouse.OpenSpec.Tasks.line/1` reads it: its id and its first line.
  `subject:` and `note:` are the given subjects of the moduledoc. With
  `ascii: true` (the loop's runner, `coding-loop/FR-607`) a marker or note
  subject whose summary holds a character outside printable ASCII (U+0020
  to U+007E) is skipped for the next; the `subject:` option is used as
  given.
  """
  @spec message(String.t(), task(), [String.t()], keyword()) :: String.t()
  def message(change, task, trailers, opts \\ []),
    do: change |> compose(task, trailers, opts) |> elem(0)

  defp compose(change, %{id: id} = task, trailers, opts) do
    {subject, dropped} = subject_of(change, task, id, opts, @text_limit)

    {Enum.join([subject, "", "Change: #{change}", "Task: #{id}" | trailers], "\n") <> "\n",
     dropped}
  end

  defp subject(change, task, suffix, opts, limit),
    do: change |> subject_of(task, suffix, opts, limit) |> elem(0)

  defp subject_of(change, %{text: text}, suffix, opts, limit) do
    ascii = opts[:ascii] == true
    given = [{opts[:subject], false}, {marker(text), ascii}, {opts[:note], ascii}]

    Enum.reduce_while(given, {nil, []}, fn {given, filtered}, {nil, dropped} ->
      cond do
        not given?(given) -> {:cont, {nil, dropped}}
        filtered and not ascii?(summary(given, limit)) -> {:cont, {nil, dropped ++ [given]}}
        true -> {:halt, {summary(given, limit), dropped}}
      end
    end)
    |> case do
      {nil, dropped} -> {title(change, suffix, limit), dropped}
      found -> found
    end
  end

  defp ascii?(text), do: text |> String.to_charlist() |> Enum.all?(&(&1 in 0x20..0x7E))

  defp marker(text) do
    case Regex.run(@marker, text, capture: :all_but_first) do
      [given] -> given
      nil -> nil
    end
  end

  defp given?(text), do: is_binary(text) and String.trim(text) != ""

  defp title(change, suffix, limit) do
    words = change |> String.replace(~r/^\d+-/, "") |> String.split("-", trim: true)

    kept =
      words
      |> fit(limit - String.length(suffix) - 1)
      |> Enum.drop_while(&(&1 in @dangling))
      |> Enum.reverse()

    case Enum.join(kept, " ") do
      "" -> suffix
      <<first::utf8, rest::binary>> -> String.upcase(<<first::utf8>>) <> rest <> " " <> suffix
    end
  end

  defp fit(words, limit) do
    Enum.reduce_while(words, [], fn word, kept ->
      if String.length(Enum.join(Enum.reverse([word | kept]), " ")) <= limit,
        do: {:cont, [word | kept]},
        else: {:halt, kept}
    end)
  end

  defp summary(text, limit) do
    line =
      text
      |> String.split("\n", parts: 2)
      |> hd()
      |> String.replace(~r/`[^`]*`|\s*\{[^}`]*\}/, &if(&1 =~ ~r/^`/, do: &1, else: ""))

    [first] = Regex.run(~r/^(?:`[^`]*`|`(?![^`]*`)|[^`.]|\.(?!\s|$))*/, line)
    words = for [word] <- Regex.scan(~r/(?:`[^`]*`|[^\s`]+)+|`/, first), do: word
    sentence = Enum.join(words, " ")

    if String.length(sentence) <= limit do
      sentence
    else
      words
      |> fit(limit)
      |> Enum.drop_while(&(String.trim_trailing(&1, ",;:") in @dangling))
      |> case do
        [] -> String.slice(sentence, 0, limit)
        kept -> kept |> Enum.reverse() |> Enum.join(" ") |> String.trim_trailing(",;: ")
      end
    end
  end

  @doc """
  Commits what is staged in `root` as `task` of `change`. `openspec:` is
  the OpenSpec root relative to `root`, `"openspec"` by default; `env:`
  is the environment the commit runs under, so its hooks see the actor,
  as the loop's runner passes `GATEHOUSE_ACTOR=runner`, and its
  `GATEHOUSE_LOOP_RUN` adds the `Loop-Run:` trailer (`coding-loop/FR-1645`); `subject:` and
  `note:` are the given subjects of `message/4`. Returns the new commit's
  sha, or the reason nothing was committed. With `ascii:` (`message/4`)
  the result is `{:ok, sha, dropped}`, the given subjects skipped.
  """
  @spec commit(Path.t(), String.t(), String.t(), [String.t()], keyword()) ::
          {:ok, String.t()} | {:ok, String.t(), [String.t()]} | {:error, String.t()}
  def commit(root, change, task, trailers, opts \\ []) do
    tasks_md =
      Path.join([Keyword.get(opts, :openspec, "openspec"), "changes", change, "tasks.md"])

    with :ok <- trailers(trailers),
         :ok <- staged(root),
         {:ok, body} <- staged_tasks(root, change, tasks_md),
         {:ok, found} <- ticked(body, change, task) do
      env = Keyword.get(opts, :env, [])

      run_trailer =
        for {"GATEHOUSE_LOOP_RUN", run} <- env, do: "Loop-Run: " <> run

      {message, dropped} =
        compose(
          change,
          found,
          trailers ++ run_trailer,
          Keyword.take(opts, [:subject, :note, :ascii])
        )

      with {:ok, sha} <- run(root, message, env) do
        if opts[:ascii], do: {:ok, sha, dropped}, else: {:ok, sha}
      end
    end
  end

  defp ticked_message(change, [task], trailers, opts), do: message(change, task, trailers, opts)

  # Several tasks: a given subject as for one task, else the change's title
  # and `<first id> to <last id>` (`coding-loop/FR-237`).
  defp ticked_message(change, [first | _] = tasks, trailers, opts) do
    subject = subject(change, first, "#{first.id} to #{List.last(tasks).id}", opts, @text_limit)
    ids = Enum.map(tasks, &"Task: #{&1.id}")

    Enum.join([subject, "", "Change: #{change}" | ids] ++ trailers, "\n") <> "\n"
  end

  @doc """
  Commits what is staged in `root` as every task of `change` that the
  staged `tasks.md` ticks and HEAD's leaves open, with the options of
  `commit/5`. Returns the new commit's sha, or the reason nothing was
  committed.
  """
  @spec commit_ticked(Path.t(), String.t(), [String.t()], keyword()) ::
          {:ok, String.t()} | {:error, String.t()}
  def commit_ticked(root, change, trailers, opts \\ []) do
    tasks_md =
      Path.join([Keyword.get(opts, :openspec, "openspec"), "changes", change, "tasks.md"])

    with :ok <- trailers(trailers),
         :ok <- staged(root),
         {:ok, body} <- staged_tasks(root, change, tasks_md),
         {:ok, tasks} <- newly_ticked(root, body, change, tasks_md),
         :ok <- evidence(tasks),
         :ok <- caught_by(root, tasks) do
      found = Map.new(Tasks.parse(body), &{&1.id, &1})
      ordered = Enum.map(tasks, &(found[&1.key] || %{id: &1.key, text: &1.text}))
      message = ticked_message(change, ordered, trailers, Keyword.take(opts, [:subject, :note]))
      run(root, message, Keyword.get(opts, :env, []))
    end
  end

  defp newly_ticked(root, body, change, tasks_md) do
    held =
      case git(root, ["show", "HEAD:./" <> tasks_md]) do
        {:ok, head} ->
          for task <- TaskLedger.tasks(head), task.ticked?, into: MapSet.new(), do: task.key

        {:error, _} ->
          MapSet.new()
      end

    case for(
           task <- TaskLedger.tasks(body),
           task.ticked?,
           not MapSet.member?(held, task.key),
           do: task
         ) do
      [] ->
        {:error,
         "the staged tasks.md of #{change} ticks no task that HEAD leaves open; tick the tasks done and stage tasks.md"}

      tasks ->
        {:ok, tasks}
    end
  end

  defp caught_by(root, tasks) do
    case Enum.flat_map(tasks, &CaughtBy.problems(&1.key, &1.notes, root)) do
      [] -> :ok
      problems -> {:error, Enum.join(problems, "; ")}
    end
  end

  defp evidence(tasks) do
    missing =
      for task <- tasks,
          not Enum.any?([task.text | task.notes], &Regex.match?(@no_behavior, &1)),
          line <- @lines,
          not Enum.any?(task.notes, &String.starts_with?(&1, line)),
          do: "task #{task.key} has no `#{line}` line"

    case missing do
      [] ->
        :ok

      _ ->
        {:error, Enum.join(missing, "; ") <> " (verification/FR-1004); add each under its task"}
    end
  end

  defp trailers(trailers) do
    case Enum.reject(trailers, &allowed?/1) do
      [] ->
        :ok

      [bad | _] ->
        {:error,
         "trailer `#{bad}` is not one of " <>
           Enum.map_join(@trailers, ", ", &"`#{&1}:`") <> "; drop it"}
    end
  end

  defp allowed?(trailer) do
    case Regex.run(~r/^([A-Za-z-]+): \S/, trailer, capture: :all_but_first) do
      [key] -> key in @trailers
      nil -> false
    end
  end

  defp staged(root) do
    case git(root, ~w(diff --cached --name-only)) do
      {:ok, ""} -> {:error, "nothing is staged; stage the task's files and its tick in tasks.md"}
      {:ok, _} -> :ok
      error -> error
    end
  end

  defp staged_tasks(root, change, tasks_md) do
    case git(root, ["show", ":./" <> tasks_md]) do
      {:ok, body} -> {:ok, body}
      {:error, _} -> {:error, "change #{change} has no #{tasks_md} in the index"}
    end
  end

  defp ticked(body, change, task) do
    found =
      body
      |> String.split("\n")
      |> Enum.map(&Tasks.line/1)
      |> Enum.find(&match?(%{id: ^task}, &1))

    case found do
      nil ->
        {:error, "task #{task} is not a task of #{change}'s tasks.md"}

      %{box: :ticked} ->
        {:ok, found}

      %{} ->
        {:error,
         "the staged tasks.md of #{change} leaves task #{task} open; tick it and stage tasks.md"}
    end
  end

  # ⚠️ The message goes through a file under the git directory, so no shell or argument
  # quoting changes it, and the commit runs the hooks.
  defp run(root, message, env) do
    with {:ok, path} <- git(root, ~w(rev-parse --git-path TASK_COMMIT_MSG)) do
      file = Path.expand(path, root)
      File.write!(file, message)

      try do
        with {:ok, _} <- refused(git(root, ["commit", "-q", "-F", file], env)),
             {:ok, sha} <- git(root, ~w(rev-parse HEAD)),
             do: {:ok, sha}
      after
        File.rm(file)
      end
    end
  end

  defp refused({:error, reason}),
    do:
      {:error,
       reason <>
         "; if the commit-msg hook refused the subject, give another with `--subject TEXT` or a `{subject: TEXT}` marker on the task"}

  defp refused(ok), do: ok

  defp git(root, args, env \\ []) do
    case System.cmd("git", args, cd: root, env: env, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, "git #{Enum.join(args, " ")}: #{String.trim(out)}"}
    end
  end
end
