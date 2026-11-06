defmodule Lagrange.Engine.Prompt.Selected do
  @moduledoc """
  The prompt version a stage or an item runs for one subject, chosen by its
  resolved profile's `prompt` field (`agents/FR-280`), with the version of
  each partial it renders.

  `version` is `:shipped` or the version number in use. `loaded` is that
  version, parsed (`Lagrange.Engine.Prompt.Versions`). `fallback` is set when
  the profile named a version that could not be loaded: the launch runs on
  the shipped text, and the manifest records the version asked for and why.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Prompt.Versions.Loaded

  defstruct [:subject, version: :shipped, loaded: nil, fallback: nil, partials: %{}]

  @type t :: %__MODULE__{
          subject: String.t() | nil,
          version: :shipped | pos_integer(),
          loaded: Loaded.t() | nil,
          fallback: %{String.t() => term()} | nil,
          partials: %{String.t() => t()}
        }

  @doc "What the manifest records: the version, or `shipped`, and any fallback."
  @spec manifest(t() | nil) :: map()
  def manifest(nil), do: %{"prompt" => "shipped"}

  def manifest(%__MODULE__{} = selected) do
    %{
      "prompt" => label(selected),
      "prompt_fallback" => selected.fallback,
      "partials" => Map.new(selected.partials, fn {name, partial} -> {name, label(partial)} end)
    }
    |> Map.reject(fn {_key, value} -> is_nil(value) end)
  end

  defp label(%__MODULE__{version: :shipped}), do: "shipped"
  defp label(%__MODULE__{version: version}), do: version
end
