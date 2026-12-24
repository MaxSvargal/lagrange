defmodule Lagrange.Loop.ProductBuild do
  @moduledoc """
  The watch's build of its checkout before it reads loop state
  (`coding-loop/FR-1962`): `mix compile` once per tree of `HEAD`. A red build
  keeps one `build` alert for the orchestrator naming its last error line,
  and the watch holds its ticks, each logging one line: until the tree moves
  on a compiler error, else only that tick, as a build that did not finish.
  A tick held on a compiler error first moves the checkout to its base
  (`Lagrange.Loop.Pin.advance/4`) and builds again when that moves the tree.
  The build runs in the checkout's own build root, `_build`, never the
  runtime's of `MIX_BUILD_ROOT`. A dependency that does not compile beside
  dangling links there has them pointed at `deps/` and builds once more; the
  links left dangling join the reason. A compiler error naming a module a
  dependency's ebin holds is a stale dependency: its family (the deps named
  as its first `_` segment, or starting with it and `_`) is force-compiled
  once and built again, and the reason names it and the command. A held tree
  builds again when its build root's compile manifests or `mix.lock` change.
  This is the build of a checkout with no build stamp, a first boot: a green one
  is stamped, and later trees are built beside the running watch
  (`Lagrange.Loop.NextBuild`, `coding-loop/FR-742`), which holds no tick.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Config, Git, Inbox, NextBuild, Pin, PrivateBuild, ServiceUnit}

  @compiler ~r/== Compilation error|\((CompileError|SyntaxError|TokenMissingError|MismatchedDelimiterError)\)|^\s*error: /m
  @unfetched "Can't continue due to errors on dependencies"
  @transport ~r/lacks these prerequisite commits|does not hold|waits for a seat|^ssh: |Connection (refused|closed|reset|timed out)|Permission denied \(publickey|Could not resolve hostname|Host key verification failed|kex_exchange_identification/mi

  @doc """
  `:ok` once the tree of `root`'s `HEAD` built, `:held` while it does not; a
  checkout whose build is stamped, or whose deps are not those of its
  `mix.lock`, is `:ok`: the tick makes its next build.
  `opts[:cmd]` runs the build (`fn argv, dir -> {output, status} end`),
  default the watch's mix (`ServiceUnit.mix/1` of `opts[:elixir_lib]`,
  `coding-loop/FR-2358`), never a `mix` found on `PATH`. `opts[:base]` is the
  base a held checkout moves to, default `Gatehouse.Base.ref/1`.
  """
  @spec ensure(Path.t(), keyword()) :: :ok | :held
  def ensure(root, opts \\ []) do
    if NextBuild.built(root) || NextBuild.refetch?(root),
      do: :ok,
      else: first(root, tree(root), opts)
  end

  defp first(root, tree, opts) do
    case Process.get({__MODULE__, root}) do
      {^tree, {:held, reason, stamp}} ->
        case advanced(root, tree, opts) do
          ^tree -> if stamp(root) == stamp, do: held(reason, true), else: build(root, tree, opts)
          moved -> build(root, moved, opts)
        end

      _ ->
        build(root, tree, opts)
    end
  end

  defp tree(root), do: Git.run!(root, ["rev-parse", "HEAD^{tree}"])

  defp advanced(root, tree, opts) do
    base = opts[:base] || Gatehouse.Base.ref(root)
    Pin.advance(root, base, Git.pending(root, base), opts)
    tree(root)
  rescue
    e ->
      IO.puts(:stderr, "warning: the held checkout did not move: " <> Exception.message(e))
      tree
  end

  defp stamp(root) do
    manifests = Path.wildcard(Path.join(root, "_build/*/lib/*/.mix/*"), match_dot: true)
    paths = [Path.join(root, "mix.lock") | manifests]

    for path <- paths,
        {:ok, %File.Stat{mtime: mtime}} <- [File.stat(path, time: :posix)],
        reduce: 0,
        do: (acc -> max(acc, mtime))
  end

  defp build(root, tree, opts) do
    case compile(root, cmd(opts)) do
      {_out, 0} ->
        NextBuild.stamp(root)
        safely(fn -> Inbox.close(root, "build:") end)
        :ok

      {out, status, note} ->
        if out =~ @unfetched and File.regular?(Path.join(root, "mix.lock")),
          do: NextBuild.fetched(root, false),
          else: red(root, tree, {out, status, note})
    end
  end

  defp red(root, tree, {out, status, note}) do
    compiler? = compiler?(out, status)
    line = last_error(out, compiler?) <> note
    short = String.slice(tree, 0, 12)
    config = Config.load(root)

    reason =
      "the watch holds: mix compile of tree #{short} in #{root} exited #{status}: #{line}"

    if compiler?, do: Process.put({__MODULE__, root}, {tree, {:held, reason, stamp(root)}})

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

  @doc """
  Builds the checkout `dir` as `ensure/2` does, for the next build beside the
  running one: `:ok`, or `{:error, reason, compiler?}`, `compiler?` when a
  compiler error stopped it, which only another tree mends.
  """
  @spec compiled(Path.t(), keyword()) :: :ok | {:error, String.t(), boolean()}
  def compiled(dir, opts) do
    case compile(dir, cmd(opts)) do
      {_out, 0} ->
        :ok

      {out, status, note} ->
        compiler? = compiler?(out, status)
        {:error, "mix compile exited #{status}: #{last_error(out, compiler?)}#{note}", compiler?}
    end
  end

  defp cmd(opts), do: opts[:cmd] || (&mix_compile(&1, &2, opts[:elixir_lib]))

  defp compiler?(out, status), do: status == 1 and out =~ @compiler and not (out =~ @transport)

  defp compile(root, cmd) do
    with {out, status} when status != 0 <- cmd.(["compile"], root),
         {out, status, _note} = failed <- relinked(root, cmd, {out, status, ""}) do
      forced(root, cmd, failed, compiler?(out, status) && stale(root, out))
    end
  end

  defp relinked(root, cmd, {out, _status, _note} = failed) do
    build = Path.join(root, "_build")

    with true <- out =~ "could not compile dependency",
         [_ | _] = before <- PrivateBuild.dangling(build),
         left when left != before <- PrivateBuild.relink(build, Path.join(root, "deps")),
         {out, status} when status != 0 <- cmd.(["compile"], root) do
      {out, status, links(left)}
    else
      {_out, 0} = ok -> ok
      [_ | _] = left -> put_elem(failed, 2, links(left))
      _ -> failed
    end
  end

  defp forced(_root, _cmd, failed, stale) when stale in [false, nil], do: failed

  defp forced(root, cmd, {out, status, note}, {apps, family}) do
    args = ["deps.compile" | family] ++ ["--force"]
    fix = "stale dependency #{Enum.join(apps, ", ")}: ran mix #{Enum.join(args, " ")}"

    case cmd.(args, root) do
      {_, 0} ->
        case cmd.(["compile"], root) do
          {_, 0} = ok ->
            IO.puts(:stderr, "warning: the watch's build found a #{fix}")
            ok

          {out, status} ->
            {out, status, note <> "; " <> fix}
        end

      {_, code} ->
        {out, status, note <> "; " <> fix <> ", which exited #{code}"}
    end
  end

  # The deps whose ebin holds a module an error line names, with their families in deps/.
  defp stale(root, out) do
    deps = Path.join(root, "deps")

    apps =
      for line <- String.split(out, "\n"),
          line =~ "** (",
          [mod] <- Regex.scan(~r/\b[A-Z]\w*(?:\.[A-Z]\w*)*/, line),
          beam <- Path.wildcard(Path.join(root, "_build/*/lib/*/ebin/Elixir.#{mod}.beam")),
          app = beam |> Path.dirname() |> Path.dirname() |> Path.basename(),
          File.dir?(Path.join(deps, app)),
          uniq: true,
          do: app

    prefixes = apps |> Enum.map(&hd(String.split(&1, "_"))) |> Enum.uniq()

    family =
      for {:ok, names} <- [File.ls(deps)],
          name <- Enum.sort(names),
          Enum.any?(prefixes, &(name == &1 or String.starts_with?(name, &1 <> "_"))),
          do: name

    if apps != [], do: {Enum.sort(apps), family}
  end

  defp links([]), do: ""

  defp links(dangling),
    do:
      "; dangling links in the build root: " <>
        Enum.map_join(dangling, ", ", &"#{Path.basename(Path.dirname(&1))} #{&1}")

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
