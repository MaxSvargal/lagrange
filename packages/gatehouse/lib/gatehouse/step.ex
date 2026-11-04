defmodule Gatehouse.Step do
  @moduledoc """
  One gate step: what it checks, how to run it, its prerequisites, the steps
  it starts after (`nil`: the step listed before it), its diff scope (the
  `paths:` globs it reads, or a `scope:` the project's planner decides), its
  fix, what it guards (`:isolation` or `:security`, which keeps it off a
  demotion report), the `Gatehouse.Check` behind it, whose findings `mix
  gatehouse.step` reports one by one, and `inputs`, a function naming what it
  inspects outside this checkout, so a ledger row counts only while that stays
  the same (`nil` from the function means it cannot tell, and nothing is reused).

  A fix is `{:run, command}`, a command with no judgment that `mix
  gatehouse.fix` runs; `{:command, command}`, one a person decides to run; or
  `{:edit, text}`, where to edit and what to put there.
  """
  @moduledoc tier: :public
  @enforce_keys [:name, :run, :fix]
  defstruct [
    :name,
    :run,
    :fix,
    :command,
    :check,
    :inputs,
    checks: "",
    needs: [],
    after: nil,
    scope: nil,
    paths: nil,
    guards: nil
  ]

  @type fix :: {:run, String.t()} | {:command, String.t()} | {:edit, String.t()} | nil
  @type t :: %__MODULE__{
          name: String.t(),
          run: ([String.t()] -> term()),
          fix: fix(),
          command: String.t() | nil,
          check: module() | nil,
          inputs: (-> String.t() | nil) | nil,
          checks: String.t(),
          needs: [String.t()],
          after: [String.t()] | nil,
          scope: String.t() | nil,
          paths: [String.t()] | nil,
          guards: :isolation | :security | nil
        }
end
