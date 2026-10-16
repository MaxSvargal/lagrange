defmodule Axonn.Engine.Executors.Model.RoleOptions do
  @moduledoc "The model executor's options for one role (`agents/FR-461`)."
  defstruct [
    :role,
    :__spark_metadata__,
    subjects: [],
    grants: :none,
    measured_by: nil,
    judges: false,
    escalates_to: nil,
    draft_keys: [],
    continues_plan: false,
    prompt_sections: [],
    suggests_profile: false,
    droughts: false
  ]

  @type t :: %__MODULE__{}
end
