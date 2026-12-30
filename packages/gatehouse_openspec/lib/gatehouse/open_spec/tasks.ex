defmodule Gatehouse.OpenSpec.Tasks do
  @moduledoc """
  Reads the task lines of a change's `tasks.md`: `- [ ]` open, `- [x]`
  ticked, `- [~]` in progress, each with its number when it has one, its
  text with the indented lines under it, and its `{key: value}` markers
  (`{operator: ...}`, `{tokens: N}`); a marker inside backticks is text
  (`verification/FR-9144`). A task marked `{later: REASON}` is deferred
  (`verification/FR-9167`).
  """
  @moduledoc tier: :public

  @line ~r/^\s*- \[(?<box>[ xX~])\](?:\s+(?<rest>.*))?$/
  @id ~r/^(?<id>\d+(?:\.\d+)*)\.?(?:\s+|$)/
  @marker ~r/\{(?<key>[a-z_]+):(?<value>[^}]*)\}/
  @path ~r/`([^`\s]+\/[^`\s]*|[^`\s]+\.(?:ex|exs|md|yaml|yml|json|js|ts|heex|sql|sh|lock))`/

  @person ~r/^(?:\([^)]*\)\s*|\{[^}]*\}\s*)*\[(?:person|человек)\]/iu

  @type box :: :open | :ticked | :in_progress
  @type line :: %{
          box: box(),
          id: String.t() | nil,
          text: String.t(),
          indent: non_neg_integer(),
          lead: String.t()
        }
  @type task :: %{
          box: box(),
          id: String.t() | nil,
          text: String.t(),
          line: pos_integer(),
          markers: %{String.t() => String.t()},
          indent: non_neg_integer(),
          lead: String.t()
        }

  @doc """
  The task a line of `tasks.md` opens, or `nil` (`gates/FR-079`): its box,
  its number (`nil` when it has none), its text after the number, its
  indent in leading spaces, and its lead, the line before the text, so
  that `lead <> text` is the line.
  """
  @spec line(String.t()) :: line() | nil
  def line(line) do
    case Regex.named_captures(@line, line) do
      nil ->
        nil

      %{"box" => box, "rest" => rest} ->
        rest = String.trim(rest)

        {id, text} =
          case Regex.named_captures(@id, rest) do
            %{"id" => id} -> {id, rest |> String.replace_prefix(id, "") |> trim_dot()}
            nil -> {nil, rest}
          end

        whole = String.trim_trailing(line)

        %{
          box: box(box),
          id: id,
          text: text,
          indent: byte_size(line) - byte_size(String.trim_leading(line, " ")),
          lead: binary_part(whole, 0, byte_size(whole) - byte_size(text))
        }
    end
  end

  @doc "Every task of `body`, in order, each with the indented lines that continue it."
  @spec parse(String.t() | nil) :: [task()]
  def parse(nil), do: []

  def parse(body) do
    body
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.reduce([], fn {text, n}, acc ->
      case {line(text), acc} do
        {%{} = task, _} ->
          [Map.put(task, :line, n) | acc]

        {nil, [task | rest]} ->
          if String.match?(text, ~r/^\s+\S/),
            do: [%{task | text: task.text <> " " <> String.trim(text)} | rest],
            else: acc

        {nil, []} ->
          acc
      end
    end)
    |> Enum.reverse()
    |> Enum.map(&Map.put(&1, :markers, markers(&1.text)))
  end

  defp markers(text) do
    for %{"key" => key, "value" => value} <- Enum.map(scan(text), &capture/1),
        into: %{},
        do: {key, String.trim(value)}
  end

  @doc """
  The `{hold: R}` and `{skip: R}` markers of a task's `text`, in order, as
  `%{kind: "hold" | "skip", reason: R}` (`coding-loop/FR-430`).
  """
  @spec holds(String.t()) :: [%{kind: String.t(), reason: String.t()}]
  def holds(text) do
    for [_, key, value] <- scan(text),
        key in ["hold", "skip"],
        do: %{kind: key, reason: String.trim(value)}
  end

  @doc "Whether `task` is deferred by a `{later: REASON}` marker (`verification/FR-9167`)."
  @spec deferred?(task()) :: boolean()
  def deferred?(task), do: Map.has_key?(task.markers, "later")

  @doc "Whether the text of `task` opens with a `[person]` or `[человек]` tag (`coding-loop/FR-12462`)."
  @spec person?(task()) :: boolean()
  def person?(task), do: Regex.match?(@person, task.text)

  @doc """
  The repository paths `text` names in backticks: a path with a slash or a
  source file name, not a scenario id nor a function reference
  (`open_items/2`).
  """
  @spec paths(String.t()) :: [String.t()]
  def paths(text) do
    for [_, path] <- Regex.scan(@path, text),
        not Regex.match?(~r/^(?:[a-z0-9-]+\/)?FR-\d+|\/\d+$/, path),
        uniq: true,
        do: path
  end

  @doc """
  The task of `tasks` a coder works on (`coding-loop/FR-1651`): the one
  numbered `id`, or, for `nil`, the first open numbered task that is not
  deferred and has no open subtask that is not; `nil` when there is none.
  """
  @spec current([task()], String.t() | nil) :: task() | nil
  def current(tasks, nil) do
    todo = Enum.filter(tasks, &(&1.box == :open and is_binary(&1.id) and not deferred?(&1)))
    Enum.find(todo, fn t -> not Enum.any?(todo, &String.starts_with?(&1.id, t.id <> ".")) end)
  end

  def current(tasks, id), do: Enum.find(tasks, &(&1.id == id))

  @doc """
  The marker keys a task's `text` carries more than once (`verification/FR-9144`).
  """
  @spec duplicates(String.t()) :: [String.t()]
  def duplicates(text) do
    text
    |> scan()
    |> Enum.frequencies_by(fn [_, key, _] -> key end)
    |> Enum.filter(fn {_, n} -> n > 1 end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  defp scan(text), do: Regex.scan(@marker, Regex.replace(~r/`[^`]*`/, text, ""))

  defp capture([_, key, value]), do: %{"key" => key, "value" => value}

  defp trim_dot(text), do: text |> String.trim_leading(".") |> String.trim()

  defp box(" "), do: :open
  defp box("~"), do: :in_progress
  defp box(_x), do: :ticked
end
