defmodule Lagrange.Loop.Steward.Actions do
  @moduledoc """
  The verbs the steward calls (`coding-loop/FR-365`, design D2), one
  callback each. The steward's runner decides whether to call one; an
  implementation only runs it. `Lagrange.Loop.Steward.HostActions` is the
  host's, and a test passes its own.

  Each callback gets the trigger row and the context: `root` (the
  repository), `repo`, `entry` (the policy entry) and `opts` (the pass's
  options). An action that ran returns `{:ok, %{command:, result:}}`, with
  `usage: %{turns:, tokens:}` when it spent model turns and `started:` the
  lane branches it started, if any; one that did not, `{:error, reason}`.
  """
  @moduledoc tier: :internal

  @type context :: %{root: Path.t(), repo: String.t(), entry: map(), opts: keyword()}
  @type done :: %{
          required(:command) => String.t(),
          required(:result) => String.t(),
          optional(:usage) => %{turns: non_neg_integer(), tokens: non_neg_integer()},
          optional(:started) => [String.t()]
        }
  @type result :: {:ok, done()} | {:error, term()}

  @doc "Lands the batch the trigger names."
  @callback land(trigger :: map(), context()) :: result()

  @doc "Reruns the run, or its failed steps, the trigger names."
  @callback rerun(trigger :: map(), context()) :: result()

  @doc "Deploys the green main the trigger names to staging."
  @callback deploy(trigger :: map(), context()) :: result()

  @doc "Approves the draft the trigger names, marked `Acted-By: steward`."
  @callback approve(trigger :: map(), context()) :: result()

  @doc "Answers the ask the trigger names with `text`."
  @callback answer(trigger :: map(), text :: String.t(), context()) :: result()

  @doc """
  Closes the ask the trigger names, whose run can no longer take an answer,
  with `reason` (`coding-loop/FR-1654`).
  """
  @callback close(trigger :: map(), reason :: String.t(), context()) :: result()

  @doc "Asks the model to pick one of `options` for the ask the trigger names."
  @callback choose(trigger :: map(), options :: [String.t()], context()) ::
              {:ok, String.t(), %{turns: non_neg_integer(), tokens: non_neg_integer()}}
              | {:error, term()}

  @doc "What a converge of the trigger's host would change: the roles and the diff, read only."
  @callback converge_check(trigger :: map(), context()) ::
              {:ok, %{host: String.t(), roles: [String.t()], diff: String.t()}} | {:error, term()}

  @doc "Converges the trigger's host."
  @callback converge(trigger :: map(), context()) :: result()

  @doc """
  The command `verb` (`:land`, `:rerun`, `:deploy`, `:approve`, `{:answer,
  text}`, `{:close, reason}` or `:converge`) runs for the trigger, without running it; the
  shadow pass names it (`coding-loop/FR-497`).
  """
  @callback command(
              verb :: atom() | {:answer, String.t()} | {:close, String.t()},
              trigger :: map(),
              context()
            ) ::
              String.t()

  @doc """
  The verbs the host cannot run, each with the reason, given the pass's
  options (`coding-loop/FR-1612`); an entry that needs one is refused.
  """
  @callback lacks(opts :: keyword()) :: %{optional(atom()) => String.t()}

  @optional_callbacks command: 3, lacks: 1, close: 3
end
