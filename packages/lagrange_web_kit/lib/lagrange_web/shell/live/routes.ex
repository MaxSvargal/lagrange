defmodule LagrangeWeb.Shell.Live.Routes do
  @moduledoc """
  Looks up which module answers a surface's press or message in the maps the
  product writes. A message is looked up by its tag: a tuple's first element,
  a struct's module, or the atom itself.
  """
  @moduledoc tier: :public

  @doc "The module `routes` names for the press `event`."
  @spec event(map(), String.t()) :: {:ok, module()} | :error
  def event(routes, event), do: Map.fetch(routes, event)

  @doc "The module `routes` names for `message`, by its tag."
  @spec message(map(), term()) :: {:ok, module()} | :error
  def message(routes, message), do: Map.fetch(routes, tag(message))

  @doc "Every key `module` answers across `routes`, sorted."
  @spec owned_by([map()], module()) :: [term()]
  def owned_by(routes, module) do
    routes
    |> Enum.flat_map(&Map.to_list/1)
    |> Enum.filter(fn {_key, owner} -> owner == module end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc "A message's tag, or `nil` for a message with none."
  @spec tag(term()) :: term()
  def tag(message) when is_tuple(message) and tuple_size(message) > 0, do: elem(message, 0)
  def tag(%{__struct__: module}), do: module
  def tag(message) when is_atom(message), do: message
  def tag(_untagged), do: nil
end
