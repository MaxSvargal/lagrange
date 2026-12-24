defmodule Gatehouse.Bookkeeping.AtBase do
  @moduledoc """
  A baseline step's findings against the base (`testing/FR-1249`): a
  finding is the lane's when its key is absent from the step's findings on
  the base tree, the commit where HEAD left `Gatehouse.Base.ref/1`; one
  whose key the base holds too is a base note, printed and never failing.
  A key is what the finding is about (a row's text, or the subject and kind
  of a missing row), never a count, so a lane that swaps one finding for
  another still fails on the new one.

  With no base to compare (no git checkout, the checkout is the base, or
  the fork is not found), `tree/1` returns `:none` and every finding stays
  the lane's.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Base

  @prefix "gatehouse-base-"

  @doc """
  `{:ok, dir}`: the base tree of the project at `root`, or `:none` with no
  base to compare. An account exports a tree once, under the system's
  temporary directory and named by the tree's id, so every checkout and run
  at that base reads one path and a scan cache keyed by path stays warm
  (`deployment/FR-9361`). The daily sweep removes one no run asked for.
  """
  @spec tree(Path.t()) :: {:ok, Path.t()} | :none
  def tree(root) do
    ref = Base.ref(root)

    with nil <- Base.skip(root, ref),
         {:ok, fork} <- Base.fork(root, ref),
         {:ok, prefix} <- git(root, ["rev-parse", "--show-prefix"]),
         {:ok, id} <- git(root, ["rev-parse", "#{fork}:#{prefix}"]) do
      dir = Path.join(System.tmp_dir!(), "#{@prefix}#{account()}-#{id}")
      Mix.Sync.Lock.with_lock(dir, fn -> reuse(dir) || export(root, id, dir) end)
    else
      _no_base -> :none
    end
  end

  # The touch keeps a tree in use from the sweep, which goes by age.
  defp reuse(dir), do: if(File.dir?(dir) and File.touch(dir) == :ok, do: {:ok, dir})

  defp export(root, id, dir) do
    staging = "#{dir}.#{Gatehouse.TempPath.unique()}"
    File.mkdir_p!(staging)
    File.chmod!(staging, 0o700)
    script = ~S(cd "$1" && git archive --format=tar "$2" | tar -xf - -C "$3")

    try do
      with {:ok, top} <- git(root, ["rev-parse", "--show-toplevel"]),
           {_, 0} <-
             System.cmd("bash", ["-o", "pipefail", "-c", script, "bash", top, id, staging],
               stderr_to_stdout: true
             ),
           :ok <- File.rename(staging, dir) do
        {:ok, dir}
      else
        _failed -> :none
      end
    after
      File.rm_rf(staging)
    end
  end

  @doc """
  `{lane, base}`: the `{key, finding}` pairs of `findings` whose key
  `base_keys` lacks, and those whose key it holds.
  """
  @spec split([{term(), term()}], Enumerable.t()) :: {[{term(), term()}], [{term(), term()}]}
  def split(findings, base_keys) do
    base_keys = MapSet.new(base_keys)
    {base, lane} = Enum.split_with(findings, fn {key, _} -> MapSet.member?(base_keys, key) end)
    {lane, base}
  end

  @doc """
  The one block a step prints for its base notes: each line, and the
  command that rewrites the rows; `nil` when there is none.
  """
  @spec note(String.t(), [String.t()], String.t()) :: String.t() | nil
  def note(_step, [], _command), do: nil

  def note(step, lines, command) do
    """
    #{step}: base note (testing/FR-1249): these hold at the base too and do not fail this step:
    #{Enum.map_join(lines, "\n", &"  #{&1}")}
    Refresh them on the base: `#{command}`.\
    """
  end

  defp account,
    do:
      :md5
      |> :crypto.hash(System.user_home!())
      |> Elixir.Base.encode16(case: :lower)
      |> String.slice(0, 12)

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim_trailing(out)}
      {out, _} -> {:error, out}
    end
  end
end
