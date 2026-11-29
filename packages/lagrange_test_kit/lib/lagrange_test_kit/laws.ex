defmodule LagrangeTestKit.Laws do
  @moduledoc """
  Runs every kit's laws over the resources of the named domains, one test
  per law and resource under the law's subject key (`testing/FR-1267`).
  The test module names no kit:

      use ExUnit.Case, async: true
      use LagrangeTestKit.Laws, domains: [MyApp.Billing]
  """
  @moduledoc tier: :extension

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      for domain <- Keyword.fetch!(opts, :domains),
          resource <- Ash.Domain.Info.resources(domain),
          {kit, extension, law} <- LagrangeTestKit.Kit.laws_for(resource) do
        @lagrange_law {kit, extension, resource, law.key}
        @tag subject: LagrangeTestKit.Kit.subject(kit, law, resource)
        @tag requirement: law.requirement
        test "#{inspect(kit)} #{law.key} holds for #{inspect(resource)} (#{law.requirement})" do
          {kit, extension, resource, key} = @lagrange_law
          LagrangeTestKit.Kit.run!(kit, extension, resource, key)
        end
      end
    end
  end
end
