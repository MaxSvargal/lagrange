import Config

config :ash, default_string_length_count: :codepoints

if config_env() == :test do
  config :axonn_resource,
    repo: Axonn.Resource.TestRepo,
    effects_outbox: Axonn.Resource.Test.Fakes.Outbox,
    operator_access: [
      operator_check: Axonn.Resource.Test.Fakes.OperatorCheck,
      step_up_check: Axonn.Resource.Test.Fakes.StepUpCheck,
      audit_change: Axonn.Resource.Test.Fakes.Audit,
      house_work_validation: Axonn.Resource.Test.Fakes.HouseWork,
      operator: Axonn.Resource.Test.Fakes.Operator
    ]

  config :axonn_resource, Axonn.Verification, recorder: Axonn.Resource.Test.Fakes.Recorder

  config :logger, level: :warning
end
