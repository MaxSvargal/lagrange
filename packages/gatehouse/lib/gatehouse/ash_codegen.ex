defmodule Gatehouse.AshCodegen do
  @moduledoc """
  Checks each project that owns migrations against its resources
  (`platform/FR-047`). The projects come from `ash_codegen: [projects:]` in
  `.gatehouse.exs`, each `{dir, app}` or `{dir, [app]}`; none checks nothing.
  A domain two projects name is left to neither.
  """
  @moduledoc tier: :public

  alias Gatehouse.Config

  @doc "Each configured project with the apps whose `ash_domains` it migrates."
  @spec projects(Path.t()) :: [{String.t(), [atom()]}]
  def projects(root \\ Config.root()) do
    for {dir, apps} <- Keyword.get(Config.section(:ash_codegen, root), :projects, []),
        do: {dir, List.wrap(apps)}
  end

  @doc false
  @spec args(String.t(), Path.t()) :: [String.t()]
  def args(dir, root \\ Config.root()) do
    projects = projects(root)
    {^dir, apps} = List.keyfind(projects, dir, 0)
    others = for {other, apps} <- projects, other != dir, app <- apps, do: app
    domains = domains_of(apps) -- domains_of(others)

    [
      "--check",
      "--domains",
      Enum.map_join(domains, ",", &inspect/1),
      "--snapshot-path",
      Path.join([root, dir, "priv/resource_snapshots"]),
      "--migration-path",
      Path.join([root, dir, "priv/repo/migrations"])
    ]
  end

  @doc "Every Ash domain the configured projects name."
  @spec domains(Path.t()) :: [module()]
  def domains(root \\ Config.root()) do
    root |> projects() |> Enum.flat_map(&domains_of(elem(&1, 1))) |> Enum.uniq()
  end

  @doc "Checks `dirs`, every configured project when empty."
  @spec run([String.t()], Path.t()) :: :ok | {:error, String.t()}
  def run(dirs, root \\ Config.root()) do
    dirs = if dirs == [], do: Enum.map(projects(root), &elem(&1, 0)), else: dirs

    failed =
      for dir <- dirs, not current?(dir, root), do: dir

    if failed == [],
      do: :ok,
      else: {:error, "pending code generation in #{Enum.join(failed, ", ")}"}
  end

  defp domains_of(apps), do: Enum.flat_map(apps, &Config.ash_domains/1)

  defp current?(dir, root) do
    Mix.shell().info("ash.codegen --check: #{dir}")
    Mix.Task.get!("ash.codegen").run(args(dir, root))
    true
  rescue
    error ->
      Mix.shell().error(Exception.message(error))
      false
  catch
    :exit, _ -> false
  end
end
