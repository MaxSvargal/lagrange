defmodule Lagrange.Hosting.Routing.TenantIdIsNeverAnActorSourceTest do
  @moduledoc """
  No module under `lib` hands an Ash call a `%{tenant_id: ...}` map as
  its `actor:`.

  `Lagrange.Hosting.Routing`'s policies compare `tenant_id` with `^context(:tenant_id)`,
  which `Lagrange.Scope` supplies. A construction site of that shape would be a
  second tenant seam beside the scope: either dead (no policy reads it) or, if
  a policy drifted back to `actor(:tenant_id)`, one that bypasses the scope.
  The number of permitted sites is zero.

  ## The pattern is `actor:`, not the map alone

  `%{tenant_id: ...}` as a *bare* map literal occurs in dozens of modules as
  telemetry metadata, Oban job args, Ash **context** maps and policy-check
  argument maps, and none of them is an actor. What makes the shape an actor is
  its position, so that is what is matched: an `actor:` keyword pair whose value
  is a map literal with a `tenant_id` key.

  ## Why a parse rather than a grep

  `String.contains?/2` over the bytes reports prose, this moduledoc included.
  Comments and `@doc` attributes do not survive `Code.string_to_quoted!/1` and
  a walk that drops doc nodes.
  """
  use ExUnit.Case, async: true

  @roots [
    Path.expand("../../../../lib", __DIR__),
    Path.join(Path.dirname(Mix.Project.deps_paths()[:lagrange_engine]), "lagrange_web_kit/lib")
  ]

  @doc_attributes [:doc, :moduledoc, :typedoc, :shortdoc]

  @tag subject:
         "Lagrange.Hosting.Routing.DomainRegistration/module-passes-tenant-id-map-ash-actor"
  test "no module passes a tenant_id map as an Ash actor" do
    offenders =
      @roots
      |> Enum.flat_map(&Path.wildcard(Path.join(&1, "**/*.ex")))
      |> Enum.filter(&(&1 |> File.read!() |> passes_map_as_actor?()))
      |> Enum.map(&relative/1)
      |> Enum.sort()

    assert offenders == [],
           """
           A `%{tenant_id: ...}` map literal is passed as an Ash `actor:` in:

           #{Enum.map_join(offenders, "\n", &("  - " <> &1))}

           Pass `scope: scope` instead. Routing policies read
           `^context(:tenant_id)`, which the scope supplies (`routing/FR-048`).
           """
  end

  @tag subject: "Lagrange.Hosting.Routing.DomainRegistration/assertion-sees-construction-site"
  test "the assertion sees a construction site" do
    # The mechanism has to be shown to fail, or it is a comment.
    site = """
    defmodule Scratch do
      def domains(scope) do
        Ash.read(Lagrange.Hosting.Routing.DomainRegistration, actor: %{tenant_id: scope.tenant.id})
      end
    end
    """

    assert passes_map_as_actor?(site)

    through_the_scope = """
    defmodule Scratch do
      @moduledoc "Builds actor: %{tenant_id: id}."
      # actor: %{tenant_id: id} in a comment is not a construction site.
      def domains(scope) do
        Ash.read(Lagrange.Hosting.Routing.DomainRegistration, scope: scope)
      end
    end
    """

    refute passes_map_as_actor?(through_the_scope)
  end

  @tag subject: "Lagrange.Hosting.Routing.DomainRegistration/tenant-id-map-actor-violation"
  test "a tenant_id map that is not an actor is not a violation" do
    # If this starts failing, the pattern has been widened back into noise.
    not_an_actor = """
    defmodule Scratch do
      def emit(tenant_id) do
        :telemetry.execute([:axonn, :thing], %{count: 1}, %{tenant_id: tenant_id})
      end

      def read(tenant_id) do
        Ash.read(Thing, tenant: tenant_id, context: %{tenant_id: tenant_id})
      end
    end
    """

    refute passes_map_as_actor?(not_an_actor)
  end

  defp passes_map_as_actor?(source) do
    {_ast, found?} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk(false, fn
        {:@, _, [{attr, _, _}]}, acc when attr in @doc_attributes ->
          {:__documentation_dropped__, acc}

        {:actor, {:%{}, _, pairs}} = node, acc when is_list(pairs) ->
          {node, acc or Enum.any?(pairs, &tenant_id_pair?/1)}

        node, acc ->
          {node, acc}
      end)

    found?
  end

  defp tenant_id_pair?({:tenant_id, _value}), do: true
  defp tenant_id_pair?(_), do: false

  defp relative(path) do
    case String.split(path, [
           "/packages/lagrange_hosting/lib/",
           "/packages/lagrange_web_kit/lib/"
         ]) do
      [_prefix, rest] -> rest
      _ -> path
    end
  end
end
