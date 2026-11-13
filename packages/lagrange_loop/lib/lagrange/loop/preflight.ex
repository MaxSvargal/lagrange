defmodule Lagrange.Loop.Preflight do
  @moduledoc """
  The checks before a change's first coder turn (`coding-loop/FR-021`):
  each change validates strictly in an extract of the `openspec/` tree of
  `start.base` and the in-tree targets of its symlinks, never in the
  checkout (`coding-loop/FR-315`), the base ref exists, the tools the
  settings name are on `PATH`, the coder's environment holds no variable
  `forbidden_env` matches (named, never its value), the loop's database
  answers, the checkout provides
  `lagrange-lane-protocol` (`coding-loop/FR-144`), and a `critical` change
  has a `finish: [critical:]` command running `mix gatehouse.mutate`. It
  runs no finish gate and refuses nothing over the state of the base
  (`coding-loop/FR-032`). Each failed check is one reason.

  Options replace a check for a test: `:validate` (`fn dir, change ->
  :ok | {:error, text} end`, `dir` the extract) and `:database`
  (`fn -> :ok | {:error, text} end`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Skills, Tasks}

  @doc "The reasons to refuse the start, empty when it may go on."
  @spec run(map(), keyword()) :: [String.t()]
  def run(start, opts \\ []) do
    validate = Keyword.get(opts, :validate, &validate/2)
    database = Keyword.get(opts, :database, &database/0)
    base? = Git.commit(start.root, start.base) != nil

    List.flatten([
      if(base?,
        do:
          extracted(
            start.root,
            start.base,
            &Enum.flat_map(start.changes, fn c -> error(validate.(&1, c)) end)
          ),
        else: []
      ),
      if(base?, do: [], else: ["the base ref #{start.base} is missing"]),
      for(
        tool <- start.config[:tools],
        !System.find_executable(to_string(tool)),
        do: "the tool #{tool} loop: [tools:] names is not on PATH"
      ),
      forbidden(start.env, start.config[:forbidden_env]),
      error(database.()),
      protocol(start.root),
      mutants(start)
    ])
  end

  defp mutants(start) do
    mutate? =
      Enum.any?(List.wrap((start.config[:finish] || [])[:critical]), &(&1 =~ "gatehouse.mutate"))

    for change <- start.changes,
        !mutate?,
        Tasks.radius(start.root, change) == :critical,
        do:
          "#{change} is critical and finish: [critical:] names no mix gatehouse.mutate command, so its tests are never checked against mutants"
  end

  defp error(:ok), do: []
  defp error({:error, text}), do: [text]

  defp protocol(root) do
    case Skills.find(root, "lagrange-lane-protocol") do
      {:ok, _} ->
        []

      :error ->
        [
          "no skill `lagrange-lane-protocol` under .claude/skills/ or in a plugin the project " <>
            "settings enable; every session follows it"
        ]
    end
  end

  defp extracted(root, ref, fun) do
    dir = Path.join(System.tmp_dir!(), "loop-preflight-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    tar = dir <> ".tar"

    try do
      case Git.run(root, [
             "archive",
             "--format=tar",
             "-o",
             tar,
             ref | linked(root, ref, ["openspec"])
           ]) do
        {:ok, _} -> :ok = :erl_tar.extract(String.to_charlist(tar), cwd: String.to_charlist(dir))
        {:error, _} -> :ok
      end

      fun.(dir)
    after
      File.rm_rf!(dir)
      File.rm(tar)
    end
  end

  defp linked(root, ref, paths) do
    targets =
      for {link, sha} <- links(root, ref, paths),
          {:ok, target} <- [Git.run(root, ["cat-file", "blob", sha])],
          {:ok, path} <- [inside(Path.dirname(link), target)],
          !Enum.any?(paths, &(path == &1 or String.starts_with?(path, &1 <> "/"))),
          match?({:ok, _}, Git.run(root, ["cat-file", "-e", "#{ref}:#{path}"])),
          uniq: true,
          do: path

    if targets == [], do: paths, else: linked(root, ref, paths ++ targets)
  end

  defp links(root, ref, paths) do
    case Git.run(root, ["ls-tree", "-r", ref | paths]) do
      {:ok, out} ->
        for line <- String.split(out, "\n"),
            ["120000 blob " <> sha, link] <- [String.split(line, "\t", parts: 2)],
            do: {link, sha}

      {:error, _} ->
        []
    end
  end

  defp inside(dir, target) do
    target
    |> Path.split()
    |> Enum.reduce_while(Path.split(dir), fn
      "/", _ -> {:halt, :outside}
      ".", acc -> {:cont, acc}
      "..", [] -> {:halt, :outside}
      "..", acc -> {:cont, List.delete_at(acc, -1)}
      part, acc -> {:cont, acc ++ [part]}
    end)
    |> case do
      :outside -> :error
      [] -> :error
      parts -> {:ok, Path.join(parts)}
    end
  end

  defp validate(root, change) do
    case System.find_executable("openspec") do
      nil ->
        {:error, "openspec is not on PATH, so #{change} cannot be validated"}

      exe ->
        case System.cmd(exe, ["validate", change, "--strict"], cd: root, stderr_to_stdout: true) do
          {_, 0} -> :ok
          {out, _} -> {:error, "#{change} fails openspec validate --strict:\n#{String.trim(out)}"}
        end
    end
  end

  defp database do
    case Lagrange.Loop.Store.Loop |> Ash.Query.limit(1) |> Ash.read() do
      {:ok, _} -> :ok
      {:error, e} -> {:error, "the loop's database is unreachable: #{Exception.message(e)}"}
    end
  rescue
    e -> {:error, "the loop's database is unreachable: #{Exception.message(e)}"}
  catch
    :exit, reason -> {:error, "the loop's database is unreachable: #{inspect(reason)}"}
  end

  @doc "The variables of `env` a `forbidden_env` pattern (`*` matches any run) matches, one reason each."
  @spec forbidden(map(), [String.t()]) :: [String.t()]
  def forbidden(env, patterns) do
    for {name, _value} <- Enum.sort(env),
        pattern <- patterns,
        matches?(name, pattern),
        uniq: true,
        do:
          "the environment holds #{name}, which forbidden_env #{inspect(pattern)} forbids in the coder's environment"
  end

  defp matches?(name, pattern) do
    regex = "^" <> (pattern |> String.split("*") |> Enum.map_join(".*", &Regex.escape/1)) <> "$"
    Regex.match?(Regex.compile!(regex), name)
  end
end
