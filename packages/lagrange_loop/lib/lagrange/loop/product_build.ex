defmodule Lagrange.Loop.ProductBuild do
  @moduledoc """
  The watch's build of its checkout before it reads loop state
  (`coding-loop/FR-1962`): `mix compile` once per tree of `HEAD`. A red build
  keeps one `build` alert for the orchestrator naming its last error line,
  and the watch holds its ticks, each logging one line: until the tree moves
  on a compiler error, else only that tick, as a build that did not finish.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Config, Git, Inbox, ServiceUnit}

  @compiler ~r/== Compilation error|\((CompileError|SyntaxError|TokenMissingError|MismatchedDelimiterError)\)|^\s*error: /m
  @transport ~r/lacks these prerequisite commits|does not hold|waits for a seat|^ssh: |Connection (refused|closed|reset|timed out)|Permission denied \(publickey|Could not resolve hostname|Host key verification failed|kex_exchange_identification/mi

  @doc """
  `:ok` once the tree of `root`'s `HEAD` built, `:held` while it does not.
  `opts[:cmd]` runs the build (`fn argv, dir -> {output, status} end`),
  default the watch's mix (`ServiceUnit.mix/1` of `opts[:elixir_lib]`,
  `coding-loop/FR-2358`), never a `mix` found on `PATH`.
  """
  @spec ensure(Path.t(), keyword()) :: :ok | :held
  def ensure(root, opts \\ []) do
    tree = Git.run!(root, ["rev-parse", "HEAD^{tree}"])

    case Process.get({__MODULE__, root}) do
      {^tree, :ok} ->
        :ok

      {^tree, {:held, reason}} ->
        held(reason, true)

      _ ->
        build(root, tree, opts)
    end
  end

  defp build(root, tree, opts) do
    cmd = opts[:cmd] || (&mix_compile(&1, &2, opts[:elixir_lib]))

    case cmd.(["compile"], root) do
      {_out, 0} ->
        safely(fn -> Inbox.close(root, "build:") end)
        Process.put({__MODULE__, root}, {tree, :ok})
        :ok

      {out, status} ->
        compiler? = status == 1 and out =~ @compiler and not (out =~ @transport)
        line = last_error(out, compiler?)
        short = String.slice(tree, 0, 12)
        config = Config.load(root)

        reason =
          "the watch holds: mix compile of tree #{short} in #{root} exited #{status}: #{line}"

        if compiler?, do: Process.put({__MODULE__, root}, {tree, {:held, reason}})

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

        held(reason, compiler?)
    end
  end

  defp held(reason, true) do
    IO.puts(:stderr, "error: #{reason}; it builds again when the tree moves")
    :held
  end

  defp held(reason, false) do
    IO.puts(
      :stderr,
      "error: #{reason}; the build did not finish, it builds again at the next tick"
    )

    :held
  end

  defp mix_compile(args, dir, elixir_lib) do
    case ServiceUnit.mix(elixir_lib || to_string(:code.lib_dir(:elixir))) do
      {:ok, mix} ->
        Lagrange.Loop.Spawn.cmd(mix, args, cd: dir, stderr_to_stdout: true, deadline: 3_600_000)

      {:error, reason} ->
        {reason, 127}
    end
  end

  # A compiler error's last line naming an error, else the last line: why the build stopped.
  defp last_error(out, compiler?) do
    lines = out |> String.split("\n", trim: true) |> Enum.map(&String.trim/1)

    (compiler? && lines |> Enum.filter(&(&1 =~ ~r/\*\* \(|error/i)) |> List.last()) ||
      List.last(lines) || ""
  end

  # The product's code may be what is missing, and the store reads it.
  defp safely(fun) do
    fun.()
  rescue
    e -> IO.puts(:stderr, "warning: build alert not recorded: " <> Exception.message(e))
  end
end
