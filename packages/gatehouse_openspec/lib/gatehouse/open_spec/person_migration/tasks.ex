defmodule Gatehouse.OpenSpec.PersonMigration.Tasks do
  @moduledoc """
  A change's legacy task markers brought to `{person: person/<file>}`
  (`verification/FR-1122`): an `(attended)` lead or heading, an
  `{operator:}` marker, a free `{person:}` text, a `Needs-person:` note and
  a product's own marker from `openspec: [person_markers:]`
  (`coding-loop/FR-891`) name the person file the text points at, else a
  new Markdown action. On a ticked task a lead, operator or product marker
  that names no file is dropped.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.PersonFiles

  @marker_lead ~r/^(\(attended[^)]*\)|Attended\s*(\([^)]*\))?:?)\s*/
  @operator ~r/\{operator:[^}]*\}/
  @person_free ~r/\{person:\s*`?([^}`]*?)`?\s*\}/

  @doc """
  The `tasks.md` `body` of `change` with each legacy marker naming a person
  file, the person actions to write as `{:write, path, text, what}`, and
  the actions written without a recommendation. `taken` holds the person
  file numbers in use; `radius` is the change's blast radius; `markers` are
  the product's literal person markers.
  """
  @spec rewrite(String.t(), map(), MapSet.t(), String.t(), [String.t()]) ::
          {String.t(), [tuple()], [String.t()]}
  def rewrite(body, change, taken, radius, markers \\ []) do
    product = product(markers)
    lines = String.split(body, "\n")
    tasks = PersonFiles.tasks(body)
    numbered = Map.new(tasks, &{&1.number, &1})

    {out, {_taken, actions, needs}, _current} =
      Enum.reduce(lines, {[], {taken, [], []}, nil}, fn raw, {out, acc, current} ->
        cond do
          raw =~ ~r/^#+ .*\(attended\)/i ->
            {[String.replace(raw, ~r/\s*\(attended\)/i, "") | out], acc, current}

          match = Regex.run(~r/^(- \[([ xX~])\]\s+(\d+(?:\.\d+)*)\.?\s+)(.*)$/, raw) ->
            [_, lead, box, number, text] = match
            task = numbered[number]
            {text, acc} = task_text(text, task, box in ["x", "X"], change, acc, radius, product)
            {[lead <> text | out], acc, task}

          current != nil and String.starts_with?(raw, "  ") and
              String.trim(raw) =~ ~r/^Needs-person:/ ->
            {note, acc} = needs_note(raw, current, change, acc, radius)
            {[note | out], acc, current}

          true ->
            {[raw | out], acc, current}
        end
      end)

    {out |> Enum.reverse() |> Enum.join("\n"), Enum.reverse(actions), Enum.reverse(needs)}
  end

  defp task_text(text, task, ticked?, change, acc, radius, product) do
    heading? = task.heading != nil and task.heading =~ ~r/\(attended\)/i
    lead? = Regex.match?(@marker_lead, text)
    operator? = Regex.match?(@operator, text)
    product? = product != nil and Regex.match?(product, text)

    free =
      for [_, name] <- Regex.scan(@person_free, text),
          not String.starts_with?(String.trim(name), "person/"),
          do: name

    cond do
      not (heading? or lead? or operator? or product? or free != []) ->
        {text, acc}

      ticked? and free == [] ->
        {text |> strip(product) |> squeeze(), acc}

      true ->
        stripped =
          text
          |> strip(product)
          |> String.replace(@person_free, fn whole ->
            if whole =~ ~r/\{person:\s*`?person\//, do: whole, else: ""
          end)
          |> squeeze()

        if Regex.match?(~r/\{person:\s*`?person\//, stripped) do
          {stripped, acc}
        else
          {file, acc} = person_file(stripped, task, change, acc, radius)
          {"{person: #{file}} " <> stripped, acc}
        end
    end
  end

  defp needs_note(raw, task, change, acc, radius) do
    text = raw |> String.trim() |> String.replace(~r/^Needs-person:\s*/, "")
    {file, acc} = person_file(text, task, change, acc, radius)
    {"  {person: #{file}}", acc}
  end

  defp strip(text, product) do
    text = text |> String.replace(@marker_lead, "") |> String.replace(@operator, "")

    if product, do: String.replace(text, product, ""), else: text
  end

  defp product([]), do: nil

  defp product(markers) do
    alternation = Enum.map_join(markers, "|", &Regex.escape/1)
    Regex.compile!("\\(\\s*(?:#{alternation})\\s*\\)|(?:#{alternation})", "u")
  end

  defp squeeze(text), do: text |> String.replace(~r/\s{2,}/, " ") |> String.trim()

  defp person_file(text, task, change, {taken, actions, needs}, radius) do
    case Regex.run(~r/(person\/[\w.-]+\.(?:patch|diff|md))\b/, text) do
      [_, named] ->
        {named, {taken, actions, needs}}

      nil ->
        {name, taken} = numbered(taken, slug(text) <> ".md")
        file = "person/" <> name
        path = Path.join(change.dir, file)
        recommendation = Enum.find_value(task.notes, &note(&1, "Recommended"))
        command = Enum.find_value(task.notes, &note(&1, "Command"))

        body = """
        Recommended: #{recommendation || "none"}
        Blast-radius: #{radius}
        Command: #{command || "none, then add a `Done: <YYYY-MM-DD> <who>` line here"}

        # #{text}

        Task #{task.number} of #{Path.relative_to(change.tasks_path, change.dir)}.
        """

        needs = if recommendation, do: needs, else: [path | needs]

        {file, {taken, [{:write, path, body, "write the person action"} | actions], needs}}
    end
  end

  defp note(line, key) do
    case Regex.run(~r/^\**#{key}:\**\s*`?(.+?)`?\s*$/, line) do
      [_, value] -> value
      nil -> nil
    end
  end

  defp slug(text) do
    text
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, " ")
    |> String.split()
    |> Enum.take(6)
    |> Enum.join("-")
    |> case do
      "" -> "action"
      slug -> slug
    end
  end

  @doc "`name` with the lowest person file number not in `taken`, and `taken` with it."
  @spec numbered(MapSet.t(), String.t()) :: {String.t(), MapSet.t()}
  def numbered(taken, name) do
    n = Enum.find(Stream.iterate(1, &(&1 + 1)), &(not MapSet.member?(taken, &1)))
    {String.pad_leading(Integer.to_string(n), 3, "0") <> "-" <> name, MapSet.put(taken, n)}
  end
end
