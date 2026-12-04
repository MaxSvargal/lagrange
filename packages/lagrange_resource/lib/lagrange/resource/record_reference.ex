defmodule Lagrange.Resource.RecordReference do
  @moduledoc """
  A resource's `record_reference` section (`tenancy/FR-037`, `tenancy/FR-038`):
  `reference :owner` adds `owner_type` and `owner_id` and an index over the
  pair, `kind_reference :owner` adds `owner_kind`. Each kind is checked
  against the section's `registry`, a `Lagrange.Resource.Reference.Registry`.
  Part of the `Lagrange.Resource` extension.

      record_reference do
        registry(MyApp.References)
        reference(:owner)
        kind_reference(:subject)
      end
  """

  alias Lagrange.Resource.RecordReference.{Kind, Record}

  @reference %Spark.Dsl.Entity{
    name: :reference,
    describe: "Adds `<role>_type` and `<role>_id` and an index over the pair.",
    examples: ["reference(:owner)", "reference(:target, id_type: :string)"],
    target: Record,
    args: [:role],
    schema: [
      role: [type: :atom, required: true, doc: "The prefix of the two attributes."],
      id_type: [
        type: {:in, [:uuid, :string]},
        default: :uuid,
        doc: "The type of `<role>_id`: `:string` for a target keyed by a string."
      ]
    ]
  }

  @kind_reference %Spark.Dsl.Entity{
    name: :kind_reference,
    describe: "Adds `<role>_kind` alone.",
    examples: ["kind_reference(:subject)"],
    target: Kind,
    args: [:role],
    schema: [role: [type: :atom, required: true, doc: "The prefix of the attribute."]]
  }

  @doc false
  def section,
    do: %Spark.Dsl.Section{
      name: :record_reference,
      describe: "References by role to records of the kinds a registry knows.",
      examples: [
        """
        record_reference do
          registry(MyApp.References)
          reference(:owner)
          kind_reference(:subject)
        end
        """
      ],
      schema: [
        registry: [
          type: :atom,
          doc: "The `Lagrange.Resource.Reference.Registry` module that lists the kinds."
        ]
      ],
      entities: [@reference, @kind_reference]
    }

  @doc "The declared references of `resource`."
  @spec references(module() | map()) :: [Record.t() | Kind.t()]
  def references(resource), do: Spark.Dsl.Extension.get_entities(resource, [:record_reference])

  @doc "The registry `resource` names, or `nil`."
  @spec registry(module() | map()) :: module() | nil
  def registry(resource),
    do: Spark.Dsl.Extension.get_opt(resource, [:record_reference], :registry, nil)

  @doc "The kind attribute of a declared reference."
  @spec kind_attribute(Record.t() | Kind.t()) :: atom()
  def kind_attribute(%Record{role: role}), do: :"#{role}_type"
  def kind_attribute(%Kind{role: role}), do: :"#{role}_kind"
end
