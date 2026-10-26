defmodule Gatehouse do
  use Boundary, check: [in: false, out: false]

  @moduledoc """
  Gates for a Mix project. A project lists its steps in `.gatehouse.exs`
  (`Gatehouse.Config`) and runs them with `mix gatehouse.run <gate>`.
  """

  @version Mix.Project.config()[:version]

  @doc "The package version."
  def version, do: @version

  @doc "The project's `.gatehouse.exs`, validated."
  def config, do: Gatehouse.Config.read()
end
