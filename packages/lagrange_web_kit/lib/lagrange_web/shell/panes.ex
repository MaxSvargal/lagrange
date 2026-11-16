defmodule LagrangeWeb.Shell.Panes do
  @moduledoc """
  The registry of a product's panes (`web-shell/FR-402`): a module per artifact
  type and per ask kind, each drawing what the shell would otherwise draw
  generically.
  """
  @moduledoc tier: :public

  defstruct artifacts: %{}, asks: %{}

  @type t :: %__MODULE__{
          artifacts: %{optional(atom() | String.t()) => module()},
          asks: %{optional(atom()) => module()}
        }

  @doc """
  A registry from `artifacts:` and `asks:` maps. Raises `ArgumentError` naming
  a module that is not loaded or does not export `render/1`.
  """
  @spec new!(keyword()) :: t()
  def new!(opts) do
    artifacts = opts |> Keyword.get(:artifacts, %{}) |> Map.new()
    asks = opts |> Keyword.get(:asks, %{}) |> Map.new()

    Enum.each(artifacts, &renders!(&1, "artifact type"))
    Enum.each(asks, &renders!(&1, "ask kind"))

    %__MODULE__{artifacts: artifacts, asks: asks}
  end

  @doc "The pane for an artifact type, given as an atom or a string, or `nil`."
  @spec artifact(t(), atom() | String.t() | nil) :: module() | nil
  def artifact(%__MODULE__{artifacts: artifacts}, type), do: find(artifacts, type)

  @doc "The pane registered for an ask kind, or `nil`."
  @spec ask(t(), atom() | String.t() | nil) :: module() | nil
  def ask(%__MODULE__{asks: asks}, kind), do: find(asks, kind)

  defp find(_registry, nil), do: nil

  defp find(registry, key) when is_binary(key) do
    Map.get(registry, key) || Map.get(registry, existing_atom(key))
  end

  defp find(registry, key) when is_atom(key) do
    Map.get(registry, key) || Map.get(registry, Atom.to_string(key))
  end

  defp existing_atom(key) do
    String.to_existing_atom(key)
  rescue
    ArgumentError -> nil
  end

  @doc """
  The product's words for `key`: the first registered pane whose `label/1`
  answers it, or `nil`.
  """
  @spec label(t() | nil, term()) :: String.t() | nil
  def label(%__MODULE__{artifacts: artifacts, asks: asks}, key) do
    (Map.values(artifacts) ++ Map.values(asks))
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.find_value(
      &(Code.ensure_loaded?(&1) and function_exported?(&1, :label, 1) and &1.label(key))
    )
  end

  def label(_no_panes, _key), do: nil

  @doc "The first registered pane's own row for the notice `event`, or `nil`."
  @spec notice(t() | nil, map()) :: Phoenix.LiveView.Rendered.t() | nil
  def notice(%__MODULE__{artifacts: artifacts, asks: asks}, event) do
    (Map.values(artifacts) ++ Map.values(asks))
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.find_value(
      &(Code.ensure_loaded?(&1) and function_exported?(&1, :notice, 1) and &1.notice(event))
    )
  end

  def notice(_no_panes, _event), do: nil

  defp renders!({key, module}, what) do
    unless is_atom(module) and match?({:module, _}, Code.ensure_compiled(module)) and
             function_exported?(module, :render, 1) do
      raise ArgumentError,
            "#{inspect(module)} is registered as the pane for the #{what} #{inspect(key)} " <>
              "but does not export render/1"
    end
  end
end
