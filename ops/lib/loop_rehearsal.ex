defmodule Ops.LoopRehearsal do
  @moduledoc """
  A diff against the base (`Gatehouse.Base`) that changes the loop's
  accounting, `runner.ex`, `prompt.ex`, `status.ex` or a file under `agent/`
  in `packages/lagrange_loop/lib/lagrange/loop/`, needs
  `openspec/changes/CHANGE/rehearsal.txt` for each change the branch names,
  written by `mix lagrange.loop rehearse CHANGE` on this tree of
  `packages/lagrange_loop/lib` (`coding-loop/FR-246`).
  """

  alias Gatehouse.Base

  @lib "packages/lagrange_loop/lib"
  @loop @lib <> "/lagrange/loop/"
  @accounting ~w(runner.ex prompt.ex status.ex)

  @doc "The step's outcome over `root`; `base:` defaults to the resolved base."
  @spec run(Path.t(), keyword()) :: :ok | {:error, String.t()} | {:skipped, String.t()}
  def run(root, opts \\ []) do
    base = Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end)

    with nil <- Base.skip(root, base),
         {:ok, changes} <- Base.changes(root, base),
         {:ok, fork} <- Base.fork(root, base) do
      paths = Enum.map(changes, &elem(&1, 1))
      if Enum.any?(paths, &accounting?/1), do: verdict(root, named(root, fork, paths)), else: :ok
    else
      reason when is_binary(reason) -> {:skipped, reason}
      {:error, message} -> {:error, message}
    end
  end

  @doc """
  The tree hash of `packages/lagrange_loop/lib` in the working tree at
  `root`, tracked and untracked files, or `nil`.
  """
  @spec tree(Path.t()) :: String.t() | nil
  def tree(root) do
    with tree when is_binary(tree) <- Gatehouse.Gates.tree_hash(root),
         {sub, 0} <- System.cmd("git", ["rev-parse", "#{tree}:#{@lib}"], cd: root) do
      String.trim(sub)
    else
      _ -> nil
    end
  end

  defp accounting?(@loop <> rest),
    do: rest in @accounting or String.starts_with?(rest, "agent/")

  defp accounting?(_path), do: false

  defp named(root, fork, paths) do
    {log, 0} =
      System.cmd(
        "git",
        ["log", "--format=%(trailers:key=Change,valueonly,separator=%x0A)", "#{fork}..HEAD"],
        cd: root
      )

    trailers = String.split(log, "\n", trim: true) |> Enum.map(&String.trim/1)

    touched =
      for "openspec/changes/" <> rest <- paths,
          [name, _file] <- [String.split(rest, "/", parts: 2)],
          name != "archive",
          do: name

    Enum.uniq(if trailers != [], do: trailers, else: touched)
  end

  defp verdict(_root, []),
    do:
      {:error,
       "the diff changes the loop's accounting under #{@loop} and names no change: " <>
         "give the commit a `Change:` trailer and run mix lagrange.loop rehearse CHANGE"}

  defp verdict(root, names) do
    tree = tree(root)

    case Enum.reject(names, &(tree != nil and recorded(root, &1) == tree)) do
      [] ->
        :ok

      stale ->
        {:error,
         Enum.map_join(stale, "\n", fn name ->
           "openspec/changes/#{name}/rehearsal.txt is missing or rehearsed another tree of " <>
             "#{@lib} than #{tree}: run mix lagrange.loop rehearse #{name}"
         end)}
    end
  end

  defp recorded(root, name) do
    archived =
      root
      |> Path.join("openspec/changes/archive/????-??-??-#{name}/rehearsal.txt")
      |> Path.wildcard()
      |> Enum.sort(:desc)

    [Path.join(root, "openspec/changes/#{name}/rehearsal.txt") | archived]
    |> Enum.find_value(fn path ->
      with {:ok, text} <- File.read(path) do
        Enum.find_value(String.split(text, "\n"), fn
          "tree: " <> hash -> String.trim(hash)
          _line -> nil
        end)
      else
        _missing -> nil
      end
    end)
  end
end
