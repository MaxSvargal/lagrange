defmodule Gatehouse.StaticCheck do
  @moduledoc """
  The static steps every landing runs on its merged tree and the main watch
  runs on each new tip (`gates/FR-1992`): every tracked `.ex` and `.exs`
  file parses (`gates/FR-1993`) and no two migrations of one directory carry
  one version, which each lane alone cannot see, then the project's `compile`, `format` and
  `credo` steps, as its gate defines them, run whole, and its `migrations` step
  when its gate enables it (`Gatehouse.Migrations`), and the steps the product names in
  `handback: [cheap: [STEP]]` (`gates/FR-082`). Seconds, no test.
  """
  @moduledoc tier: :public

  alias Gatehouse.Config

  @steps ~w(compile format credo migrations)

  @lost [75, 124, 137, 143]

  @doc "Whether a child `mix` that exited `status` gave no verdict: no room, a deadline or a kill (`landing/FR-014`)."
  @spec lost?(non_neg_integer()) :: boolean()
  def lost?(status), do: status in @lost

  @doc "The static step names among `names`, in their order, then the steps `cheap` adds."
  @spec steps([String.t()], [String.t()]) :: [String.t()]
  def steps(names, cheap \\ []), do: Enum.uniq(Enum.filter(@steps, &(&1 in names)) ++ cheap)

  @doc """
  Each tracked `.ex` and `.exs` file under `root` that does not parse, or is a
  migration whose version another one of its directory carries, with the reason, read with bounded concurrency and no per-file timeout;
  `cmd` (as `System.cmd/3`) runs `git ls-files`.
  """
  @spec unparsed(Path.t(), (String.t(), [String.t()], keyword() -> tuple())) ::
          [{Path.t(), String.t()}]
  def unparsed(root, cmd \\ &System.cmd/3) do
    {out, 0} = cmd.("git", ["ls-files", "-z", "--", "*.ex", "*.exs"], cd: root)

    paths = String.split(out, <<0>>, trim: true)

    paths
    |> Task.async_stream(&parse(root, &1),
      max_concurrency: System.schedulers_online(),
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, found} -> found end)
    |> Kernel.++(same_version(paths))
  end

  # `Ecto.Migrator` refuses to run a directory that holds one version twice.
  defp same_version(paths) do
    versions =
      for path <- paths,
          [_, version] <- [Regex.run(~r{(.*migrations/\d+)_[^/]+\.exs$}, path)],
          do: {version, path}

    for {_version, [_, _ | _] = same} <- Enum.group_by(versions, &elem(&1, 0), &elem(&1, 1)),
        path <- same,
        do: {path, "its migration version is also of #{Enum.join(same -- [path], ", ")}"}
  end

  defp parse(root, path) do
    with {:ok, text} <- File.read(Path.join(root, path)),
         {:error, {meta, message, token}} <- Code.string_to_quoted(text, file: path) do
      [{path, "line #{line(meta)}: #{message(message)}#{token}"}]
    else
      _parsed_or_gone -> []
    end
  end

  defp line(meta) when is_list(meta), do: Keyword.get(meta, :line, 0)
  defp line(line), do: line

  defp message({prefix, suffix}), do: prefix <> suffix
  defp message(message), do: to_string(message)

  @doc """
  Raises naming every tracked `.ex` and `.exs` file of `root` that does not
  parse, tests and fixtures no compile reaches among them (`gates/FR-1993`).
  A `root` outside a git checkout tracks no file.
  """
  @spec parse!(Path.t()) :: :ok
  def parse!(root \\ Config.root()) do
    {_out, git} = System.cmd("git", ["rev-parse", "--git-dir"], cd: root, stderr_to_stdout: true)

    case if(git == 0, do: unparsed(root), else: []) do
      [] -> :ok
      found -> Mix.raise("these tracked files do not load:\n" <> format(found))
    end
  end

  @doc "The report of `unparsed/1`'s files, one line each."
  @spec format([{Path.t(), String.t()}]) :: String.t()
  def format(found), do: Enum.map_join(found, "\n", fn {path, why} -> "#{path}: #{why}" end)

  @doc """
  Checks the parse of `root` here, then runs the static steps in a child
  `mix gatehouse.static` started by `cmd` (as `System.cmd/3`) when `root`
  holds a `mix.exs`: `:ok`, `{:error, output}` naming every red, or
  `{:lost, output}` when the host had no room for the child or stopped it.
  """
  @spec run(Path.t(), [{String.t(), String.t()}], (String.t(), [String.t()], keyword() -> tuple())) ::
          :ok | {:error | :lost, String.t()}
  def run(root, env \\ [], cmd \\ &System.cmd/3) do
    mix = Config.override(:mix) || System.find_executable("mix") || "mix"

    with [] <- unparsed(root, cmd),
         true <- File.exists?(Path.join(root, "mix.exs")),
         {_out, 0} <-
           cmd.(mix, ["gatehouse.static"], cd: root, env: env, stderr_to_stdout: true) do
      :ok
    else
      false -> :ok
      [_ | _] = found -> {:error, "parse: red\n" <> format(found)}
      {out, status} -> {if(lost?(status), do: :lost, else: :error), out}
    end
  end
end
