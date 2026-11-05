defmodule Lagrange.Engine.Test.DeadlineFlows.Moments do
  @moduledoc """
  Deadline functions for `engine/FR-558`: the month's close at 18:00 in the
  tenant's zone, held here as the fixed offset +04:00, and an answer that is
  no moment.
  """

  @offset_hours 4

  @doc "The 25th of `now`'s month at 18:00 at +04:00, or the next month's once that has passed."
  @spec close_day(map(), Lagrange.Engine.Flow.Context.t()) :: DateTime.t()
  def close_day(_state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, :deadline)
    this = close(context.now.year, context.now.month)

    if DateTime.compare(this, context.now) == :gt,
      do: this,
      else: close(context.now |> Date.end_of_month() |> Date.add(1) |> then(&{&1.year, &1.month}))
  end

  @doc "Answers `nil`."
  @spec nothing(map(), Lagrange.Engine.Flow.Context.t()) :: nil
  def nothing(_state, _context), do: nil

  defp close({year, month}), do: close(year, month)

  defp close(year, month),
    do: DateTime.new!(Date.new!(year, month, 25), Time.new!(18 - @offset_hours, 0, 0), "Etc/UTC")
end

defmodule Lagrange.Engine.Test.DeadlineFlows.MonthClose do
  @moduledoc "A wait for payment until the month's close, then a reminder (`engine/FR-558`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.DeadlineFlows.Moments
  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_month_close)

  flow do
    wait(:paid,
      on: {:signal, :paid},
      deadline: {Moments, :close_day},
      on_deadline: :remind,
      next: :close,
      label: "Waiting for payment",
      description: "Holds the run until the payment arrives or the month closes."
    )

    step(:close,
      run: B.Mark,
      next: :complete,
      label: "Closing the month",
      description: "Closes the month once the payment arrived."
    )

    step(:remind,
      run: B.Mark,
      label: "Reminding",
      description: "Reminds the payer once the month closed unpaid."
    )
  end
end

defmodule Lagrange.Engine.Test.DeadlineFlows.NoMoment do
  @moduledoc "A wait whose deadline function answers `nil` (`engine/FR-558`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.DeadlineFlows.Moments
  alias Lagrange.Engine.Test.Flows.Bodies, as: B

  pipeline_name(:flow_no_moment)

  flow do
    wait(:settlement,
      on: {:signal, :settled},
      deadline: {Moments, :nothing},
      on_deadline: :nudge,
      label: "Waiting for settlement",
      description: "Holds the run until the settlement arrives."
    )

    step(:nudge,
      run: B.Mark,
      label: "Nudging",
      description: "Nudges the payer."
    )
  end
end
