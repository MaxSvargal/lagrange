defmodule Lagrange.Platform.TestSupport.Postings.Signals do
  @moduledoc "Test-only signals a posting emits (`platform/FR-121`, `platform/FR-122`)."
  use Ash.Signals

  signals do
    signal :document_posted do
      argument(:document_id, :uuid, allow_nil?: false)
    end
  end
end

defmodule Lagrange.Platform.TestSupport.Postings.Sales do
  @moduledoc "Test-only domain of the document that emits `:document_posted`."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Platform.TestSupport.Postings.Document)
  end
end

defmodule Lagrange.Platform.TestSupport.Postings.Ledgers do
  @moduledoc "Test-only domain of the ledgers that listen to `:document_posted`."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Platform.TestSupport.Postings.Ledger)
    resource(Lagrange.Platform.TestSupport.Postings.InlineLedger)
  end
end

defmodule Lagrange.Platform.TestSupport.Postings.Document do
  @moduledoc "A test-only document whose `:post` emits `:document_posted`."
  use Ash.Resource, domain: Lagrange.Platform.TestSupport.Postings.Sales

  actions do
    action :post do
      description("Posts the document, emitting `:document_posted`.")
      argument(:document_id, :uuid, allow_nil?: false)
      emit(Lagrange.Platform.TestSupport.Postings.Signals, :document_posted)
      run(fn _input, _context -> :ok end)
    end
  end
end

defmodule Lagrange.Platform.TestSupport.Postings.Recalculate do
  @moduledoc """
  Recalculates a ledger for a posted document: writes a tenant note naming
  it and tells the calling test who it ran as. It raises while the calling
  process holds `:recalculate_fails`, as a listener whose write failed.
  """
  use Lagrange.Outbox.Listener

  @impl Lagrange.Outbox.Listener
  def listen(input, _opts, context) do
    %{document_id: document_id} = input.arguments.signal

    Lagrange.Platform.TestSupport.TenantNote
    |> Ash.Changeset.for_create(:create, %{body: "recalculated #{document_id}"},
      tenant: context.tenant,
      authorize?: false
    )
    |> Ash.create!()

    if Process.get(:recalculate_fails), do: raise("the recalculation failed")

    send(self(), {:recalculated, document_id, context.tenant, context.actor && context.actor.id})
    :ok
  end
end

defmodule Lagrange.Platform.TestSupport.Postings.Ledger do
  @moduledoc "A test-only ledger recalculated after a posting commits (`platform/FR-121`)."
  use Ash.Resource, domain: Lagrange.Platform.TestSupport.Postings.Ledgers

  signals_in do
    from Lagrange.Platform.TestSupport.Postings.Signals do
      on(:document_posted, :recalculate, delivery: {AshOban.Signals, queue: :effects})
    end
  end

  actions do
    action :recalculate do
      description("Recalculates the ledger for the posted document.")

      argument(:signal, Lagrange.Platform.TestSupport.Postings.Signals.DocumentPosted,
        allow_nil?: false
      )

      run(Lagrange.Platform.TestSupport.Postings.Recalculate)
    end
  end
end

defmodule Lagrange.Platform.TestSupport.Postings.InlineLedger do
  @moduledoc """
  A test-only ledger in `Ledgers` that listens to a `Sales` posting with
  the inline delivery, in the posting's commit (`platform/FR-122/S1`).
  """
  use Ash.Resource, domain: Lagrange.Platform.TestSupport.Postings.Ledgers

  signals_in do
    from Lagrange.Platform.TestSupport.Postings.Signals do
      on(:document_posted, :recalculate)
    end
  end

  actions do
    action :recalculate do
      description("Recalculates nothing; its listener is what the check reads.")

      argument(:signal, Lagrange.Platform.TestSupport.Postings.Signals.DocumentPosted,
        allow_nil?: false
      )

      run(fn _input, _context -> :ok end)
    end
  end
end
