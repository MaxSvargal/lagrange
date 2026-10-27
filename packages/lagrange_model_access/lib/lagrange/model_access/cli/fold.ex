defmodule Lagrange.ModelAccess.Cli.Fold do
  @moduledoc """
  The pure fold from the harness's framed lines to decoded events
  (`agents/FR-264`).

  `Lagrange.ModelAccess.Cli.Stream` classifies each line it frames here, and so
  does `Lagrange.Engine.Executor.Recording.play/2` over a kept recording (the
  replay of `agents/FR-421`, and the product's `TestSupport.RecordingDriver` in
  tests). One fold for both is what makes a played-back invocation decode to the events the live
  one produced.

  Nothing here reads a port, the clock or the process: the driver's own
  effects (the raw record, the version floor, `on_event`, closing the input
  after the terminal line) stay in `Stream`.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Roles.Model.Harness.Wire

  @typedoc "What one framed line is to the driver."
  @type line_kind ::
          {:event, Wire.line()}
          | {:control_request, map()}
          | :control_response
          | :skip

  @doc """
  Classifies one framed line.

  * `{:event, event}` -- a line of the turn, wrapped by `Wire.event/1`.
  * `{:control_request, request}` -- the harness asking the platform
    something; the driver answers it, and it is not part of the turn.
  * `:control_response` -- the reply to the platform's own interrupt; not
    part of the turn.
  * `:skip` -- a line that is not JSON: stderr is merged into stdout, so
    such lines are ordinary.
  """
  @spec classify(binary()) :: line_kind()
  def classify(line) when is_binary(line) do
    case Lagrange.ModelAccess.Cli.Events.parse_event(line) do
      {:ok, %{"type" => "control_response"}} -> :control_response
      {:ok, %{"type" => "control_request"} = request} -> {:control_request, request}
      {:ok, event} -> {:event, Wire.event(event)}
      {:error, :unparseable} -> :skip
    end
  end

  @doc "The events a sequence of framed lines decodes to, in order."
  @spec events(Enumerable.t()) :: [Wire.line()]
  def events(lines) do
    Enum.flat_map(lines, fn line ->
      case classify(line) do
        {:event, event} -> [event]
        _not_of_the_turn -> []
      end
    end)
  end
end
