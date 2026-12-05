defmodule Lagrange.Loop.Directive do
  @moduledoc """
  The person's steering instructions as `directive` ledger entries
  (`coding-loop/FR-2042`): each with an owner change and a done criterion.
  A repeat, by `again` or by a text equal to an open directive's after case
  and whitespace folding, writes no second entry: it raises the entry's
  `repeats` and opens or revises the orchestrator item `directive:KEY`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metadata
  alias Lagrange.Loop.{Inbox, Orchestrator, Tasks}

  @name ~r/^[a-z0-9][a-z0-9-]*$/

  @doc """
  Records directive `key` with `text`, owned by the change `:owner` and done
  when `:done` holds; a repeat of an open one raises its count instead.
  Refused when the owner names no change directory. Returns `{:added,
  entry}` or `{:repeated, entry, reason}`.
  """
  @spec add(Path.t(), String.t(), String.t(), keyword()) ::
          {:added, struct()} | {:repeated, struct(), String.t()} | {:error, String.t()}
  def add(root, key, text, opts) do
    owner = opts[:owner]

    cond do
      entry = Enum.find(open(root), &(fold(&1.text) == fold(text))) ->
        again(root, entry, opts)

      not is_binary(owner) or not (owner =~ @name) or
          not File.dir?(change_dir(root, owner)) ->
        {:error,
         "owner #{inspect(owner)} names no change in openspec/changes: write its draft first"}

      true ->
        data = %{"owner" => owner, "done" => opts[:done], "repeats" => 1}

        with {:ok, entry} <-
               Orchestrator.put(
                 root,
                 "directive",
                 key,
                 text,
                 [state: "open", data: data] ++ Keyword.take(opts, [:surface])
               ),
             do: {:added, entry}
    end
  end

  @doc "Counts one more arrival of the open directive `key`; the item's reason."
  @spec repeat(Path.t(), String.t(), keyword()) ::
          {:repeated, struct(), String.t()} | {:error, String.t()}
  def repeat(root, key, opts \\ []) do
    case Enum.find(open(root), &(&1.key == key)) do
      nil -> {:error, "no open directive #{key}"}
      entry -> again(root, entry, opts)
    end
  end

  @doc "The open directives of `root`."
  @spec open(Path.t()) :: [struct()]
  def open(root),
    do: Enum.filter(Orchestrator.list(root, kind: "directive"), &(&1.state == "open"))

  defp again(root, entry, opts) do
    n = (entry.data["repeats"] || 1) + 1
    owner = entry.data["owner"]

    with {:ok, entry} <-
           Orchestrator.put(
             root,
             "directive",
             entry.key,
             entry.text,
             [data: Map.put(entry.data, "repeats", n), rev: :current] ++
               Keyword.take(opts, [:surface])
           ) do
      reason = "directive repeated: #{n} times, owner #{owner}, #{progress(root, owner)}"
      item = "directive:" <> entry.key

      Inbox.open(root, %{
        kind: "directive",
        addressee: "orchestrator",
        key: item,
        change: owner,
        reason: reason,
        data: %{"repeats" => n}
      })

      Inbox.revise(root, item, reason)
      {:repeated, entry, reason}
    end
  end

  defp progress(root, owner) do
    tasks = Tasks.all(root, owner)
    ticked = Enum.count(tasks, &(&1.box == :ticked))
    "#{status(root, owner)} #{ticked}/#{length(tasks)}"
  end

  defp status(root, owner) do
    with {:ok, yaml} <- File.read(Path.join(change_dir(root, owner), ".openspec.yaml")),
         {:ok, meta} <- Metadata.parse(yaml) do
      Metadata.text(meta, "status") || "unknown"
    else
      _ -> "unknown"
    end
  end

  defp change_dir(root, change), do: Path.join([root, "openspec", "changes", change])

  defp fold(text), do: text |> String.downcase() |> String.split() |> Enum.join(" ")
end
