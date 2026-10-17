defmodule Axonn.Product.Verifiers.Modules do
  @moduledoc """
  Every module a declaration names exists: the payment provider, each
  subject's sender and each source's verifier (`platform/FR-035`).
  """
  use Spark.Dsl.Verifier

  alias Axonn.Product.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl) do
    payments =
      case Verifier.get_option(dsl, [:identity], :payments) do
        nil -> []
        module -> [{[:identity, :payments], nil, "payments", module}]
      end

    senders =
      for subject <- Verifier.get_entities(dsl, [:notifications]),
          do:
            {[:notifications, subject.name], subject, "subject #{inspect(subject.name)}'s sender",
             subject.sender}

    verifiers =
      for source <- Verifier.get_entities(dsl, [:inbound]),
          do:
            {[:inbound, source.name], source, "source #{inspect(source.name)}'s verifier",
             source.verifier}

    errors =
      for {path, entity, what, module} <- payments ++ senders ++ verifiers,
          not match?({:module, _}, Code.ensure_compiled(module)) do
        Support.error(dsl, path, entity, "#{what} #{inspect(module)} is no module")
      end

    Support.verdict(errors)
  end
end
