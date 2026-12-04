defmodule LagrangeHost.RoleDefaults do
  @moduledoc """
  The one reader of a package role's `defaults/main.yml`. A caller that needs several values
  of one role reads its map once with `read/1`.
  """

  @doc "The defaults of package role `role`."
  @spec read(String.t()) :: map()
  def read(role) do
    Path.join(LagrangeHost.package_roles(), role <> "/defaults/main.yml")
    |> YamlElixir.read_from_file!()
  end

  @doc "The default `name` of package role `role`; raises when the role sets none."
  @spec fetch!(String.t(), String.t()) :: term()
  def fetch!(role, name), do: role |> read() |> Map.fetch!(name)
end
