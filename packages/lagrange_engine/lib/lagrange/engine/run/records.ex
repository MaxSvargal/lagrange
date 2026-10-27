defmodule Lagrange.Engine.Run.Records do
  @moduledoc "The run's generic records: an artifact, an attachment fact and its escalation (`agents/FR-540`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Fragment,
    of: Ash.Resource

  actions do
    # ⚠️ No state guard: a product records facts while the run is parked at a
    # gate, and after it ends.
    update :record_artifact do
      description("""
      Records `content` as the run's newest `type` artifact; refuses a type
      neither the run's pipeline nor the engine declares (`agents/FR-540`).
      """)

      require_atomic?(false)

      argument :type, :atom do
        allow_nil?(false)
      end

      argument :content, :map do
        allow_nil?(false)
      end

      validate({Lagrange.Engine.Validations.DeclaredFact, kind: :artifact})
      change(Lagrange.Engine.Changes.RecordRunArtifact)
    end

    update :record_attachment do
      description("""
      Records `value` under `key` on the run's hosting attachment; refuses a
      key the attachment does not declare (`agents/FR-540`).
      """)

      require_atomic?(false)

      argument :key, :atom do
        allow_nil?(false)
      end

      argument :value, :map do
        allow_nil?(false)
      end

      validate({Lagrange.Engine.Validations.DeclaredFact, kind: :attachment})
      change(Lagrange.Engine.Changes.RecordOnAttachment)
    end

    update :record_escalation do
      description("""
      Replaces the run's route facts: the switches read at start, and the
      escalations recorded since (`agents/FR-289`).
      """)

      argument :route_facts, :map do
        allow_nil?(false)
      end

      change(set_attribute(:route_facts, arg(:route_facts)))
    end
  end
end
