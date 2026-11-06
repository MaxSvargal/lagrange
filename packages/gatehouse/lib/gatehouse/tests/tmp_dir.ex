defmodule Gatehouse.Tests.TmpDir do
  @moduledoc """
  The `:tmp_dir` tag value that keeps suite runs in one checkout apart.

  ExUnit puts a tagged test's directory at `tmp/<module>/<test>` under the
  working directory and removes it before the test, so two runs of one
  suite share and delete each other's directories. A test tagged
  `tmp_dir: Gatehouse.Tests.TmpDir.run()` gets `tmp/<module>/<test>/run-<os
  pid>` instead. The run's directories are removed when its suite ends, and
  the first call removes those left by runs that are no longer alive.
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
    ExUnit.after_suite(fn _result -> remove(leaf) end)
    sweep(leaf)
    leaf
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
