defmodule Mix.Tasks.Lagrange.Platform do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Shows, checks and connects the estate's repositories and hosts"

  @moduledoc """
  The estate's facts and connections (`deployment/FR-460`).

      mix lagrange.platform show [REPO] [--json]

  `show` prints, for REPO or the current repository, the estate's path and the source it
  was found by, the role, host, branch, mirror URL, public URL, forward, pins, consumers,
  the directory on this machine and a `prepush` repository's seat clones on its host.
  """

  @estate_reader Gatehouse.Estate

  use Mix.Task

  @impl Mix.Task
  def run(["show" | argv]), do: show(argv)

  def run(argv) do
    Mix.raise(
      "mix lagrange.platform: unknown subcommand #{inspect(Enum.join(argv, " "))}; " <>
        "use show"
    )
  end

  defp show(argv) do
    {opts, args} = parse!(argv, json: :boolean)
    located = locate!()
    name = repo!(located, args)
    facts = LagrangeHost.Platform.facts(located, name)

    if opts[:json] do
      Mix.shell().info(JSON.encode!(facts))
    else
      Mix.shell().info(render(facts))
    end
  end

  @order ~w(repo estate source pointer role host branch mirror_url public forward pins consumers dir seats)

  defp render(facts) do
    Enum.map_join(@order, "\n", fn key -> "#{key}: #{text(facts[key])}" end)
  end

  defp text(nil), do: "-"
  defp text(value) when is_binary(value), do: value
  defp text([]), do: "-"
  defp text(list) when is_list(list), do: Enum.join(list, ", ")
  defp text(map) when map == %{}, do: "-"

  defp text(map) when is_map(map),
    do: Enum.map_join(Enum.sort(map), ", ", fn {key, value} -> "#{key} #{value}" end)

  defp parse!(argv, switches) do
    case OptionParser.parse(argv, strict: switches) do
      {opts, args, []} ->
        {opts, args}

      {_opts, _args, invalid} ->
        Mix.raise(
          "mix lagrange.platform: unknown flag " <>
            Enum.map_join(invalid, ", ", fn {flag, _value} -> flag end)
        )
    end
  end

  defp locate! do
    case apply(@estate_reader, :locate, [File.cwd!()]) do
      {:ok, located} ->
        located

      {:error, message} ->
        Mix.raise(message)

      :none ->
        Mix.raise(
          "no estate found: set LAGRANGE_ESTATE, converge the host copy " <>
            "#{apply(@estate_reader, :host_copy, [])} or write the pointer #{apply(@estate_reader, :pointer, [])}"
        )
    end
  end

  defp repo!(located, [name]) do
    if Map.has_key?(located.estate.repos, name) do
      name
    else
      Mix.raise(
        "#{located.file} declares no repository #{name}; declared: " <>
          Enum.join(Enum.sort(Map.keys(located.estate.repos)), ", ")
      )
    end
  end

  defp repo!(%{repo: nil} = located, []) do
    Mix.raise(
      "#{File.cwd!()} is no repository of #{located.file}; name one of " <>
        Enum.join(Enum.sort(Map.keys(located.estate.repos)), ", ")
    )
  end

  defp repo!(located, []), do: located.repo

  defp repo!(_located, args),
    do: Mix.raise("mix lagrange.platform: one repository at most, got #{Enum.join(args, " ")}")
end
