defmodule Lagrange.Engine.MessageFate do
  @moduledoc """
  What became of a sentence a person sent.

  The fate is written in the transaction that decides it, by the destination
  action that settles the sentence, never derived afterwards. `held`,
  `handed_back`, and a revision's `absorbed` have no destination record a
  calculation could read, so a derived fate would cover only half of them.
  `Lagrange.Engine.Message` holds the transitions between these values.
  """
  @moduledoc tier: :internal
  use Ash.Type.Enum,
    values: [
      pending: [
        label: "Waiting",
        description:
          "Handed to something that settles it later, such as a directive at a boundary."
      ],
      delivered: [
        label: "Delivered",
        description: "The role it was addressed to received it."
      ],
      absorbed: [
        label: "Taken into a revision",
        description: "A design read it as a change and opened a revision from it."
      ],
      held: [
        label: "Held",
        description:
          "A brief kept until the working run finishes, or until the person sends it now."
      ],
      started: [
        label: "Started a run",
        description: "A held or immediate brief admitted a run of its own."
      ],
      undelivered: [
        label: "Not delivered",
        description: "Its directive was abandoned before any role received it."
      ],
      answered: [
        label: "Answered here",
        description:
          "A progress question the platform answered from the plan, not sent to the role."
      ],
      handed_back: [
        label: "Handed back",
        description: """
        Nothing took it: a question, a sentence meant elsewhere, an unfinished
        design, a removed brief, or a revision the person withdrew. The words
        go back to the person.
        """
      ]
    ]
end
