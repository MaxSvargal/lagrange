defmodule Lagrange.Loop.PersonReason do
  @moduledoc """
  Why a filed change request is the person's to decide
  (`coding-loop/FR-054`), read from its change and its text: the change is
  `critical`, or the request names a requirement archived under
  `openspec/specs/`, or an `openspec/` file outside the change.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Tasks

  @doc "The reason of the request `file` of `change`, both under `tree`."
  @spec of(Path.t(), String.t(), Path.t()) :: String.t()
  def of(tree, change, file) do
    text =
      case File.read(Path.join(tree, file)) do
        {:ok, text} -> text
        {:error, _} -> ""
      end

    cond do
      Tasks.radius(tree, change) == :critical -> "critical"
      id = archived(tree, text) -> "names the archived requirement #{id}"
      path = outside(change, text) -> "names #{path}, a file outside its change"
      true -> "a change request is the person's to decide"
    end
  end

  defp archived(tree, text) do
    ~r"\b([a-z][a-z0-9-]*)/FR-\d+"
    |> Regex.scan(text)
    |> Enum.find_value(fn [id, capability] ->
      with {:ok, spec} <- File.read(Path.join([tree, "openspec/specs", capability, "spec.md"])),
           true <- String.contains?(spec, "`#{id}`"),
           do: id,
           else: (_ -> nil)
    end)
  end

  defp outside(change, text) do
    ~r"`(openspec/[\w./-]+)`"
    |> Regex.scan(text, capture: :all_but_first)
    |> List.flatten()
    |> Enum.find(&(not String.starts_with?(&1, "openspec/changes/#{change}/")))
  end
end
