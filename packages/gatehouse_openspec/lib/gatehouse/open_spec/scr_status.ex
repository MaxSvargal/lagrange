defmodule Gatehouse.OpenSpec.ScrStatus do
  @moduledoc """
  An SCR holds one `Status:` line whose value, mapped through `openspec:
  [scr_statuses:]`, is `proposed`, `accepted`, `rejected` or `superseded`;
  one that is not `proposed` holds a `## Decision` section with its `By:`,
  `Date:` and `Rationale:` lines, and a `superseded` one a `Superseded-by:`
  line (`verification/FR-1121`). An archived SCR is reported as advisory.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @words ~w(proposed accepted rejected superseded)
  @status ~r/^Status:[ \t]*(.*)$/m
  @fix "`mix gatehouse.needs_person --migrate`"

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    changes = Tree.changes_dir(settings[:root])
    statuses = settings[:scr_statuses] || %{}

    open = for path <- wildcard(root, Path.join(changes, "*/scr/*.md")), do: {path, false}

    archived =
      for path <- wildcard(root, Path.join(changes, "archive/*/scr/*.md")), do: {path, true}

    for {path, archived?} <- open ++ archived,
        message <- problems(File.read!(Path.join(root, path)), statuses) do
      %Finding{rule: "scr status", file: path, message: message, advisory: archived?}
    end
  end

  @doc """
  The status of an SCR's text under the `scr_statuses:` map: `{:ok, word}`
  for one of the four words, `{:unknown, value}`, `:missing` or `:many`.
  """
  @spec status(String.t(), %{String.t() => String.t()}) ::
          {:ok, String.t()} | {:unknown, String.t()} | :missing | :many
  def status(text, statuses \\ %{}) do
    case Regex.scan(@status, text) do
      [] ->
        :missing

      [[_, value]] ->
        value = String.trim(value)
        word = Map.get(statuses, value, value)
        if word in @words, do: {:ok, word}, else: {:unknown, value}

      _ ->
        :many
    end
  end

  @doc "The `Key: value` lines of the SCR's `## Decision` section, `nil` when it has none."
  @spec decision(String.t()) :: %{String.t() => String.t()} | nil
  def decision(text) do
    case Regex.run(~r/^## Decision[ \t]*\n(.*?)(?=^## |\z)/ms, text) do
      [_, body] ->
        for [_, key, value] <- Regex.scan(~r/^([A-Z][A-Za-z-]*):[ \t]*(.*)$/m, body),
            reduce: %{},
            do: (acc -> Map.put_new(acc, key, String.trim(value)))

      nil ->
        nil
    end
  end

  @doc "Why an SCR's text breaks `verification/FR-1121`, each with its fix."
  @spec problems(String.t(), %{String.t() => String.t()}) :: [String.t()]
  def problems(text, statuses \\ %{}) do
    case status(text, statuses) do
      :missing ->
        ["has no `Status:` line: add `Status: proposed` after the title (#{@fix})"]

      :many ->
        ["holds more than one `Status:` line: keep one"]

      {:unknown, value} ->
        [
          "`Status: #{value}` is not proposed, accepted, rejected or superseded: run #{@fix}, or map it in `openspec: [scr_statuses:]`"
        ]

      {:ok, "proposed"} ->
        []

      {:ok, word} ->
        decided(word, decision(text))
    end
  end

  defp decided(word, nil),
    do: [
      "is #{word} without a `## Decision` section: add one with `By:`, `Date:` and `Rationale:` lines"
    ]

  defp decided(word, lines) do
    required =
      ["By", "Date", "Rationale"] ++ if(word == "superseded", do: ["Superseded-by"], else: [])

    missing = for key <- required, lines[key] in [nil, ""], do: "`#{key}:`"
    date = lines["Date"]

    Enum.reject(
      [
        missing != [] && "its `## Decision` section lacks #{Enum.join(missing, ", ")}: add them",
        (date not in [nil, ""] and not Regex.match?(~r/\A\d{4}-\d{2}-\d{2}\z/, date)) &&
          "`Date: #{date}` is not YYYY-MM-DD: write the day of the decision"
      ],
      &(&1 == false)
    )
  end

  @doc """
  `text` with `Status: accepted` and a `## Decision` section by `by` on
  `date` with `rationale`, replacing the section's lines when it has them.
  """
  @spec accept(String.t(), String.t(), Date.t(), String.t()) :: String.t()
  def accept(text, by, date, rationale) do
    text = put_status(text, "accepted")

    section =
      "## Decision\n\nBy: #{by}\nDate: #{Date.to_iso8601(date)}\nRationale: #{rationale}\n"

    if Regex.match?(~r/^## Decision[ \t]*$/m, text) do
      Regex.replace(
        ~r/^## Decision[ \t]*\n.*?(?=^## |\z)/ms,
        text,
        fn _ ->
          section <> "\n"
        end,
        global: false
      )
      |> String.trim_trailing()
      |> Kernel.<>("\n")
    else
      String.trim_trailing(text) <> "\n\n" <> section
    end
  end

  @doc "`text` with its `Status:` line set to `word`, added after the title when it has none."
  @spec put_status(String.t(), String.t()) :: String.t()
  def put_status(text, word) do
    cond do
      Regex.match?(@status, text) ->
        Regex.replace(@status, text, "Status: #{word}", global: false)

      Regex.match?(~r/\A#[^\n]*\n/, text) ->
        Regex.replace(~r/\A(#[^\n]*\n)\n*/, text, "\\1\nStatus: #{word}\n\n", global: false)

      true ->
        "Status: #{word}\n\n" <> text
    end
  end

  defp wildcard(root, pattern) do
    root
    |> Path.join(pattern)
    |> Path.wildcard()
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.sort()
  end
end
