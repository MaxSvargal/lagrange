defmodule Gatehouse.Bookkeeping.Lower do
  @moduledoc """
  Lowering on green (`testing/FR-1038`): after a gate run passes, the
  lowering writers run, and the rows they lowered or removed are committed
  in a commit of their own, `Lower ratchet rows`, whose body names each
  row. The commit holds nothing else, so a revert of the lane's work or of
  the rows leaves the other.

  Nothing is written when the run was not green, while a coding loop
  drives the session (`GATEHOUSE_LOOP` set: the loop needs a clean tip to
  rebase and land), or when the working tree holds any change. A change a
  writer makes to a file that is no ratchet file, or a row it raises, is
  undone: lowering never raises a row (`verification/FR-1090`).

  The writers default to the commands of the `maintain:` steps declared
  `keep: :lowering` in `.gatehouse.exs`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Bookkeeping, Config}

  @subject "Lower ratchet rows"

  @type writer :: String.t() | (Path.t() -> any())
  @type result ::
          {:committed, [String.t()]}
          | {:lowered, [String.t()]}
          | {:skipped, String.t()}
          | :unchanged

  @doc """
  Runs the writers in `root` and commits what they lowered. `opts`:
  `:writers` (commands or functions of `root`), `:verdict` (`:ok` when the
  run was green), `:loop?` (defaults to whether `GATEHOUSE_LOOP` is set)
  and `:commit` (`false` leaves the rows in the working tree).
  """
  @spec run(Path.t(), keyword()) :: result()
  def run(root \\ Config.root(), opts \\ []) do
    loop? =
      Keyword.get_lazy(opts, :loop?, fn ->
        Gatehouse.Config.env("GATEHOUSE_LOOP") not in [nil, ""]
      end)

    cond do
      Keyword.get(opts, :verdict, :ok) != :ok ->
        {:skipped, "the run was not green; no row falls on a broken measure"}

      loop? ->
        {:skipped,
         "a coding loop drives this session (GATEHOUSE_LOOP); the next green run outside it lowers the rows"}

      (dirty = changed(root)) != [] ->
        {:skipped, "the working tree holds other changes: #{Enum.join(dirty, ", ")}"}

      true ->
        writers = Keyword.get_lazy(opts, :writers, fn -> writers(root) end)
        Enum.each(writers, &write(&1, root))
        lower(root, Keyword.get(opts, :commit, true))
    end
  end

  @doc "The commands of the `maintain:` steps that keep only lowerings."
  @spec writers(Path.t()) :: [String.t()]
  def writers(root \\ Config.root()) do
    for {_name, step} <- Keyword.get(Config.section(:maintain, root), :steps, []),
        step[:keep] == :lowering,
        command <- Keyword.get(step, :run, []),
        do: command
  end

  defp write(command, root) when is_binary(command) do
    case System.cmd("sh", ["-c", command], cd: root, stderr_to_stdout: true) do
      {_, 0} -> :ok
      {out, status} -> Mix.shell().info("lower: #{command} exited #{status}\n#{out}")
    end
  end

  defp write(writer, root) when is_function(writer, 1), do: writer.(root)

  defp lower(root, commit?) do
    settings = Bookkeeping.settings(root)
    {ratchets, others} = Enum.split_with(changed(root), &Bookkeeping.kind(&1, settings))
    restore(root, others)

    {kept, raised} =
      ratchets
      |> Enum.map(&{&1, rows(root, &1, settings)})
      |> Enum.split_with(fn {_path, rows} -> rows != :raised end)

    restore(root, Enum.map(raised, &elem(&1, 0)))
    named = Enum.flat_map(kept, &elem(&1, 1))

    cond do
      kept == [] -> :unchanged
      commit? -> commit(root, Enum.map(kept, &elem(&1, 0)), named)
      true -> {:lowered, named}
    end
  end

  defp commit(root, paths, named) do
    git!(root, ["add", "--" | paths])
    git!(root, ["commit", "-q", "-m", @subject, "-m", Enum.join(named, "\n"), "--" | paths])
    {:committed, named}
  end

  # Each row of `path` that changed against HEAD, named, or `:raised` when
  # any value rose.
  defp rows(root, path, settings) do
    old = parsed(path, git(root, ["show", "HEAD:" <> path]), settings)

    new =
      case File.read(Path.join(root, path)) do
        {:ok, text} -> Bookkeeping.rows(Bookkeeping.parse(path, text, settings))
        {:error, _} -> %{}
      end

    changes =
      for {key, row} <- old, new[key] == nil or new[key].values != row.values do
        case new[key] do
          nil ->
            {:removed, "#{path}: #{name(key)}removed"}

          now ->
            {rose?(row.values, now.values), "#{path}: #{name(key)}#{value(row)} -> #{value(now)}"}
        end
      end

    added =
      for {key, row} <- new, old[key] == nil, do: {true, "#{path}: #{name(key)}#{value(row)}"}

    if Enum.any?(changes ++ added, &(elem(&1, 0) == true)),
      do: :raised,
      else: Enum.map(changes, &elem(&1, 1))
  end

  defp parsed(_path, {_, status}, _settings) when status != 0, do: %{}

  defp parsed(path, {text, 0}, settings),
    do: Bookkeeping.rows(Bookkeeping.parse(path, text, settings))

  defp rose?([old | _], [new | _]) do
    case {Integer.parse(old), Integer.parse(new)} do
      {{o, ""}, {n, ""}} -> n > o
      _ -> true
    end
  end

  defp rose?(_old, _new), do: true

  defp name(""), do: ""
  defp name(key), do: String.replace(key, "\t", " ") <> " "

  defp value(row), do: Enum.join(row.values, " ")

  defp changed(root) do
    {out, 0} = git(root, ["status", "--porcelain", "--untracked-files=no", "-z"])

    for entry <- String.split(out, <<0>>, trim: true),
        <<_status::binary-size(3), path::binary>> = entry,
        do: path
  end

  defp restore(_root, []), do: :ok
  defp restore(root, paths), do: git!(root, ["checkout", "-q", "HEAD", "--" | paths])

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)

  defp git!(root, args) do
    case git(root, args) do
      {out, 0} -> out
      {out, status} -> raise "git #{Enum.join(args, " ")} exited #{status}: #{out}"
    end
  end
end
