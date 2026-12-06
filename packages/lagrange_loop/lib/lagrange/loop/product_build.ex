defmodule Lagrange.Loop.ProductBuild do
  @moduledoc """
  The watch's build of its checkout before it reads loop state
  (`coding-loop/FR-1962`): `mix compile` once per tree of `HEAD`. A red build
  keeps one `build` alert for the orchestrator naming its last error line,
  and the watch holds its ticks, each logging one line: until the tree moves
  on a compiler error, else until `build_retry:` seconds pass and it builds again.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Config, Git, Inbox}

  @compiler ~r/== Compilation error|\((CompileError|SyntaxError|TokenMissingError|MismatchedDelimiterError)\)|^\s*error: /m
  @transport ~r/lacks these prerequisite commits|does not hold|waits for a seat|^ssh: |Connection (refused|closed|reset|timed out)|Permission denied \(publickey|Could not resolve hostname|Host key verification failed|kex_exchange_identification/mi

  @doc """
  `:ok` once the tree of `root`'s `HEAD` built, `:held` while it does not.
  `opts[:cmd]` runs the build (`fn argv, dir -> {output, status} end`);
  `opts[:now]` is the clock.
  """
  @spec ensure(Path.t(), keyword()) :: :ok | :held
  def ensure(root, opts \\ []) do
    tree = Git.run!(root, ["rev-parse", "HEAD^{tree}"])
    now = opts[:now] || DateTime.utc_now()

    case Process.get({__MODULE__, root}) do
      {^tree, :ok} ->
        :ok

      {^tree, {:held, reason, until}} ->
        if due?(until, now), do: build(root, tree, now, opts), else: held(reason, until)

      _ ->
        build(root, tree, now, opts)
    end
  end

  defp build(root, tree, now, opts) do
    case (opts[:cmd] || (&mix_compile/2)).(["compile"], root) do
      {_out, 0} ->
        safely(fn -> Inbox.close(root, "build:") end)
        Process.put({__MODULE__, root}, {tree, :ok})
        :ok

      {out, status} ->
        line = last_error(out)
        short = String.slice(tree, 0, 12)
        config = Config.load(root)

        reason =
          "the watch holds: mix compile of tree #{short} in #{root} exited #{status}: #{line}"

        until =
          if out =~ @transport or not (out =~ @compiler),
            do: DateTime.add(now, config[:build_retry], :second),
            else: :moved

        Process.put({__MODULE__, root}, {tree, {:held, reason, until}})

        safely(fn ->
          Inbox.alert(root, config, %{
            kind: "build",
            addressee: "orchestrator",
            key: "build:" <> tree,
            reason: reason,
            evidence: "mix compile in #{root}",
            data: %{"tree" => tree, "status" => status, "line" => line}
          })
        end)

        held(reason, until)
    end
  end

  defp due?(:moved, _now), do: false
  defp due?(until, now), do: DateTime.compare(now, until) != :lt

  defp held(reason, :moved) do
    IO.puts(:stderr, "error: #{reason}; it builds again when the tree moves")
    :held
  end

  defp held(reason, until) do
    at = until |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    IO.puts(:stderr, "error: #{reason}; not a compiler error, it builds again at #{at}")
    :held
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
