defmodule Gatehouse.Generated do
  @moduledoc """
  A hand edit to a generated file fails the gate (`testing/FR-1007`).

  Each row of `.gatehouse.exs` `generated:` is `{glob, writer}` or
  `{glob, writer, heavy: true}`: the files the glob matches and the shell
  command, run at the project root, that rewrites them. When the diff
  touches a matched file, the writer runs in a scratch worktree of the
  tree and any matched file whose bytes differ from the tree's fails,
  with the writer as the fix. A `heavy: true` row (Docker, the network)
  runs only when `heavy: true` is asked, as prepush does.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Config, Touched}

  @type row :: %{glob: String.t(), writer: String.t(), heavy: boolean()}

  @doc "The `generated:` rows of the project at `root`."
  @spec rows(Path.t()) :: [row()]
  def rows(root) do
    for row <- Config.get(:generated, [], root) do
      case row do
        {glob, writer} -> %{glob: glob, writer: writer, heavy: false}
        {glob, writer, opts} -> %{glob: glob, writer: writer, heavy: opts[:heavy] == true}
      end
    end
  end

  @doc """
  The findings over the rows whose glob matches a path the diff touches,
  `heavy` rows only when `heavy: true`: `{:none, []}` when none is due, else
  `{:ok, findings}` with each finding naming the file and the writer.
  """
  @spec findings(Path.t(), keyword()) :: {:none, []} | {:ok, [String.t()]}
  def findings(root, opts \\ []) do
    touched = Keyword.get_lazy(opts, :touched, fn -> Touched.files(root) end)
    heavy = Keyword.get(opts, :heavy, false)

    case for(row <- rows(root), row.heavy == heavy, due?(row, root, touched), do: row) do
      [] -> {:none, []}
      due -> {:ok, in_scratch(root, &compare(due, root, &1))}
    end
  end

  @doc "The step's run: fails naming each differing file and its writer."
  def main(root, opts \\ []) do
    case findings(root, opts) do
      {:none, []} ->
        Mix.shell().info("generated: no registered file touched, nothing to check")
        :ok

      {:ok, []} ->
        Mix.shell().info("generated: every touched generated file is what its writer writes")
        :ok

      {:ok, findings} ->
        {:error, "generated files edited by hand:\n" <> Enum.map_join(findings, "\n", &"  #{&1}")}
    end
  end

  defp due?(_row, _root, :all), do: true

  defp due?(row, _root, touched),
    do: Enum.any?(touched, &Gatehouse.Glob.match?(row.glob, &1))

  defp compare(due, root, scratch) do
    for row <- due,
        finding <- run_writer(row, scratch) ++ differences(row, root, scratch),
        do: finding
  end

  defp run_writer(row, scratch) do
    case System.cmd("sh", ["-c", row.writer],
           cd: scratch,
           env: Config.child_env(),
           stderr_to_stdout: true
         ) do
      {_output, 0} -> []
      {output, status} -> ["`#{row.writer}` exited #{status}: #{String.trim(output)}"]
    end
  end

  defp differences(row, root, scratch) do
    paths = Enum.uniq(matched(root, row.glob) ++ matched(scratch, row.glob))

    for path <- Enum.sort(paths),
        File.read(Path.join(root, path)) != File.read(Path.join(scratch, path)),
        do: "#{path}: differs from what `#{row.writer}` writes; run it and commit the result"
  end

  defp matched(dir, glob) do
    dir
    |> Gatehouse.SourceRules.listed(glob, excluded: true)
    |> Enum.filter(&File.regular?(Path.join(dir, &1)))
  end

  # A detached worktree of HEAD with the working tree's changes copied
  # over, and `deps` linked, removed after `fun` returns.
  defp in_scratch(root, fun) do
    scratch =
      Path.join(System.tmp_dir!(), "gatehouse-generated-#{System.unique_integer([:positive])}")

    git!(root, ["worktree", "add", "-q", "--detach", scratch, "HEAD"])

    try do
      for path <- changed(root) do
        from = Path.join(root, path)
        to = Path.join(scratch, path)

        if File.regular?(from) do
          File.mkdir_p!(Path.dirname(to))
          File.cp!(from, to)
        else
          File.rm(to)
        end
      end

      deps = Path.join(root, "deps")
      if File.dir?(deps), do: File.ln_s(deps, Path.join(scratch, "deps"))
      fun.(scratch)
    after
      git!(root, ["worktree", "remove", "--force", scratch])
    end
  end

  defp changed(root) do
    tracked = git!(root, ["diff", "--name-only", "HEAD"])
    untracked = git!(root, ["ls-files", "--others", "--exclude-standard"])
    (String.split(tracked, "\n") ++ String.split(untracked, "\n")) |> Enum.reject(&(&1 == ""))
  end

  defp git!(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {output, 0} -> output
      {output, status} -> raise "git #{Enum.join(args, " ")} exited #{status}: #{output}"
    end
  end
end
