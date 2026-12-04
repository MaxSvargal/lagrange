defmodule Ops.GeneratedApps do
  @moduledoc """
  Generates one application per fixture plan of `lagrange_gen` and compiles
  it with warnings as errors; a warning from a file the generator wrote fails,
  one only from a dependency is printed (`platform/FR-233`).
  """

  @app "shop"
  @plans "packages/lagrange_gen/test/fixtures/plans"
  @location ~r/^\s*(?:[└├]─\s+)?((?:[\w.\-]+\/)*[\w.\-]+\.exs?):(\d+)(?::\d+)?:/u

  @doc "Generates and compiles every fixture plan under `root` into `dir`."
  @spec check(Path.t(), Path.t()) :: :ok
  def check(root, dir \\ "tmp/generated") do
    for plan <- Enum.sort(Path.wildcard(Path.join([root, @plans, "*.json"]))) do
      name = Path.basename(plan, ".json")
      target = Path.expand(name, Path.expand(dir, root))
      generate(root, plan, target)

      {output, _status} =
        System.cmd("mix", ~w(compile --warnings-as-errors),
          cd: target,
          env: Ops.Starter.env(),
          stderr_to_stdout: true
        )

      verdict!(name, @app, output)
    end

    :ok
  end

  defp generate(root, plan, dir) do
    File.rm_rf!(dir)
    decoded = LagrangeGen.Plan.with_items(LagrangeGen.Plan.decode!(File.read!(plan)))
    render = if decoded.render == "live", do: "live", else: "plain"
    Mix.Task.rerun("lagrange_gen.new", [dir, "--render", render, "--app", @app])
    Ops.Starter.share_deps(root, dir)
    File.mkdir_p!(Path.join(dir, ".lagrange"))
    File.cp!(plan, Path.join(dir, ".lagrange/plan.json"))
    label = "generated #{Path.basename(plan, ".json")}"

    for item <- decoded.items,
        Mix.Task.get("lagrange_gen.gen." <> item),
        do:
          Ops.Starter.mix!(dir, ["lagrange_gen.gen." <> item, "--yes"], Ops.Starter.env(), label)

    Ops.Starter.mix!(
      dir,
      ~w(lagrange_gen.gen.plan .lagrange/plan.json --yes),
      Ops.Starter.env(),
      label
    )
  end

  @doc "Raises naming `plan` and each place of a generator warning in `output`; prints the rest."
  @spec verdict!(String.t(), String.t(), String.t()) :: :ok
  def verdict!(plan, app, output) do
    case warnings(output, app) do
      [] ->
        if output =~ ~r/^\s*warning: /m,
          do: Mix.shell().info("generated #{plan}: dependency warnings only\n" <> output)

        :ok

      found ->
        Mix.raise(
          "generated #{plan}: the generator's files compile with warnings:\n" <>
            Enum.map_join(found, "\n", fn {file, line, message} ->
              "  #{file}:#{line}: #{message}"
            end)
        )
    end
  end

  @doc """
  Each `{file, line, message}` of a warning in `output` from `app`'s own `lib/` or
  `test/`, leaving out a dependency's, named by its path or by the `==> dep`
  section it was compiled in.
  """
  @spec warnings(String.t(), String.t()) :: [{String.t(), pos_integer(), String.t()}]
  def warnings(output, app) do
    output
    |> String.split("\n")
    |> Enum.reduce({nil, nil, []}, fn line, {section, warning, found} ->
      cond do
        match = Regex.run(~r/^==> (\S+)/, line) ->
          {Enum.at(match, 1), nil, found}

        match = Regex.run(~r/^\s*warning: (.*)$/, line) ->
          {section, Enum.at(match, 1), found}

        String.trim(line) == "" ->
          {section, nil, found}

        warning && section in [nil, app] ->
          {section, warning, located(line, warning, found)}

        true ->
          {section, warning, found}
      end
    end)
    |> elem(2)
    |> Enum.reverse()
    |> Enum.uniq()
  end

  defp located(line, warning, found) do
    with [_, file, number] <- Regex.run(@location, line),
         true <- String.starts_with?(file, ["lib/", "test/"]) do
      [{file, String.to_integer(number), warning} | found]
    else
      _ -> found
    end
  end
end
