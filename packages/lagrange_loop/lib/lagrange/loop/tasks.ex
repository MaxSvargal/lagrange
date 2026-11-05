defmodule Lagrange.Loop.Tasks do
  @moduledoc """
  The task picker (`coding-loop/FR-002`): a change's open tasks in
  `tasks.md` order, skipping a task that waits on someone
  (`{operator: ...}`), each with its write set (`coding-loop/FR-051`) and
  its estimate (`{tokens: N}`, `coding-loop/FR-052`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Tasks, as: Parser

  @path ~r/`([^`\s]+\/[^`\s]*|[^`\s]+\.(?:ex|exs|md|yaml|yml|json|js|ts|heex|sql|sh))`/
  @scenario ~r/`?([a-z0-9-]+\/FR-\d+(?:\/S\d+)?)`?/

  @doc "The path of `change`'s `tasks.md` under `root`."
  @spec file(Path.t(), String.t()) :: Path.t()
  def file(root, change), do: Path.join([root, "openspec", "changes", change, "tasks.md"])

  @doc "Every task of `change` under `root`, each with its write set and estimate."
  @spec all(Path.t(), String.t()) :: [map()]
  def all(root, change) do
    contract = contract(root, change)

    root
    |> file(change)
    |> read()
    |> Parser.parse()
    |> Enum.map(&enrich(&1, change, contract))
  end

  @doc "The tasks of `change` the loop starts a run for: open, numbered and waiting on no one."
  @spec open(Path.t(), String.t()) :: [map()]
  def open(root, change), do: Enum.filter(all(root, change), &runnable?/1)

  @doc "Whether the loop starts a run for `task`."
  @spec runnable?(map()) :: boolean()
  def runnable?(task),
    do: task.box == :open and is_binary(task.id) and not Map.has_key?(task.markers, "operator")

  @doc "Ticks task `id` in `change`'s `tasks.md` under `root`; ticking a ticked task changes nothing."
  @spec tick(Path.t(), String.t(), String.t()) :: :ok
  def tick(root, change, id) do
    path = file(root, change)

    body =
      path
      |> File.read!()
      |> String.split("\n")
      |> Enum.map(fn line ->
        case Parser.line(line) do
          %{id: ^id, box: :open} -> String.replace(line, "- [ ]", "- [x]", global: false)
          _ -> line
        end
      end)
      |> Enum.join("\n")

    File.write!(path, body)
  end

  @doc "The blast radius `change`'s `.openspec.yaml` names, `:coupled` when it names none."
  @spec radius(Path.t(), String.t()) :: :contained | :coupled | :critical
  def radius(root, change) do
    path = Path.join([root, "openspec", "changes", change, ".openspec.yaml"])

    with {:ok, body} <- File.read(path),
         {:ok, %{"blast_radius" => r}} when r in ~w(contained coupled critical) <-
           YamlElixir.read_from_string(body) do
      String.to_existing_atom(r)
    else
      _ -> :coupled
    end
  end

  defp read(path) do
    case File.read(path) do
      {:ok, body} -> body
      {:error, _} -> nil
    end
  end

  defp enrich(task, change, contract) do
    paths =
      for [_, path] <- Regex.scan(@path, task.text),
          not Regex.match?(~r/^[a-z0-9-]+\/FR-\d+/, path),
          do: path

    ids = for [_, id] <- Regex.scan(@scenario, task.text), do: id
    scenarios = Enum.filter(contract, fn s -> Enum.any?(ids, &covers?(&1, s["id"])) end)

    estimate =
      case Integer.parse(Map.get(task.markers, "tokens", "")) do
        {n, _} -> n
        :error -> nil
      end

    Map.merge(task, %{
      change: change,
      estimate: estimate,
      paths: Enum.uniq(paths ++ Enum.flat_map(scenarios, &List.wrap(&1["test"]))),
      apps: scenarios |> Enum.flat_map(&List.wrap(&1["app"])) |> Enum.uniq()
    })
  end

  defp covers?(id, scenario) when is_binary(scenario),
    do: scenario == id or String.starts_with?(scenario, id <> "/")

  defp covers?(_id, _scenario), do: false

  defp contract(root, change) do
    path = Path.join([root, "openspec", "changes", change, "contract.yaml"])

    with {:ok, body} <- File.read(path),
         {:ok, %{"scenarios" => scenarios}} when is_list(scenarios) <-
           YamlElixir.read_from_string(body) do
      scenarios
    else
      _ -> []
    end
  end
end
