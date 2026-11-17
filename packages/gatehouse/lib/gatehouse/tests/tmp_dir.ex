defmodule Gatehouse.Tests.TmpDir do
  @moduledoc """
  The `:tmp_dir` tag value that keeps suite runs in one checkout apart.

  ExUnit puts a tagged test's directory at `tmp/<module>/<test>` under the
  working directory and removes it before the test, so two runs of one
  suite share and delete each other's directories. A test tagged
  `tmp_dir: Gatehouse.Tests.TmpDir.run()` gets `tmp/<module>/<test>/run-<os
  pid>` instead. The run's directories are removed when its suite ends, and
  the first call removes those left by runs that are no longer alive.

  The first call also puts the `tmp` folder on `GIT_CEILING_DIRECTORIES`
  for this VM and every command it spawns. A test folder sits inside the
  checkout the suite runs in, so a test folder that is no repository of its
  own would otherwise be read by git as that checkout: a gate under test
  would judge the host's real branches, such as a `main` behind
  `origin/main` (`testing/FR-1234`), instead of the test's fixture.
  """
  @moduledoc tier: :public

  @doc "This run's leaf under each test's ExUnit directory, `run-<os pid>`."
  @spec run() :: String.t()
  def run do
    case :persistent_term.get(__MODULE__, nil) do
      nil -> start("run-" <> System.pid())
      leaf -> leaf
    end
  end

  defp start(leaf) do
    :persistent_term.put(__MODULE__, leaf)
    fence(Path.expand("tmp"))
    ExUnit.after_suite(fn _result -> remove(leaf) end)
    sweep(leaf)
    leaf
  end

  # Git stops its repository search below `root`, so a test folder with no
  # repository of its own is no repository, not the enclosing checkout.
  defp fence(root) do
    ceilings = String.split(System.get_env("GIT_CEILING_DIRECTORIES", ""), ":", trim: true)

    unless root in ceilings,
      do: System.put_env("GIT_CEILING_DIRECTORIES", Enum.join([root | ceilings], ":"))

    :ok
  end

  # Removes the folders of every run but `leaf` whose OS process is gone.
  @doc false
  @spec sweep(String.t()) :: :ok
  def sweep(leaf) do
    for gone <- leaves() -- [leaf], not alive?(gone), do: remove(gone)
    :ok
  end

  defp leaves do
    "tmp/*/*/run-*"
    |> Path.wildcard()
    |> Enum.map(&Path.basename/1)
    |> Enum.uniq()
  end

  defp alive?("run-" <> pid) do
    match?({_, 0}, System.cmd("kill", ["-0", pid], stderr_to_stdout: true))
  end

  defp remove(leaf), do: Enum.each(Path.wildcard("tmp/*/*/" <> leaf), &File.rm_rf/1)
end
