defmodule Axonn.TestKitWeb.Fixture.SignOff do
  @moduledoc "The fixture product's pipeline (`testing/FR-036`): `drafting` parks on `:sign_off`, then `filing` ends the run."
  use Axonn.Engine.Pipeline.Dsl

  pipeline_name(:sign_off)

  roles do
    role(:drafting,
      module: Axonn.TestKitWeb.Fixture.SignOff.Drafting,
      label: "Drafting",
      description: "Drafts the note the instruction asks for."
    )

    role(:filing,
      module: Axonn.TestKitWeb.Fixture.SignOff.Filing,
      label: "Filing",
      description: "Files the signed-off note."
    )
  end

  pipeline do
    stage(:drafting, next: {:role, :filing}, gate: :sign_off)
    stage(:filing, next: :complete)
  end

  routes do
    route(:sign_off, start: :drafting)
  end

  gates do
    gate :sign_off do
      label("Waiting for you to sign the note off")
      as(:buttons)
      action(:approve, label: "Sign it off", style: :primary)
      action(:discard, label: "Discard", style: :danger, inputs: [], effect: :cancel)
    end
  end
end

defmodule Axonn.TestKitWeb.Fixture.SignOff.Drafting do
  @moduledoc "Drafts the run's instruction without calling a model."
  use Axonn.Engine.Roles.Base, role: :drafting

  @impl true
  def job, do: "sign off: draft the note"

  @impl true
  def reads, do: []

  @impl true
  def plan(input, _context), do: Axonn.Engine.Test.EchoRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Axonn.Engine.Test.EchoRoles.output(input)
end

defmodule Axonn.TestKitWeb.Fixture.SignOff.Filing do
  @moduledoc "Files the run's instruction without calling a model."
  use Axonn.Engine.Roles.Base, role: :filing

  @impl true
  def job, do: "sign off: file the note"

  @impl true
  def reads, do: []

  @impl true
  def plan(input, _context), do: Axonn.Engine.Test.EchoRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Axonn.Engine.Test.EchoRoles.output(input)
end

defmodule Axonn.TestKitWeb.Fixture.Pipelines do
  @moduledoc "The fixture product's pipeline registry."
  use Axonn.Engine.Registry,
    default: Axonn.TestKitWeb.Fixture.SignOff,
    pipelines: [Axonn.TestKitWeb.Fixture.SignOff],
    retired: []
end
