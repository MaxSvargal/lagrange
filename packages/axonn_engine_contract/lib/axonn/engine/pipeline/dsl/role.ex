defmodule Axonn.Engine.Pipeline.Dsl.Role do
  @moduledoc "A declared role, or a retired one rows still carry."
  defstruct [
    :name,
    :module,
    :label,
    :unnamed_pass,
    :not_implemented,
    :reads_as,
    :pass,
    :__spark_metadata__,
    description: "",
    retired?: false,
    shared?: false,
    subjects: [],
    grants: :none,
    workspace: :reads,
    measured_by: nil,
    judges: false,
    escalates_to: nil,
    draft_keys: [],
    continues_plan: false,
    prompt_sections: [],
    suggests_profile: false,
    droughts: false,
    run_kind: nil
  ]

  @type t :: %__MODULE__{}
end
