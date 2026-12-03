defmodule Gatehouse.Preflight.Assets do
  @moduledoc """
  Builds the static assets an app of the checkout lacks before a gate's
  first step (`testing/FR-1412`): an app whose `mix.exs` has an
  `assets.build` alias and whose `priv/static/assets` is missing or older
  than the newest file under `assets/` (outside `node_modules`).
  """
  @moduledoc tier: :internal

  @doc """
  Repairs every app of `root` that needs it: `{built, gaps}`, the
  `environment:` lines of the apps built and the `{input, fix}` gaps of
  those whose install or build failed.
  """
  @spec repair(Path.t()) :: {[String.t()], [Gatehouse.Preflight.gap()]}
  def repair(root) do
    results = for app <- apps(root), stale?(Path.join(root, app)), do: build(root, app)

    {for({:built, line} <- results, do: line), for({:gap, gap} <- results, do: gap)}
  end

  defp apps(root) do
    [Path.join(root, "mix.exs") | Path.wildcard(Path.join([root, "apps", "*", "mix.exs"]))]
    |> Enum.filter(&alias?/1)
    |> Enum.map(&(&1 |> Path.dirname() |> Path.relative_to(root)))
  end

  defp alias?(mix_exs) do
    case File.read(mix_exs) do
      {:ok, text} -> String.contains?(text, ~s("assets.build"))
      {:error, _} -> false
    end
  end

  defp stale?(dir) do
    File.dir?(Path.join(dir, "assets")) and built_before?(dir)
  end

  defp built_before?(dir) do
    case newest(Path.join(dir, "priv/static/assets")) do
      nil -> true
      built -> (newest(Path.join(dir, "assets")) || 0) > built
    end
  end

  defp newest(dir) do
    dir
    |> Gatehouse.SourceRules.listed("**", excluded: true)
    |> Enum.reject(&String.starts_with?(&1, "node_modules/"))
    |> Enum.map(&mtime(Path.join(dir, &1)))
    |> Enum.reject(&is_nil/1)
    |> Enum.max(fn -> nil end)
  end

  defp mtime(path) do
    case File.stat(path, time: :posix) do
      {:ok, %{mtime: mtime}} -> mtime
      {:error, _} -> nil
    end
  end

  defp build(root, app) do
    dir = Path.join(root, app)
    assets = Path.join(app, "assets")

    with :ok <- install(root, assets),
         {_out, 0} <- cmd("mix", ["assets.build"], dir) do
      {:built, "environment: built the static assets of #{name(app)} with `mix assets.build`"}
    else
      {:gap, gap} ->
        {:gap, gap}

      {out, status} ->
        {:gap,
         {"the static assets of #{name(app)} are missing or stale and `mix assets.build` exited #{status}#{tail(out)}",
          "(cd #{app} && mix assets.build)"}}
    end
  end

  defp install(root, assets) do
    lock = Path.join([root, assets, "package-lock.json"])

    if File.regular?(lock) and not File.dir?(Path.join([root, assets, "node_modules"])) do
      case cmd("npm", ["ci", "--prefix", assets], root) do
        {_out, 0} ->
          :ok

        {out, status} ->
          {:gap,
           {"#{assets}/node_modules is missing and `npm ci` exited #{status}#{tail(out)}",
            "npm ci --prefix #{assets}"}}
      end
    else
      :ok
    end
  end

  defp cmd(command, args, dir) do
    System.cmd(command, args, cd: dir, stderr_to_stdout: true)
  rescue
    e in ErlangError -> {Exception.message(e), 127}
  end

  defp name("."), do: "the root app"
  defp name(app), do: app

  defp tail(out) do
    case out |> String.split("\n", trim: true) |> List.last() do
      nil -> ""
      line -> ": " <> String.trim(line)
    end
  end
end
