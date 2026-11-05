defmodule Lagrange.Engine.Test.ActorFlows.Domain do
  @moduledoc "Test-only domain whose policies decide by the run's actor (`engine/FR-555`)."
  use Ash.Domain, validate_config_inclusion?: false

  authorization do
    authorize(:always)
  end

  resources do
    resource(Lagrange.Engine.Test.ActorFlows.Payment)
  end
end

defmodule Lagrange.Engine.Test.ActorFlows.IsManager do
  @moduledoc "A manager is a user whose address starts `manager-` (`engine/FR-555`)."
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "the actor is a manager"

  @impl true
  def match?(%{email: email}, _context, _opts),
    do: email |> to_string() |> String.starts_with?("manager-")

  def match?(_actor, _context, _opts), do: false
end

defmodule Lagrange.Engine.Test.ActorFlows.Payment do
  @moduledoc "A payment only a manager may approve (`engine/FR-555`)."
  use Ash.Resource,
    domain: Lagrange.Engine.Test.ActorFlows.Domain,
    authorizers: [Ash.Policy.Authorizer]

  actions do
    action :approve, :map do
      description("Approves the payment the flow names.")
      argument(:payment, :string, allow_nil?: false)

      run(fn input, _context ->
        payment = input.arguments.payment
        Lagrange.Engine.Test.Flows.Trace.hit(:approved, payment)
        {:ok, %{"approved" => payment}}
      end)
    end
  end

  policies do
    policy action(:approve) do
      authorize_if(Lagrange.Engine.Test.ActorFlows.IsManager)
    end
  end
end

defmodule Lagrange.Engine.Test.ActorFlows.Bodies.Note do
  @moduledoc "Reports the actor its scope carries (`engine/FR-554`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(_state, context) do
    actor = context.scope.actor
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, actor && actor.id)
    {:ok, %{"noted" => true}}
  end
end

defmodule Lagrange.Engine.Test.ActorFlows.Approve do
  @moduledoc "Approves the input's payment as the run's person (`engine/FR-555`)."
  use Lagrange.Engine.Flow

  pipeline_name(:flow_actor_approve)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:approve_payment,
      executor: {:action, Lagrange.Engine.Test.ActorFlows.Payment, :approve},
      label: "Approving the payment",
      description: "Approves the payment the input names."
    )
  end
end

defmodule Lagrange.Engine.Test.ActorFlows.Notes do
  @moduledoc "Notes who the run acts for at two steps (`engine/FR-554`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.ActorFlows.Bodies, as: B

  pipeline_name(:flow_actor_notes)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:note_start,
      run: B.Note,
      label: "First note",
      description: "Notes who the run acts for."
    )

    step(:note_later, run: B.Note, label: "Second note", description: "Notes it again, later.")
  end
end

defmodule Lagrange.Engine.Test.ActorFlows.Bodies.Reserve do
  @moduledoc "Reserves, and releases the reservation, naming the actor each time (`engine/FR-571`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(_state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, {:run, actor_id(context)})
    {:ok, %{"reserved" => true}}
  end

  @impl true
  def compensate(_result, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, {:compensate, actor_id(context)})
    :ok
  end

  defp actor_id(%{scope: %{actor: %{id: id}}}), do: id
  defp actor_id(_context), do: nil
end

defmodule Lagrange.Engine.Test.ActorFlows.Order do
  @moduledoc "Reserves stock, then charges, as the run's person (`engine/FR-571`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.ActorFlows.Bodies, as: B

  pipeline_name(:flow_actor_order)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:reserve,
      run: B.Reserve,
      compensate: B.Reserve,
      label: "Reserving stock",
      description: "Reserves the order's stock, and releases it when undone."
    )

    step(:charge, run: B.Note, label: "Charging", description: "Charges the order.")
  end
end
