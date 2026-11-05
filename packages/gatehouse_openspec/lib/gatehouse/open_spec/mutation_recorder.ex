defmodule Gatehouse.OpenSpec.MutationRecorder do
  @moduledoc """
  Writes what a mutation run found into a change's `tasks.md`
  (`verification/FR-025`, `verification/FR-026`): a killed mutant's
  `Fault-injection:`/`Caught-by:` pair (`--record CHANGE/TASK`), an accepted
  survivor (`--accept CHANGE/TASK --mutant ID --reason TEXT`), or each
  survivor as an open task (`--to-task CHANGE`).
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Mutation.Recorder

  alias Gatehouse.Mutation.{Mutant, Report}

  @section ~r/^## (?<n>\d+)\.\s+(?<title>.*)$/
  @survivors "Survivors"

  @impl true
  def validate(flags) do
    cond do
      flags[:accept] && !(flags[:mutant] && flags[:reason]) ->
        {:error, "--accept needs --mutant and --reason"}

      bad = Enum.find([:record, :accept], &(flags[&1] && !String.contains?(flags[&1], "/"))) ->
        {:error, "--#{bad} takes CHANGE/TASK, got #{inspect(flags[bad])}"}

      true ->
        :ok
    end
  end

  @impl true
  def record(%Report{root: root, mutants: mutants}, flags) do
    dir = Gatehouse.OpenSpec.settings(root)[:root]

    if target = flags[:record] do
      {path, task} = target!(root, dir, target)

      chosen =
        if id = flags[:mutant],
          do: Enum.find(mutants, &(&1.id == id)),
          else:
            mutants
            |> Enum.filter(&(&1.outcome == :killed and &1.caught_by))
            |> Enum.sort_by(&{&1.file, &1.line})
            |> List.first()

      result = if chosen, do: write(path, task, chosen), else: {:error, :not_killed}
      say("record #{target}", result)
    end

    if target = flags[:accept] do
      {path, task} = target!(root, dir, target)
      chosen = Enum.find(mutants, &(&1.id == flags[:mutant]))

      result =
        if chosen,
          do: accept(path, task, chosen, flags[:reason]),
          else: {:error, :no_mutant}

      say("accept #{target}", result)
    end

    if change = flags[:to_task] do
      path = Path.join([root, dir, "changes", change, "tasks.md"])
      mutate = Gatehouse.OpenSpec.settings(root)[:mutate]

      for m <- mutants, m.outcome == :survived do
        {:ok, id} = to_task(path, m, mutate)
        Mix.shell().info("#{change}: task #{id} for #{m.id}")
      end
    end

    :ok
  end

  defp target!(root, dir, target) do
    [change, task] = String.split(target, "/", parts: 2)
    path = Path.join([root, dir, "changes", change, "tasks.md"])
    if !File.regular?(path), do: Mix.raise("mutate: no tasks.md at #{path}")
    {path, task}
  end

  defp say(what, :ok), do: Mix.shell().info("#{what}: written")
  defp say(what, {:error, reason}), do: Mix.shell().error("#{what}: #{reason}")

  @doc "Writes, or replaces, the record of a killed mutant under `task_id`."
  @spec write(Path.t(), String.t(), Mutant.t()) :: :ok | {:error, :not_killed | :no_task}
  def write(_path, _task_id, %Mutant{caught_by: nil}), do: {:error, :not_killed}

  def write(path, task_id, %Mutant{outcome: :killed} = m) do
    record = [
      "  Fault-injection: #{m.file} -- #{edit(m)}, line #{m.line}",
      "  Caught-by: #{m.caught_by.file}:#{m.caught_by.line} -- \"#{m.caught_by.test}\""
    ]

    update_block(path, task_id, fn lines ->
      kept =
        Enum.reject(
          lines,
          &(record_line?(&1, "Fault-injection:") or record_line?(&1, "Caught-by:"))
        )

      insert_after_indented(kept, record)
    end)
  end

  def write(_path, _task_id, %Mutant{}), do: {:error, :not_killed}

  @doc "Accepts a survivor under `task_id`; a blank reason is refused."
  @spec accept(Path.t(), String.t(), Mutant.t(), String.t()) ::
          :ok | {:error, :reason_required | :no_task}
  def accept(path, task_id, %Mutant{} = m, reason) do
    if String.trim(reason || "") == "" do
      {:error, :reason_required}
    else
      line = "  Survivor-accepted: #{m.file}:#{m.line} -- #{edit(m)} -- #{String.trim(reason)}"
      update_block(path, task_id, &insert_after_indented(&1, [line]))
    end
  end

  @doc "Appends an open task to kill the survivor, under a `Survivors` section."
  @spec to_task(Path.t(), Mutant.t(), String.t()) :: {:ok, String.t()}
  def to_task(path, %Mutant{} = m, mutate \\ "mix gatehouse.mutate") do
    lines = path |> File.read!() |> String.split("\n")

    text =
      "Kill the survivor at #{Gatehouse.Mutation.format(m)}. Verify: #{mutate} --function #{Mutant.mfa(m)} kills it."

    {lines, id} =
      case Enum.find_index(lines, &survivors_heading?/1) do
        nil ->
          n = (lines |> Enum.flat_map(&section_number/1) |> Enum.max(fn -> 0 end)) + 1
          id = "#{n}.1"
          body = lines |> Enum.reverse() |> Enum.drop_while(&(&1 == "")) |> Enum.reverse()
          {body ++ ["", "## #{n}. #{@survivors}", "", "- [ ] #{id} #{text}", ""], id}

        at ->
          [n] = section_number(Enum.at(lines, at))
          {before, [heading | rest]} = Enum.split(lines, at)
          {section, after_section} = Enum.split_while(rest, &(not String.starts_with?(&1, "## ")))
          count = Enum.count(section, &numbered_task?/1)
          id = "#{n}.#{count + 1}"
          section = section |> Enum.reverse() |> Enum.drop_while(&(&1 == "")) |> Enum.reverse()
          {before ++ [heading | section] ++ ["- [ ] #{id} #{text}", ""] ++ after_section, id}
      end

    File.write!(path, Enum.join(lines, "\n"))
    {:ok, id}
  end

  defp edit(m), do: "#{m.operator} `#{m.from}` -> `#{m.to}` in #{Mutant.mfa(m)}"

  defp record_line?(line, key), do: line |> String.trim_leading() |> String.starts_with?(key)

  defp survivors_heading?(line) do
    case Regex.named_captures(@section, line) do
      %{"title" => title} -> String.trim(title) == @survivors
      nil -> false
    end
  end

  defp section_number(line) do
    case Regex.named_captures(@section, line) do
      %{"n" => n} -> [String.to_integer(n)]
      nil -> []
    end
  end

  defp insert_after_indented(lines, new) do
    last = lines |> Enum.with_index() |> Enum.filter(fn {l, _} -> indented?(l) end) |> List.last()
    at = if last, do: elem(last, 1) + 1, else: 0
    List.insert_at(lines, at, new) |> List.flatten()
  end

  defp indented?(line), do: line != "" and String.match?(line, ~r/^\s+\S/)

  defp update_block(path, task_id, fun) do
    lines = path |> File.read!() |> String.split("\n")

    case Enum.find_index(lines, &task?(&1, task_id)) do
      nil ->
        {:error, :no_task}

      at ->
        {before, [head | rest]} = Enum.split(lines, at)
        {block, after_block} = Enum.split_while(rest, &(not boundary?(&1)))
        File.write!(path, Enum.join(before ++ [head | fun.(block)] ++ after_block, "\n"))
        :ok
    end
  end

  defp task?(line, task_id) do
    case Gatehouse.OpenSpec.Tasks.line(line) do
      %{box: box, id: ^task_id} when box != :in_progress -> true
      _ -> false
    end
  end

  defp numbered_task?(line) do
    case Gatehouse.OpenSpec.Tasks.line(line) do
      %{box: box, id: id} when box != :in_progress and is_binary(id) -> true
      _ -> false
    end
  end

  defp boundary?(line), do: numbered_task?(line) or String.starts_with?(line, "#")
end
