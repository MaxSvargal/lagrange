defmodule MyApp.Summarize do
  @moduledoc "The starter pipeline: one stage whose role summarizes the run's instruction."
  use Lagrange.Engine.Flow

  pipeline_name(:summarize)
  conversation(true)

  roles do
    role(:summarizer,
      module: MyApp.Summarize.Summarizer,
      label: "Summarizing",
      description: "Summarizes the instruction in one sentence."
    )
  end

  artifacts do
    artifact :summary do
      label("Summary")
      stored(:inline)
      extract({MyApp.Summarize.Summarizer, :summary})
    end
  end

  pipeline do
    stage(:summarizer, next: :complete, produces: [:summary])
  end

  routes do
    route(:summarize, start: :summarizer)
  end
end
