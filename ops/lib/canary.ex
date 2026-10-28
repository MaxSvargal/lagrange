defmodule Ops.Canary do
  @moduledoc """
  Builds each product of `ops/canary.exs` against a Lagrange checkout: a
  clone under `tmp/canary/`, then `deps.get`, `compile --warnings-as-errors`
  and `precommit` with `LAGRANGE_PATH` set, stopping at the first failing
  step (`testing/FR-295`).
  """

  @steps [
    {"deps.get", ["deps.get"]},
    {"compile", ["compile", "--warnings-as-errors"]},
    {"precommit", ["precommit"]}
  ]
  @unset ~w(MIX_ENV MIX_TARGET MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_EXS MIX_LOCKFILE LAGRANGE_PREPUSH)
  @tail 30

  @doc "The products `root`'s `ops/canary.exs` names, each `[git: source, ref: ref]`."
  def products(root), do: root |> Path.join("ops/canary.exs") |> Code.eval_file() |> elem(0)

  @doc """
  One result per product, `%{product:, status: :ok | :fail, step:, commit:, output:}`:
  the last step run, Lagrange's commit, and the tail of a failing step's output.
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
            {:error, output} -> {:fail, "fetch", output}
          end

        %{
          product: to_string(product),
          status: status,
          step: step,
          commit: commit,
          output: tail(output)
        }
      end,
      timeout: :infinity
    )
    |> Enum.map(fn {:ok, result} -> result end)
  end

  @doc "`result` as its `ok|fail PRODUCT STEP` line, a failure followed by its output."
  def line(%{status: status, product: product, step: step, commit: commit, output: output}) do
    head = "#{status} #{product} #{step} (lagrange #{commit})"
    if status == :ok, do: head, else: head <> "\n" <> indent(output)
  end

  @doc "The prepush report: every product's line, never a failure; `LAGRANGE_CANARY=0` skips it."
  def report(root) do
    if System.get_env("LAGRANGE_CANARY") == "0" do
      Mix.shell().info("canary: skipped (LAGRANGE_CANARY=0)")
    else
      for result <- run(products(root), root, Path.join(root, "tmp/canary")) do
        color = if result.status == :ok, do: :green, else: :yellow
        Mix.shell().info([color, "canary: " <> line(result)])
      end
    end

    :ok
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

      source =
        if File.dir?(Path.expand(source, root)), do: Path.expand(source, root), else: source

      git(["clone", "--quiet", "--no-checkout", source, checkout], root)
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

    Enum.reduce_while(@steps, {:ok, nil, ""}, fn {step, args}, _ ->
      case System.cmd("mix", args, cd: checkout, env: env, stderr_to_stdout: true) do
        {_, 0} -> {:cont, {:ok, step, ""}}
        {output, _} -> {:halt, {:fail, step, output}}
      end
    end)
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
