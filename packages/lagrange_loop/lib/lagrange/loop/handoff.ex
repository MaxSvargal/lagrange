defmodule Lagrange.Loop.Handoff do
  @moduledoc """
  The handoff a session's first prompt holds (`coding-loop/FR-033`), built
  from files and git, never from a transcript: the change's files, the
  branch's log since the base, the ticked and open tasks, the start
  check's findings, and the last closing note. Also the brief of the
  scenarios a task names, for the built-in text (`coding-loop/FR-002`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Prompt, Tasks}

  @scenario ~r/[a-z0-9-]+\/FR-\d+(?:\/S\d+)?/

  @doc "The handoff for `change` in `worktree` graded against `base`."
  @spec build(Path.t(), String.t(), String.t(), [map()], map() | nil) :: String.t()
  def build(worktree, change, base, findings, note) do
    dir = Path.join(["openspec", "changes", change])

    files =
      worktree
      |> Path.join(dir)
      |> Path.join("**/*")
      |> Path.wildcard()
      |> Enum.filter(&File.regular?/1)
      |> Enum.map(&Path.relative_to(&1, worktree))
      |> Enum.sort()

    log =
      case Git.run(worktree, ["log", "--oneline", "#{base}..HEAD"]) do
        {:ok, ""} -> "(no commit yet)"
        {:ok, log} -> log
        {:error, _} -> "(no log)"
      end

    tasks = Tasks.all(worktree, change)

    """
    ## Handoff

    Change `#{change}`. Its files:
    #{Enum.map_join(files, "", &"- `#{&1}`\n")}
    Branch log since the base:
    #{log}

    Ticked tasks: #{ids(tasks, :ticked)}
    Open tasks: #{ids(tasks, :open)}
    #{contract(worktree, change)}

    #{Prompt.findings("Start check findings", findings)}
    #{note(note)}
    """
  end

  defp ids(tasks, box) do
    case for(%{box: ^box, id: id} when is_binary(id) <- tasks, do: id) do
      [] -> "none"
      ids -> Enum.join(ids, ", ")
    end
  end

  # FR-807: whether the change has a contract, so its coder never asks to approve none.
  defp contract(worktree, change) do
    state =
      case Tasks.contract_state(worktree, change) do
        :present -> "Contract: present"
        :none -> "Contract: none"
        :none_skip_specs -> "Contract: none (skip_specs)"
      end

    if Tasks.resources(worktree, change) == [], do: state <> "\nResources: none", else: state
  end

  defp note(nil), do: "No closing note yet."
  defp note(note), do: "Last closing note:\n" <> JSON.encode!(note)

  @doc "The spec text of each scenario `text` names, from the change's specs."
  @spec brief(Path.t(), String.t(), String.t()) :: String.t()
  def brief(worktree, change, text) do
    ids = @scenario |> Regex.scan(text) |> List.flatten() |> Enum.uniq()

    specs =
      [worktree, "openspec", "changes", change, "specs", "**", "spec.md"]
      |> Path.join()
      |> Path.wildcard()
      |> Enum.map_join("\n", &File.read!/1)

    ids
    |> Enum.flat_map(&section(specs, &1))
    |> case do
      [] -> ""
      found -> "Scenarios this task names:\n\n" <> Enum.join(found, "\n")
    end
  end

  defp section(specs, id) do
    case Regex.run(~r/#### Scenario: [^\n]*\{##{Regex.escape(id)}\}\n(?:- [^\n]*\n?)+/, specs) do
      [found] -> [found]
      nil -> []
    end
  end
end
