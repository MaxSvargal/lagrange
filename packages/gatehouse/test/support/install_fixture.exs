defmodule Gatehouse.InstallFixture do
  @moduledoc """
  The install run and the readers of the `gatehouse_install_*` test parts
  (`Mix.Tasks.Gatehouse.Install`).
  """

  import ExUnit.Assertions
  import Igniter.Test

  def install(project \\ test_project()),
    do: Igniter.compose_task(project, "gatehouse.install", [])

  def git(dir, args) do
    {output, status} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    assert status == 0, output
  end

  def source(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end
end
