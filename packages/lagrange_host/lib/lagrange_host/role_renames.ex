defmodule LagrangeHost.RoleRenames do
  @moduledoc """
  The `lagrange_` names and map keys a diff drops from a role's `defaults/main.yml` with no row in the old-name
  table (`deployment/FR-1614`), compared with where HEAD left the base. A default whose values are all maps is a
  table of named rows, and its keys are not compared.
  """

  @table "packages/lagrange_host/priv/ansible/roles/base/vars/old_names.yml"
  @defaults ~r{^packages/[^/]+/priv/ansible/roles/[^/]+/defaults/main\.yml$}

  @doc "The old-name table, relative to the repository root."
  @spec table() :: String.t()
  def table, do: @table

  @doc "`:ok`, or a refusal naming each dropped name or key and the table; a root git cannot compare passes."
  @spec check(Path.t(), String.t()) :: :ok | {:error, String.t()}
  def check(root, base) do
    with {:ok, fork} <- git(root, ["merge-base", base, "HEAD"]),
         {:ok, listed} <- git(root, ["ls-tree", "-r", "--name-only", fork, "--", "packages"]) do
      covered = covered(root)

      dropped =
        for path <- String.split(listed, "\n", trim: true),
            Regex.match?(@defaults, path),
            {:ok, text} <- [git(root, ["show", "#{fork}:#{path}"])],
            name <- dropped(parse(text), read(Path.join(root, path))),
            name not in covered,
            do: "#{name} (#{path})"

      case dropped do
        [] ->
          :ok

        dropped ->
          {:error,
           "the diff drops #{Enum.join(dropped, ", ")} from a role's defaults with no row in #{@table}; " <>
             "add {old, new, until} there so an inventory under the old name still converges for one release"}
      end
    else
      {:error, _} -> :ok
    end
  end

  defp dropped(old, new) do
    Enum.flat_map(old, fn
      {"lagrange_" <> _ = name, value} ->
        cond do
          not Map.has_key?(new, name) ->
            [name]

          keyed?(value) and is_map(new[name]) ->
            for key <- keys(value) -- keys(new[name]), do: "#{name}.#{key}"

          true ->
            []
        end

      _other ->
        []
    end)
  end

  defp keyed?(%{} = map), do: map_size(map) > 0 and not Enum.all?(Map.values(map), &is_map/1)
  defp keyed?(_value), do: false

  defp keys(map), do: map |> Map.keys() |> Enum.map(&to_string/1)

  defp covered(root) do
    case read(Path.join(root, @table)) do
      %{"lagrange_old_name_rows" => rows} when is_list(rows) ->
        for %{"old" => old} <- rows, do: old

      _none ->
        []
    end
  end

  defp read(path) do
    case File.read(path) do
      {:ok, text} -> parse(text)
      {:error, _} -> %{}
    end
  end

  defp parse(text) do
    case YamlElixir.read_from_string(text) do
      {:ok, %{} = vars} -> vars
      _other -> %{}
    end
  end

  defp git(root, args) do
    case System.cmd("git", ["-C", root | args], stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, out}
    end
  end
end
