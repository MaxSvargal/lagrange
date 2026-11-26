defmodule Lagrange.Loop.Priority do
  @moduledoc """
  Sets the order of startable changes (`coding-loop/FR-055`): writes
  `priority: N` in a change's metadata through the dialect, or removes
  it, in one commit that changes nothing else, through the product's
  commit hooks, with the trailer `Priority-Set-By:`. An archived change,
  an agent and the runner are refused; a hook's refusal leaves the base
  and the working tree as they were.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metadata
  alias Lagrange.Loop.Git

  @doc """
  Sets the priority of `change` in the checkout `root` to `value`, a
  non-negative integer or `:none`. Options: `:by` (`:person` or
  `:orchestrator`), `:actor` (default the one `GATEHOUSE_ACTOR` names,
  read through `Lagrange.Env`). `{:ok, sha}` or `{:error, reason}`.
  """
  @spec set(Path.t(), String.t(), non_neg_integer() | :none, keyword()) ::
          {:ok, String.t()} | {:error, String.t()}
  def set(root, change, value, opts \\ []) do
    actor =
      Keyword.get_lazy(opts, :actor, fn ->
        Gatehouse.Actor.parse(Lagrange.Env.get("GATEHOUSE_ACTOR"))
      end)

    by = Keyword.get(opts, :by, :person)
    path = Path.join(["openspec", "changes", change, ".openspec.yaml"])
    file = Path.join(root, path)

    cond do
      actor in [:agent, :runner] ->
        {:error,
         "GATEHOUSE_ACTOR is #{actor}: only a person or the orchestrator's chat sets a priority"}

      not File.regular?(file) ->
        {:error, "no open change named #{change}; an archived change keeps its order"}

      true ->
        original = File.read!(file)
        File.write!(file, write(original, value))

        message = "#{subject(change, value)}\n\nChange: #{change}\nPriority-Set-By: #{by}"

        case Git.run(root, ["commit", "-q", "-m", message, "--", path]) do
          {:ok, _} ->
            {:ok, Git.run!(root, ["rev-parse", "HEAD"])}

          {:error, {_, out}} ->
            File.write!(file, original)
            _ = Git.run(root, ["reset", "-q", "--", path])
            {:error, "the commit was refused: " <> String.trim(out)}
        end
    end
  end

  defp subject(change, value) do
    long = "Set the priority of #{change} to #{value}"
    if String.length(long) <= 72, do: long, else: "Set the priority of a change to #{value}"
  end

  defp write(text, :none) do
    text
    |> String.split("\n")
    |> Enum.reject(&String.match?(&1, ~r/^priority:/))
    |> Enum.join("\n")
  end

  defp write(text, n) when is_integer(n) and n >= 0,
    do: Metadata.put(text, "priority", n)

  @doc "Parses a priority argument: a non-negative integer or `none`."
  @spec parse(String.t()) :: {:ok, non_neg_integer() | :none} | :error
  def parse("none"), do: {:ok, :none}

  def parse(text) do
    case Integer.parse(text) do
      {n, ""} when n >= 0 -> {:ok, n}
      _ -> :error
    end
  end
end
