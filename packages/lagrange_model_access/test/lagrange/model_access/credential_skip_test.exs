defmodule Lagrange.ModelAccess.CredentialSkipTest do
  @moduledoc """
  `verification/FR-059`: the mount's `domain_skip:` leaves out one example
  of an action, `missing_row` of a credential's updates, while the action's
  base and other derived examples still run.
  """
  # guards: a {resource, action, example} skip drops the whole action, or skips nothing
  use ExUnit.Case, async: true

  alias Lagrange.Examples.Domain
  alias Lagrange.ModelAccess.Credential

  @updates [:revoke, :rotate, :expire]

  defp examples(skip) do
    {suites, _unbuildable, skipped} =
      Domain.plan(Lagrange.ModelAccess, __MODULE__,
        resources: [Credential],
        skip: skip,
        derive: [:constraints, :identities, :read_back]
      )

    names =
      for {_name, {Credential, action}, examples} <- suites,
          action in @updates,
          into: %{},
          do: {action, Enum.map(examples, & &1.name)}

    {names, Map.new(skipped)}
  end

  @tag subject: "Lagrange.ModelAccess.Credential/domain-skip-leaves-out-one-example"
  test "the configured skip leaves out missing_row of each update and keeps the rest" do
    skip = Application.fetch_env!(:lagrange_test_kit, LagrangeTestKit)[:domain_skip]
    {kept, skipped} = examples(skip)
    {whole, _none} = examples([])

    for action <- @updates do
      assert :missing_row in whole[action]
      assert kept[action] == whole[action] -- [:missing_row]
      assert :generated in kept[action]

      assert skipped["Lagrange.ModelAccess.Credential.#{action}/missing_row"] =~
               "check-the-stored-credential-row-on-update"
    end
  end
end
