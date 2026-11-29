defmodule Lagrange.Loop.ProductBuild do
  @moduledoc """
  The watch's build of its checkout before it reads loop state
  (`coding-loop/FR-1962`): `mix compile` once per tree of `HEAD`. A red build
  keeps one `build` alert for the orchestrator naming its last error line,
  and the watch holds its ticks until the tree moves.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Config, Git, Inbox}

  @doc """
  `:ok` once the tree of `root`'s `HEAD` built, `:held` while it does not.
  `opts[:cmd]` runs the build (`fn argv, dir -> {output, status} end`).
  """
  @spec ensure(Path.t(), keyword()) :: :ok | :held
  def ensure(root, opts \\ []) do
    tree = Git.run!(root, ["rev-parse", "HEAD^{tree}"])

    case Process.get({__MODULE__, root}) do
      {^tree, result} ->
        result

      _ ->
        result = build(root, tree, opts[:cmd] || (&mix_compile/2))
        Process.put({__MODULE__, root}, {tree, result})
        result
    end
  end

  defp build(root, tree, cmd) do
    case cmd.(["compile"], root) do
      {_out, 0} ->
        safely(fn -> Inbox.close(root, "build:") end)
        :ok

      {out, status} ->
        line = last_error(out)
        short = String.slice(tree, 0, 12)

        reason =
          "the watch holds: mix compile of tree #{short} in #{root} exited #{status}: #{line}"

        IO.puts(:stderr, "error: " <> reason)

        safely(fn ->
          Inbox.alert(root, Config.load(root), %{
            kind: "build",
            addressee: "orchestrator",
            key: "build:" <> tree,
            reason: reason,
            evidence: "mix compile in #{root}",
            data: %{"tree" => tree, "status" => status, "line" => line}
          })
        end)

        :held
    end
  end

  defp mix_compile(args, dir),
    do: System.cmd("mix", args, cd: dir, stderr_to_stdout: true)

  # The last line that names an error, else the last line.
  defp last_error(out) do
    lines = out |> String.split("\n", trim: true) |> Enum.map(&String.trim/1)

    Enum.filter(lines, &(&1 =~ ~r/\*\* \(|error/i)) |> List.last() || List.last(lines) || ""
  end

  # The product's code may be what is missing, and the store reads it.
  defp safely(fun) do
    fun.()
  rescue
    e -> IO.puts(:stderr, "warning: build alert not recorded: " <> Exception.message(e))
  end
end
