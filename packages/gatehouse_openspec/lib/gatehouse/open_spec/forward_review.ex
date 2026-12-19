defmodule Gatehouse.OpenSpec.ForwardReview do
  @moduledoc """
  A design answers the forward review (`verification/FR-1304`): in each
  change created on or after the day `answer-forward-questions-before-approval`
  was archived, `design.md` holds every required `###` heading under
  `## Forward review` of its schema's `templates/design.md`, each answered
  (an `n/a:` needs a reason), and `Options` opens with a door line. The
  check judges presence, never what an answer says.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Citations, Metadata, Tree}

  @origin "answer-forward-questions-before-approval"

  @impl true
  def findings(root), do: findings(root, [])

  @doc false
  @spec findings(Path.t(), keyword()) :: [Finding.t()]
  def findings(root, opts) do
    tree = Tree.load(root, Gatehouse.OpenSpec.settings(root))

    case Keyword.get_lazy(opts, :since, fn -> Citations.since(tree, @origin) end) do
      nil ->
        []

      since ->
        covered =
          for change <- tree.changes,
              Citations.covered?(change, since),
              opts[:change] in [nil, change.id],
              do: change

        schemas = covered |> Enum.map(&Metadata.text(&1.metadata, "schema")) |> Enum.uniq()
        required = Map.new(schemas, &{&1, required(root, &1)})

        unchecked =
          for {schema, []} <- required,
              schema != nil,
              File.exists?(template(root, schema)),
              do:
                advisory(
                  "not checked: #{schema}",
                  "openspec/schemas/#{schema}/templates/design.md"
                )

        for(
          change <- covered,
          schema = Metadata.text(change.metadata, "schema"),
          do: {change, schema}
        )
        |> Enum.flat_map(fn {change, schema} ->
          if required[schema] == [], do: [], else: judge(root, change, required[schema])
        end)
        |> Enum.concat(unchecked)
        |> Enum.concat(
          for change <- covered,
              Metadata.text(change.metadata, "schema") == nil,
              do: advisory("not checked: #{change.id} (no schema)", change.yaml_path)
        )
    end
  end

  defp advisory(message, file),
    do: %Finding{rule: "forward review", file: file, message: message, advisory: true}

  defp required(_root, nil), do: []

  defp required(root, schema) do
    for {heading, body} <- sections(File.read(template(root, schema))),
        not (body =~ ~r/\A\s*<!--\s*Optional/),
        do: heading
  end

  defp template(root, schema),
    do: Path.join([root, "openspec/schemas", schema, "templates/design.md"])

  defp judge(root, change, required) do
    design = Path.join([root, change.dir, "design.md"])

    case File.read(design) do
      {:error, _} when is_nil(change.tasks) ->
        []

      read ->
        answers = Map.new(sections(read))

        for heading <- required,
            message = problem(heading, Map.get(answers, heading)),
            do: %Finding{
              rule: "forward review",
              file: Path.join(change.dir, "design.md"),
              message: "#{change.id}: Forward review `#{heading}` #{message}"
            }
    end
  end

  defp problem(_heading, nil), do: "is missing"

  defp problem(heading, body) do
    text = body |> String.replace(~r/<!--.*?-->/s, "") |> String.trim()

    cond do
      text == "" ->
        "is empty"

      text =~ ~r/\An\/a:?\z/i ->
        "is `n/a:` with no reason"

      heading == "Options" and not (text =~ ~r/\A(One|Two)-way door:\s*\S/) ->
        "does not open with `One-way door:` or `Two-way door:`"

      true ->
        nil
    end
  end

  defp sections({:ok, text}) do
    with [_, forward] <- Regex.run(~r/^## Forward review[ \t]*\n(.*?)(?=^## |\z)/ms, text) do
      for [_, heading, body] <- Regex.scan(~r/^### (.+?)[ \t]*\n(.*?)(?=^### |\z)/ms, forward),
          do: {heading, body}
    else
      _ -> []
    end
  end

  defp sections(_), do: []
end
