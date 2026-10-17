defmodule Axonn.Engine.AddresseeKind do
  @moduledoc """
  The tag of an addressee, as a message row stores it.

  In memory an addressee is a tagged tuple (`{:role, run_id, role}`,
  `{:design, variant_id}`, `:brief`, ...). On the row the tag lives here and the
  references in nullable foreign keys, since a map column could carry no
  foreign key and no index.

  `pages` has no destination yet; it is in the set because widening a closed
  set is a migration.
  """
  use Ash.Type.Enum,
    values: [
      role: [
        label: "A role of a running build",
        description:
          "The role a live run is working in; the sentence waits for its next boundary."
      ],
      paused: [
        label: "A paused run",
        description: """
        A run a person paused. The variant is set when the sentence is to one
        design of a paused fan-out.
        """
      ],
      gate: [
        label: "An open question",
        description: "A gate the run is parked on; the sentence is its answer or a note to it."
      ],
      design: [
        label: "A finished design",
        description:
          "One design the person can revise; the sentence is read before it is acted on."
      ],
      application: [
        label: "The built application",
        description: "The environment a finished build runs in."
      ],
      brief: [
        label: "A new brief",
        description: "The start of a new run, held while another is working."
      ],
      lane: [
        label: "One lane of a fan-out",
        description:
          "A design still being generated; it is paused and continues carrying the sentence."
      ],
      pages: [
        label: "The pages of a design",
        description: "Reserved. No destination delivers to it yet."
      ]
    ]
end
