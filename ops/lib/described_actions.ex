defmodule Ops.DescribedActions do
  @moduledoc """
  Every public action of a resource under a package's `lib/` carries a
  `description` (`docs/agents/conventions.md`, "Every public action carries
  a `description`"), except the rows of `ops/baselines/undescribed_actions.tsv`,
  which only fall.
  """

  @behaviour Gatehouse.Check

  @baseline "ops/baselines/undescribed_actions.tsv"

  @impl true
  def findings(root) do
    baseline = baseline(Path.join(root, @baseline))

    undescribed =
      for {resource, file} <- resources(root), name <- undescribed(resource) do
        {"#{inspect(resource)}.#{name}", file}
      end

    new =
      for {action, file} <- undescribed, action not in baseline do
        finding(file, "#{action} is public and has no `description`")
      end

    stale =
      for action <- baseline -- Enum.map(undescribed, &elem(&1, 0)) do
        finding(@baseline, "#{action} is described or gone; delete its row")
      end

    new ++ stale
  end

  @doc "The names of `resource`'s public actions with no `description`."
  @spec undescribed(module()) :: [atom()]
  def undescribed(resource) do
    for action <- Ash.Resource.Info.actions(resource),
        Map.get(action, :public?, true),
        action.description in [nil, ""],
        do: action.name
  end

  defp finding(file, message),
    do: %Gatehouse.Finding{rule: "described_actions", file: file, message: message}

  defp resources(root) do
    root = Path.expand(root)
    packages = Path.join(root, "packages")

    for dir <- File.ls!(packages),
        File.regular?(Path.join([packages, dir, "mix.exs"])),
        app = String.to_atom(dir),
        :ok <- [app |> Application.load() |> loaded()],
        {:ok, modules} <- [:application.get_key(app, :modules)],
        module <- modules,
        Code.ensure_loaded?(module),
        Spark.Dsl.is?(module, Ash.Resource),
        file = file(source(module), dir) do
      {module, file}
    end
    |> Enum.sort()
  end

  @doc """
  The path from the root of the file `source` names, or nil outside `lib/` of
  package `dir`. A lane's build is a copy, so `source` may lie in another worktree.
  """
  @spec file(String.t(), String.t()) :: String.t() | nil
  def file(source, dir) do
    lib = "packages/#{dir}/lib/"

    case String.split(source, "/" <> lib, parts: 2) do
      [_root, rest] -> lib <> rest
      _ -> nil
    end
  end

  defp loaded(:ok), do: :ok
  defp loaded({:error, {:already_loaded, _app}}), do: :ok
  defp loaded(error), do: error

  defp source(module), do: module.module_info(:compile)[:source] |> to_string()

  defp baseline(path) do
    for line <- path |> File.read!() |> String.split("\n", trim: true),
        not String.starts_with?(line, "#"),
        do: line |> String.split("\t") |> hd()
  end
end
