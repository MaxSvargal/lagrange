defmodule Lagrange.Engine.Test.LintBooks do
  @moduledoc "A domain of one verified resource, for the `ash_domains` read of `lagrange.engine.lint.examples`."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Engine.Test.LintBooks.Ledger)
  end
end

defmodule Lagrange.Engine.Test.LintBooks.Ledger do
  @moduledoc "One action, with an `untested` reason so the lint prints it."
  use Ash.Resource,
    domain: Lagrange.Engine.Test.LintBooks,
    data_layer: Ash.DataLayer.Ets,
    extensions: [Lagrange.Resource.Verification]

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
  end

  actions do
    defaults([:read])
  end

  verification do
    untested(:read, "a fixture of the domains test")
  end
end
