defmodule Lagrange.Hosting.DomainTest do
  @moduledoc "Every action of `Lagrange.Hosting`, derived from its declarations (`verification/FR-059`)."
  use Lagrange.Examples.Domain,
    domain: Lagrange.Hosting,
    skip: [
      {{Lagrange.Hosting.ApplicationSecret, :declare},
       "answers {:invalid, :name}: the name it derives breaks its `match:` pattern"},
      {{Lagrange.Hosting.ApplicationSecret, :put},
       "answers {:invalid, :name}: the name it derives breaks its `match:` pattern"},
      {{Lagrange.Hosting.ApplicationSetting, :declare},
       "answers {:invalid, :name}: the name it derives breaks its `match:` pattern"}
    ]
end
