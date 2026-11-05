defmodule Lagrange.Engine.Test.RunEnds do
  @moduledoc "A test-only product domain that listens to runs ending (`engine/FR-559`)."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Engine.Test.RunEnds.Inbox)
  end
end

defmodule Lagrange.Engine.Test.RunEnds.Moved do
  @moduledoc """
  Moves a finished run's record: tells the calling test which record, with
  what outcome and under which tenant (`engine/FR-559/S1`).
  """
  use Lagrange.Outbox.Listener

  @impl Lagrange.Outbox.Listener
  def listen(input, _opts, context) do
    signal = input.arguments.signal
    send(self(), {:moved, signal.subject_id, signal.outcome, context.tenant})
    :ok
  end
end

defmodule Lagrange.Engine.Test.RunEnds.Expired do
  @moduledoc """
  Hears a run expire, inline: tells the calling test the record, the
  run's state as its transaction sees it and the tenant it runs as, and
  fails while the calling
  process holds `:run_expired_fails` (`engine/FR-559/S2`).
  """
  use Ash.Resource.Actions.Implementation

  @impl true
  def run(input, _opts, context) do
    signal = input.arguments.signal
    run = Ash.get!(Lagrange.Engine.Run, signal.run_id, authorize?: false)
    send(self(), {:expired, signal.subject_id, run.state, context.tenant})

    if Process.get(:run_expired_fails), do: {:error, "the inbox refused"}, else: :ok
  end
end

defmodule Lagrange.Engine.Test.RunEnds.Inbox do
  @moduledoc """
  A product's inbox of its records' runs (`engine/FR-559`): a durable
  listener on a run completing and an inline one on a run expiring.
  """
  use Ash.Resource, domain: Lagrange.Engine.Test.RunEnds

  signals_in do
    from Lagrange.Engine.Signals do
      on(:run_completed, :moved, delivery: {AshOban.Signals, queue: :effects})
      on(:run_expired, :expired)
    end
  end

  actions do
    action :moved do
      description("Moves the finished run's record.")
      argument(:signal, Lagrange.Engine.Signals.RunCompleted, allow_nil?: false)
      run(Lagrange.Engine.Test.RunEnds.Moved)
    end

    action :expired do
      description("Hears the run expire, in its transaction.")
      argument(:signal, Lagrange.Engine.Signals.RunExpired, allow_nil?: false)
      run(Lagrange.Engine.Test.RunEnds.Expired)
    end
  end
end
