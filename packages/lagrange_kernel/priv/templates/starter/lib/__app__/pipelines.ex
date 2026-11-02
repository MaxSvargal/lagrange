defmodule MyApp.Pipelines do
  @moduledoc "Every pipeline a run of MyApp can take."
  use Lagrange.Engine.Registry,
    default: MyApp.Summarize,
    pipelines: [MyApp.Summarize],
    retired: []
end
