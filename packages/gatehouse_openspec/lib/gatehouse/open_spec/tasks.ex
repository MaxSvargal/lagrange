defmodule Gatehouse.OpenSpec.Tasks do
  @moduledoc """
  Reads the task lines of a change's `tasks.md`: `- [ ]` open, `- [x]`
  ticked, `- [~]` in progress, each with its number when it has one, its
  text with the indented lines under it, and its `{key: value}` markers
  (`{operator: ...}`, `{tokens: N}`).
  """
  @moduledoc tier: :public

  @line ~r/^\s*- \[(?<box>[ xX~])\](?:\s+(?<rest>.*))?$/
  @id ~r/^(?<id>\d+(?:\.\d+)*)\.?(?:\s+|$)/
  @marker ~r/\{(?<key>[a-z_]+):(?<value>[^}]*)\}/
  @path ~r/`([^`\s]+\/[^`\s]*|[^`\s]+\.(?:ex|exs|md|yaml|yml|json|js|ts|heex|sql|sh))`/

  @type box :: :open | :ticked | :in_progress
  @type task :: %{
          box: box(),
          id: String.t() | nil,
          text: String.t(),
          line: pos_integer(),
          markers: %{String.t() => String.t()}
        }

  @doc """
  The task a line of `tasks.md` opens, or `nil`: its box, its number
  (`nil` when it has none) and its text after the number.
  """
  @spec line(String.t()) :: %{box: box(), id: String.t() | nil, text: String.t()} | nil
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

        %{box: box(box), id: id, text: text}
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
    for %{"key" => key, "value" => value} <- Enum.map(Regex.scan(@marker, text), &capture/1),
        into: %{},
        do: {key, String.trim(value)}
  end

  @doc """
  The `{hold: R}` and `{skip: R}` markers of a task's `text`, in order, as
  `%{kind: "hold" | "skip", reason: R}` (`coding-loop/FR-430`).
  """
  @spec holds(String.t()) :: [%{kind: String.t(), reason: String.t()}]
  def holds(text) do
    for [_, key, value] <- Regex.scan(@marker, text),
        key in ["hold", "skip"],
        do: %{kind: key, reason: String.trim(value)}
  end

  @doc "The repository paths `text` names in backticks: a path with a slash or a source file name."
  @spec paths(String.t()) :: [String.t()]
  def paths(text) do
    for [_, path] <- Regex.scan(@path, text),
        not Regex.match?(~r/^[a-z0-9-]+\/FR-\d+/, path),
        uniq: true,
        do: path
  end

  @doc """
  The task of `tasks` a coder works on (`coding-loop/FR-1651`): the one
  numbered `id`, or, for `nil`, the first open numbered task with no open
  subtask; `nil` when there is none.
  """
  @spec current([task()], String.t() | nil) :: task() | nil
  def current(tasks, nil) do
    Enum.find(tasks, fn t ->
      t.box == :open and is_binary(t.id) and
        not Enum.any?(
          tasks,
          &(&1.box == :open and is_binary(&1.id) and String.starts_with?(&1.id, t.id <> "."))
        )
    end)
  end

  def current(tasks, id), do: Enum.find(tasks, &(&1.id == id))

  defp capture([_, key, value]), do: %{"key" => key, "value" => value}

  defp trim_dot(text), do: text |> String.trim_leading(".") |> String.trim()

  defp box(" "), do: :open
  defp box("~"), do: :in_progress
  defp box(_x), do: :ticked
end
