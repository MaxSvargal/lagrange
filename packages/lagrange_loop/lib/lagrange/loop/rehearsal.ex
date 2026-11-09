defmodule Lagrange.Loop.Rehearsal do
  @moduledoc """
  One real attended coder turn on a scratch repository, recorded as
  `openspec/changes/CHANGE/rehearsal.txt` for the `loop.rehearsal` gate step
  (`coding-loop/FR-246`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Config, Git, Runner, Status, Worktree}

  @lib "packages/lagrange_loop/lib"
  @families ~w(haiku sonnet opus)

  @doc """
  Rehearses `change` of the checkout at `root`: `{:ok, :converged, path}`,
  or `{:error, text}`. Options: `:model` (default the cheapest of the loop's
  model table), `:executable` (the agent CLI, default `claude`),
  `:scratch` (the scratch directory), `:profile` and `:progress`.
  """
  @spec run(Path.t(), String.t(), keyword()) ::
          {:ok, :converged, Path.t()} | {:error, String.t()}
  def run(root, change, opts \\ []) do
    model = opts[:model] || cheapest(Config.load(root))
    executable = Keyword.get(opts, :executable, "claude")

    scratch =
      opts[:scratch] ||
        Path.join(System.tmp_dir!(), "lagrange-rehearsal-#{System.unique_integer([:positive])}")

    with {:ok, tree} <- tree(root),
         {:ok, version} <- version(executable) do
      try do
        product = scratch!(scratch, model)

        result =
          Runner.run(
            product,
            ["rehearsal"],
            [
              agent_opts: [executable: executable],
              check: &check/4,
              prepare: false,
              preflight: false,
              land: false,
              worktrees: Path.join(scratch, "worktrees")
            ] ++ Keyword.take(opts, [:profile, :progress])
          )

        record(root, change, result, product, version, model, tree)
      after
        File.rm_rf(scratch)
      end
    end
  end

  defp record(root, change, {:ok, :converged, _loop}, product, version, model, tree) do
    path = Path.join([root, "openspec", "changes", change, "rehearsal.txt"])

    File.write!(path, """
    cli: #{version}
    model: #{model}
    tree: #{tree}
    outcome: converged
    status:
    #{indent(Status.report(product))}
    """)

    {:ok, :converged, path}
  end

  defp record(_root, _change, {:ok, outcome, _loop}, product, _version, _model, _tree),
    do: {:error, "the rehearsal ended #{outcome}:\n#{indent(Status.report(product))}"}

  defp record(_root, _change, {:refused, reasons}, _product, _version, _model, _tree),
    do: {:error, "the rehearsal refused to start: " <> Enum.join(reasons, "; ")}

  defp indent(text),
    do: text |> String.split("\n", trim: true) |> Enum.map_join("\n", &("  " <> &1))

  defp cheapest(config) do
    names =
      for {_role, by_radius} <- config[:models], {_radius, entry} <- by_radius, do: entry[:model]

    Enum.min_by(names, fn name ->
      Enum.find_index(@families, &String.contains?(name, &1)) || length(@families)
    end)
  end

  defp tree(root) do
    with tree when is_binary(tree) <- Gatehouse.Gates.tree_hash(root),
         {sub, 0} <-
           System.cmd("git", ["rev-parse", "#{tree}:#{@lib}"], cd: root, stderr_to_stdout: true) do
      {:ok, String.trim(sub)}
    else
      _ -> {:error, "#{root} holds no #{@lib}: rehearse runs in the Lagrange checkout"}
    end
  end

  defp version(executable) do
    case System.find_executable(executable) &&
           System.cmd(executable, ["--version"], stderr_to_stdout: true) do
      {out, 0} -> {:ok, out |> String.split() |> hd()}
      _ -> {:error, "the agent CLI #{executable} is not on PATH or gives no version"}
    end
  end

  defp check(dir, _gate, _base, _opts),
    do: %{
      passed: true,
      gaming: false,
      findings: [],
      failing: [],
      environment: nil,
      tree: Worktree.snapshot_tree(dir)
    }

  defp scratch!(scratch, model) do
    product = Path.join(scratch, "product")
    change = Path.join([product, "openspec", "changes", "rehearsal"])
    File.mkdir_p!(change)

    other = if model == "sonnet", do: "opus", else: "sonnet"

    File.write!(Path.join(product, ".gatehouse.exs"), """
    [
      extensions: [Lagrange.Loop.Config],
      loop: [models: [coder: #{inspect(model)}, fallback: #{inspect(other)}, reviewer: #{inspect(other)}]]
    ]
    """)

    File.write!(Path.join(change, "proposal.md"), "# rehearsal\n")

    File.write!(
      Path.join(change, ".openspec.yaml"),
      "schema: lagrange\nblast_radius: contained\n"
    )

    File.write!(
      Path.join(change, "tasks.md"),
      "## 1. Work\n\n- [ ] 1.1 Write lib/a.ex holding `defmodule A do end`\n"
    )

    Git.run!(product, ["init", "-q", "-b", "main"])

    for {key, value} <- [
          {"user.name", "Loop"},
          {"user.email", "loop@example.com"},
          {"commit.gpgsign", "false"}
        ],
        do: Git.run!(product, ["config", key, value])

    Git.run!(product, ["add", "-A"])
    Git.run!(product, ["commit", "-q", "-m", "rehearsal"])
    product
  end
end
