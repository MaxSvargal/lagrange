defmodule Lagrange.Engine.Test.ListenerFlows.Signals do
  @moduledoc "Test-only signal a durable listener receives (`engine/FR-570`)."
  use Ash.Signals

  signals do
    signal :order_placed do
      argument(:order_id, :uuid, allow_nil?: false)
    end
  end
end

defmodule Lagrange.Engine.Test.ListenerFlows.Domain do
  @moduledoc "Test-only domain of an emitter and its durable listener (`engine/FR-570`)."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Engine.Test.ListenerFlows.Order)
    resource(Lagrange.Engine.Test.ListenerFlows.Stock)
  end
end

defmodule Lagrange.Engine.Test.ListenerFlows.Order do
  @moduledoc "A test-only order whose `:place` emits `:order_placed`."
  use Ash.Resource, domain: Lagrange.Engine.Test.ListenerFlows.Domain

  actions do
    action :place do
      description("Places the order, emitting `:order_placed`.")
      argument(:order_id, :uuid, allow_nil?: false)
      emit(Lagrange.Engine.Test.ListenerFlows.Signals, :order_placed)
      run(fn _input, _context -> :ok end)
    end
  end
end

defmodule Lagrange.Engine.Test.ListenerFlows.Reserve do
  @moduledoc "Reserves stock for a placed order and tells the calling test who it ran as."
  use Lagrange.Outbox.Listener

  @impl Lagrange.Outbox.Listener
  def listen(input, _opts, context) do
    %{order_id: order_id} = input.arguments.signal
    send(self(), {:reserved, order_id, context.tenant, context.actor && context.actor.id})
    :ok
  end
end

defmodule Lagrange.Engine.Test.ListenerFlows.Stock do
  @moduledoc "A test-only stock that reserves after an order commits (`engine/FR-570`)."
  use Ash.Resource, domain: Lagrange.Engine.Test.ListenerFlows.Domain

  signals_in do
    from Lagrange.Engine.Test.ListenerFlows.Signals do
      on(:order_placed, :reserve, delivery: {AshOban.Signals, queue: :effects})
    end
  end

  actions do
    action :reserve do
      description("Reserves stock for the placed order.")

      argument(:signal, Lagrange.Engine.Test.ListenerFlows.Signals.OrderPlaced, allow_nil?: false)

      run(Lagrange.Engine.Test.ListenerFlows.Reserve)
    end
  end
end
