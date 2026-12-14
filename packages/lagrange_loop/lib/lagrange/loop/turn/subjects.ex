defmodule Lagrange.Loop.Turn.Subjects do
  @moduledoc """
  The shared subject check of `coding-loop/FR-2182`. A turn kind that
  declares `subjects/2` lists subjects, each a map with `:id`, `:class`,
  `:text`, `:answers` (the answers its class allows), `:blocking`,
  `:evidence` (the answers that need a `path:line`) and `:reason` (the
  answers that need a reason). `prompt/1` lists them for the model,
  `schema/1` adds the `answers` array to the kind's schema, and `check/3`
  derives the blocking findings and the extra answers from the turn's
  answer. `Lagrange.Loop.Turn.run/4` runs it before the kind's `check/2` and
  turns a `pass` with a finding into a `block`.
  """
  @moduledoc tier: :internal

  @typedoc "One subject a turn must answer."
  @type subject :: %{
          required(:id) => String.t(),
          required(:class) => atom() | String.t(),
          required(:text) => String.t(),
          required(:answers) => [String.t()],
          optional(:blocking) => [String.t()],
          optional(:evidence) => [String.t()],
          optional(:reason) => [String.t()]
        }

  @answers %{
    "type" => "array",
    "items" => %{
      "type" => "object",
      "properties" => %{
        "subject" => %{"type" => "string"},
        "answer" => %{"type" => "string"},
        "evidence" => %{"type" => "string"},
        "reason" => %{"type" => "string"}
      },
      "required" => ["subject", "answer"]
    }
  }

  @doc "The prompt lines that list `subjects` with their allowed answers."
  @spec prompt([subject()]) :: String.t()
  def prompt([]), do: ""

  def prompt(subjects) do
    lines =
      Enum.map_join(subjects, "\n", fn s ->
        "- `#{s.id}` (#{s.class}): #{s.text} Answer one of #{Enum.map_join(s.answers, ", ", &"`#{&1}`")}" <>
          needs(s)
      end)

    """
    Answer each subject below once in the answer's `answers`, as `subject`, `answer`, \
    `evidence` (a `path:line` in the worktree) and `reason`:
    #{lines}
    """
  end

  defp needs(s) do
    evidence = Map.get(s, :evidence, [])
    reason = Map.get(s, :reason, [])

    [
      evidence != [] && "#{Enum.join(evidence, ", ")} needs a `path:line` as evidence",
      reason != [] && "#{Enum.join(reason, ", ")} needs a reason"
    ]
    |> Enum.filter(& &1)
    |> case do
      [] -> "."
      parts -> "; " <> Enum.join(parts, "; ") <> "."
    end
  end

  @doc "`schema` with the `answers` array of `coding-loop/FR-2182` among its properties."
  @spec schema(map() | nil) :: map()
  def schema(nil), do: schema(%{"type" => "object", "properties" => %{}})

  def schema(schema) do
    Map.update(schema, "properties", %{"answers" => @answers}, &Map.put(&1, "answers", @answers))
  end

  @doc """
  The blocking findings `answers` leave over `subjects` in `worktree`, and
  the answers that name no listed subject: `{findings, extra}`.
  """
  @spec check([subject()], [map()] | nil, Path.t()) :: {[map()], [map()]}
  def check(subjects, answers, worktree) do
    answers = Enum.filter(List.wrap(answers), &is_map/1)
    ids = MapSet.new(subjects, & &1.id)
    by = Enum.group_by(answers, & &1["subject"])

    findings =
      Enum.flat_map(subjects, fn s -> problems(s, Map.get(by, s.id, []), worktree) end)

    {findings, Enum.reject(answers, &MapSet.member?(ids, &1["subject"]))}
  end

  defp problems(s, [], _wt), do: [finding(s, "unanswered")]

  defp problems(s, [_, _ | _] = given, _wt),
    do: [finding(s, "answered #{length(given)} times; answer it once")]

  defp problems(s, [a], wt) do
    answer = a["answer"]

    cond do
      answer not in s.answers ->
        [finding(s, "the answer #{inspect(answer)} is not one of #{Enum.join(s.answers, ", ")}")]

      answer in Map.get(s, :blocking, []) ->
        [finding(s, "answered #{answer}")]

      answer in Map.get(s, :evidence, []) and not evidence?(wt, a["evidence"]) ->
        [finding(s, "the evidence #{inspect(a["evidence"])} is no path:line in the worktree")]

      answer in Map.get(s, :reason, []) and blank?(a["reason"]) ->
        [finding(s, "answered #{answer} with no reason")]

      true ->
        []
    end
  end

  defp blank?(text), do: not is_binary(text) or String.trim(text) == ""

  defp evidence?(wt, evidence) when is_binary(evidence) do
    with [path, line] <- String.split(String.trim(evidence), ":", parts: 2),
         {n, ""} when n > 0 <- Integer.parse(line),
         file = Path.expand(path, wt),
         true <- String.starts_with?(file, Path.expand(wt) <> "/"),
         true <- File.regular?(file) do
      n <= file |> File.stream!() |> Enum.count()
    else
      _ -> false
    end
  end

  defp evidence?(_wt, _evidence), do: false

  defp finding(s, problem) do
    %{
      step: "subjects",
      subject: s.id,
      file: nil,
      line: nil,
      message: "#{s.class} subject #{s.id}: #{problem}",
      fix: nil,
      blocking: true
    }
  end

  @doc """
  `note` with its `pass` verdict turned into `block` when `findings` holds a
  blocking finding; any other verdict stays.
  """
  @spec verdict(map() | nil, [map()]) :: map() | nil
  def verdict(%{"verdict" => "pass"} = note, [_ | _]), do: Map.put(note, "verdict", "block")
  def verdict(note, _findings), do: note
end
