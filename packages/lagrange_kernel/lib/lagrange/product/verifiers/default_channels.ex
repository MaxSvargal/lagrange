defmodule Lagrange.Product.Verifiers.DefaultChannels do
  @moduledoc """
  Every channel a subject's `default:` names is `:email` or a channel the
  product declares, so the default can be delivered (`accounts/FR-094`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Product.{Channel, Subject}
  alias Lagrange.Product.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl) do
    entities = Verifier.get_entities(dsl, [:notifications])
    declared = [:email | for(%Channel{name: name} <- entities, do: name)]

    errors =
      for %Subject{default: channels} = subject <- entities,
          is_list(channels),
          channel <- channels,
          channel not in declared do
        Support.error(
          dsl,
          [:notifications, subject.name],
          subject,
          "subject #{inspect(subject.name)}'s default channel #{inspect(channel)} is not declared; " <>
            "declare `channel #{inspect(channel)}` or name one of #{inspect(declared)}"
        )
      end

    Support.verdict(errors)
  end
end
