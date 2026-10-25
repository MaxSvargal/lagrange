# ⚠️ `Code.require_file/2` before `defmodule`, and guarded against a second
# load, for the reasons `Axonn.DomainGraphBaselineTest` states at length:
# `Ops.DomainGraph` is a build tool that is deliberately not compiled into any
# application, and loading it in `setup_all` would leave the test bodies
# compiling against an unavailable module.
defmodule Axonn.Resource.BoundaryTest do
  @moduledoc """
  `Axonn.Resource` depends on nothing in the umbrella's domains.

  ## Why this matters more than it looks

  This is the umbrella's first `Spark.Dsl.Extension`, and every domain that
  adopts it points at it. A node in that position, with no stated boundary,
  is where cross-domain helpers accumulate: the first `alias Axonn.Accounts`
  added "just to read the actor" is never the last, and by the time anyone
  notices, the module every resource compiles against reaches into half the
  system. `enforce-the-domain-graph` is a hard dependency of this change for
  exactly this reason.

  ## Why a test and not `use Boundary`

  Same answer as `Axonn.DomainGraphBaselineTest`, and its moduledoc has the
  measurement: `Boundary.Checker.errors/2` calls `cycles/1` unconditionally
  and this umbrella's measured graph has eight mutually-referencing pairs, so
  turning `boundary` on inside `apps/axonn` is a red build before a single new
  violation exists.

  ⚠️ The check reads the **AST**, not the text. Both the extension's moduledoc
  and this change's design name real resources -- `Axonn.Engine.Run`,
  `Axonn.Tenancy.Tenant` -- as examples of what a declaration looks like. A
  `grep` would call those violations. An alias inside a documentation string is
  not a dependency, and a check that cannot tell the difference is one people
  learn to work around by not writing examples.
  """
  use ExUnit.Case, async: true
  # guards: lint: the Axonn.Resource extension references no umbrella domain module

  @extension_files [
    "lib/axonn/resource.ex",
    "lib/axonn/resource/changes/require_state.ex",
    "lib/axonn/resource/info.ex",
    "lib/axonn/resource/tenant_isolation.ex",
    "lib/axonn/resource/verifiers/state_guard.ex",
    "lib/axonn/resource/verifiers/tenant_isolation.ex"
  ]

  @app_root Path.expand("../../../../packages/axonn_resource", __DIR__)

  @tag subject: "Ops.DomainGraph/every-file-extension-exists-where"
  test "every file of the extension exists where this test says it does" do
    for file <- @extension_files do
      assert File.exists?(Path.join(@app_root, file)),
             "#{file} is listed as part of the extension and is not there. If it moved, " <>
               "move it in this list too -- a boundary check over a file that no longer " <>
               "exists passes for the wrong reason."
    end
  end

  @tag subject: "Ops.DomainGraph/extension-references-no-module-any"
  test "the extension references no module in any of the umbrella's domains" do
    domains = Ops.DomainGraph.nodes() -- ["Resource"]

    for file <- @extension_files do
      referenced = file |> Path.expand(@app_root) |> domain_references(domains)

      assert referenced == [],
             """
             #{file} references #{inspect(referenced)}.

             `Axonn.Resource` is the node every domain that adopts it points at. It may not
             point back. If this file needs something a domain has, the thing it needs
             belongs on the resource being verified -- reachable through the DSL state the
             verifier is already handed -- not through an alias into a domain.
             """
    end
  end

  defp domain_references(path, domains) do
    {_ast, found} =
      path
      |> File.read!()
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {:__aliases__, _meta, [:Axonn, segment | _rest]} = node, acc when is_atom(segment) ->
          {node, [Atom.to_string(segment) | acc]}

        node, acc ->
          {node, acc}
      end)

    found |> Enum.filter(&(&1 in domains)) |> Enum.uniq() |> Enum.sort()
  end
end
