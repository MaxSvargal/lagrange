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
  `{:ok, dir}`: the base tree of the project at `root`, extracted under
  the system's temporary directory once per base commit and reused while
  that commit is the base, so a scan cache keyed by path stays warm; or
  `:none` with no base to compare.
  """
  @spec tree(Path.t()) :: {:ok, Path.t()} | :none
  def tree(root) do
    ref = Base.ref(root)

    with nil <- Base.skip(root, ref),
         {:ok, fork} <- Base.fork(root, ref),
         {:ok, prefix} <- git(root, ["rev-parse", "--show-prefix"]) do
      extract(root, fork, String.trim_trailing(prefix, "/"))
    else
      _no_base -> :none
    end
  end

  defp extract(root, fork, prefix) do
    stem = Path.join(System.tmp_dir!(), @prefix <> digest(Path.expand(root)))
    dir = stem <> "-" <> String.slice(fork, 0, 12)

    if File.dir?(dir) do
      {:ok, dir}
    else
      staging = "#{dir}.#{System.unique_integer([:positive])}"
      archive = staging <> ".tar"
      File.mkdir_p!(staging)

      try do
        with {:ok, _} <-
               git(root, ["archive", "--format=tar", "-o", archive, "#{fork}:#{prefix}"]),
             :ok <- :erl_tar.extract(String.to_charlist(archive), [{:cwd, staging}]) do
          for old <- Path.wildcard(stem <> "-*"), old != staging, do: File.rm_rf(old)
          File.rename(staging, dir)
          if File.dir?(dir), do: {:ok, dir}, else: :none
        else
          _failed -> :none
        end
      after
        File.rm(archive)
        File.rm_rf(staging)
      end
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

  defp digest(term),
    do: :md5 |> :crypto.hash(term) |> Elixir.Base.encode16(case: :lower) |> String.slice(0, 12)

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim_trailing(out)}
      {out, _} -> {:error, out}
    end
  end
end
