defmodule Lagrange.Engine.Roles.RoleUsingTest do
  @moduledoc """
  What `use Lagrange.Engine.Roles.Base` may and may not put in a role module.

  ## Read off the expansion, not off a module that uses it

  Every role writes its own `plan/2` and `execute/3`, so a default injected by
  the macro would be overridden in all of them and no suite would notice. The
  module that *would* notice is the next role -- the one someone starts by
  writing `use` and a name -- and it does not exist yet.

  ⚠️ This said "the four roles" and "the fifth role"; there are five now, the
  last being `Axonn.Build.Roles.Verifier`. The number was never the claim.
  What matters is that the set of roles that override the defaults is *all of
  them*, which stays true every time the set grows -- and that is precisely why
  this file reads the macro's output rather than any role module.

  So this reads the macro's own output. `injection/1` is the AST `__using__/1`
  injects; the names it defines are a list, and "the list contains no `plan` and no
  `execute`" is checkable today against a role nobody has written.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- use Role injects no default plan or execute into a role module

  alias Lagrange.Engine.Roles.Base

  defp defined_names do
    Base.injection(role: :probe)
    |> Macro.prewalk([], fn
      {:def, _meta, [{name, _, _} | _]} = node, names -> {node, [name | names]}
      {:defp, _meta, [{name, _, _} | _]} = node, names -> {node, [name | names]}
      node, names -> {node, names}
    end)
    |> elem(1)
    |> Enum.uniq()
  end

  @tag subject: "Lagrange.Engine.Roles.Base/injects-role-s-name-two"
  test "injects the role's name, its two input readers, the bounded re-ask and the default decision" do
    names = defined_names()

    assert :role in names
    assert :objective in names
    assert :constraints in names
    assert :ask in names
    assert :decide in names
  end

  # ⚠️ The oracle.
  @tag subject: "Lagrange.Engine.Roles.Base/injects-no-plan-no-execute"
  test "injects no plan and no execute, not even one that refuses" do
    names = defined_names()

    refute :plan in names
    refute :execute in names
    refute :self_check in names
  end
end
