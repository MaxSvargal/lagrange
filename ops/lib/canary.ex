defmodule Ops.Canary do
  @moduledoc """
  Builds each product of `ops/canary.exs` against a Lagrange checkout: a
  clone under `tmp/canary/`, then `deps.get` in the dev and test envs and
  `compile --warnings-as-errors`, which stop at a failure, then `usage_rules.sync
  --yes` when `mix.exs` holds a `usage_rules:` config, as `mix
  lagrange.upgrade` runs it after the pin moves, `precommit --all` and
  `test`, each run whatever the others did, all with `LAGRANGE_PATH` set
  (`testing/FR-295`). A failure warns and names every failed step; a product
  that cannot be fetched is skipped (`testing/FR-923`). A product declared
  `blocking: true` fails the step instead (`testing/FR-295`).
  """

  # A path dependency's `only: :test` children are fetched only under the
  # test env, where `precommit` and `test` run.
  @setup [
    {"deps.get", ["deps.get"], nil},
    {"deps.get", ["deps.get"], "test"},
    {"compile", ["compile", "--warnings-as-errors"], nil}
  ]
  @checks [
    {"usage_rules.sync", ["usage_rules.sync", "--yes"]},
    {"precommit", ["precommit", "--all"]},
    {"test", ["test"]}
  ]
  @skills_config ~r/\busage_rules:/
  @unset ~w(MIX_ENV MIX_TARGET MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_EXS MIX_LOCKFILE LAGRANGE_PREPUSH)
  @tail 30
  @gate_failure ~r/precommit: \d+ failed, \d+ skipped: ([^\n]+)/

  @doc "The products `root`'s `ops/canary.exs` names, each `[git: source, ref: ref]` and an optional `blocking: true`."
  def products(root), do: root |> Path.join("ops/canary.exs") |> Code.eval_file() |> elem(0)

  @doc """
  One result per product, `%{product:, status: :ok | :fail | :skipped, step:,
  commit:, output:, blocking:}`: the last step run or every failed one,
  Lagrange's commit, the tail of each failed step's output, and whether a
  failure fails the gate.
  """
  def run(products, root, dir) do
    commit = commit(root)

    products
    |> Enum.sort()
    |> Task.async_stream(
      fn {product, source} ->
        checkout = Path.join(dir, to_string(product))

        {status, step, output} =
          case fetch(source, checkout, root) do
            :ok -> build(checkout, root)
            {:error, output} -> {:skipped, "fetch", tail(output)}
          end

        %{
          product: to_string(product),
          status: status,
          step: step,
          commit: commit,
          output: output,
          blocking: Keyword.get(source, :blocking, false)
        }
      end,
      timeout: :infinity
    )
    |> Enum.map(fn {:ok, result} -> result end)
  end

  @doc "`result` as its `ok|fail|skipped PRODUCT STEP` line, a failure followed by its output."
  def line(%{status: :ok} = result), do: headline(result)
  def line(result), do: headline(result) <> "\n" <> indent(result.output)

  defp headline(%{status: status, product: product, step: step, commit: commit}),
    do: "#{status} #{product} #{step} (lagrange #{commit})"

  @doc """
  The prepush report: every product's line, then the step's outcome. A
  blocking product that failed or was not fetched is `{:error, lines}`, else a
  failed product is `{:warned, lines}`, else an unfetched one is `{:skipped,
  lines}`; `LAGRANGE_CANARY=0` skips it. Only a blocking product fails the gate.
  """
  @spec report(Path.t(), String.t() | nil) ::
          :ok | {:error, String.t()} | {:warned, String.t()} | {:skipped, String.t()}
  def report(root, switch \\ System.get_env("LAGRANGE_CANARY")) do
    if switch == "0" do
      Mix.shell().info("canary: skipped (LAGRANGE_CANARY=0)")
      {:skipped, "LAGRANGE_CANARY=0"}
    else
      results = run(products(root), root, Path.join(root, "tmp/canary"))

      for result <- results do
        color = if result.status == :ok, do: :green, else: :yellow
        Mix.shell().info([color, "canary: " <> line(result)])
      end

      outcome(results)
    end
  end

  defp outcome(results) do
    blocking =
      for %{blocking: true, status: status} = result <- results,
          status != :ok,
          do: headline(result)

    fails = for %{status: :fail} = result <- results, do: headline(result)
    skips = for %{status: :skipped} = result <- results, do: headline(result)

    cond do
      blocking != [] -> {:error, "a blocking product did not pass: " <> Enum.join(blocking, "; ")}
      fails != [] -> {:warned, Enum.join(fails ++ skips, "; ")}
      skips != [] -> {:skipped, Enum.join(skips, "; ")}
      true -> :ok
    end
  end

  @doc """
  The commit each product's ref resolves to, as one string for the step's
  ledger row; `nil` when a product's cannot be read (`testing/FR-923`).
  """
  @spec stamp(Path.t()) :: String.t() | nil
  def stamp(root) do
    resolved =
      for {product, source} <- Enum.sort(products(root)) do
        {product, resolve(source, root)}
      end

    if Enum.all?(resolved, &elem(&1, 1)),
      do: Enum.map_join(resolved, ",", fn {product, sha} -> "#{product}=#{sha}" end)
  end

  defp resolve(source, root) do
    args = ["ls-remote", location(source[:git], root), Keyword.fetch!(source, :ref)]

    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {output, 0} -> output |> String.split() |> List.first()
      _unreachable -> nil
    end
  end

  defp location(source, root) do
    if File.dir?(Path.expand(source, root)), do: Path.expand(source, root), else: source
  end

  defp fetch(source, checkout, root) do
    ref = Keyword.fetch!(source, :ref)

    with :ok <- clone(source[:git], checkout, root),
         :ok <- git(["fetch", "--quiet", "origin", ref], checkout),
         :ok <- git(["checkout", "--quiet", "--force", "FETCH_HEAD"], checkout) do
      git(["clean", "-fdq"], checkout)
    end
  end

  defp clone(source, checkout, root) do
    if File.dir?(Path.join(checkout, ".git")) do
      :ok
    else
      File.mkdir_p!(Path.dirname(checkout))
      git(["clone", "--quiet", "--no-checkout", location(source, root), checkout], root)
    end
  end

  defp git(args, cd) do
    case System.cmd("git", args, cd: cd, stderr_to_stdout: true) do
      {_, 0} -> :ok
      {output, _} -> {:error, output}
    end
  end

  defp build(checkout, root) do
    env = [{"LAGRANGE_PATH", root} | Enum.map(@unset, &{&1, nil})]
    skills? = checkout |> Path.join("mix.exs") |> File.read!() |> String.match?(@skills_config)
    checks = Enum.reject(@checks, &(elem(&1, 0) == "usage_rules.sync" and not skills?))

    with :ok <- setup(checkout, env) do
      failures =
        for {step, args} <- checks,
            {output, status} = mix(args, checkout, env),
            status != 0,
            do: {named(step, output), output}

      case failures do
        [] ->
          {:ok, checks |> List.last() |> elem(0), ""}

        _ ->
          {:fail, Enum.map_join(failures, ", ", &elem(&1, 0)),
           Enum.map_join(failures, "\n", fn {step, output} -> "#{step}:\n" <> tail(output) end)}
      end
    end
  end

  defp setup(checkout, env) do
    Enum.reduce_while(@setup, :ok, fn {step, args, mix_env}, :ok ->
      case mix(args, checkout, List.keystore(env, "MIX_ENV", 0, {"MIX_ENV", mix_env})) do
        {_, 0} -> {:cont, :ok}
        {output, _} -> {:halt, {:fail, step, tail(output)}}
      end
    end)
  end

  defp mix(args, checkout, env),
    do: System.cmd("mix", args, cd: checkout, env: env, stderr_to_stdout: true)

  defp named(step, output) do
    case Regex.run(@gate_failure, output) do
      [_, failed] -> "#{step}: #{failed}"
      nil -> step
    end
  end

  defp commit(root) do
    case System.cmd("git", ["rev-parse", "--short", "HEAD"], cd: root, stderr_to_stdout: true) do
      {sha, 0} -> String.trim(sha)
      _ -> "unknown"
    end
  end

  defp tail(output),
    do:
      output
      |> String.trim_trailing()
      |> String.split("\n")
      |> Enum.take(-@tail)
      |> Enum.join("\n")

  defp indent(text), do: text |> String.split("\n") |> Enum.map_join("\n", &("  " <> &1))
end
