defmodule Lagrange.Loop.Progress do
  @moduledoc """
  The one line a person sees for a loop event as it is recorded
  (`coding-loop/FR-236`); nil for an event that has no line.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Weights

  @title 60
  @ask 100

  @doc "The progress line of an event of `kind` with `data`, or nil."
  @spec line(String.t(), map()) :: String.t() | nil
  def line("task_started", d), do: "task #{d["task"]}: #{cut(d["title"], @title)}"

  def line("turn", d) do
    tokens =
      if d["usage_reported"] == false,
        do: "tokens unknown",
        else:
          "#{d["weighted"] || Weights.weigh(d)} weighted tokens, peak context #{d["turn_peak"] || 0}"

    "  #{if d["role"] == "reviewer", do: "reviewer", else: "coder"} turn ended: #{tokens}"
  end

  def line("check", %{"passed" => true}), do: "  check passed"

  def line("check", d),
    do:
      "  check failed: #{length(d["findings"] || [])} findings (#{Enum.join(d["failing"] || [], ", ")})"

  def line("closed", d),
    do: "  task #{d["task"]} ticked, commit #{String.slice(d["commit"] || "", 0, 8)}"

  def line("overflow", d), do: "  task #{d["task"]} overflowed: #{d["outcome"]}"

  def line("stopped", d),
    do: "  task #{d["task"]} stopped short at #{d["peak"]} of a soft share of #{d["soft"]}"

  def line("verdict", %{"verdict" => "waiting"} = d),
    do: "  task #{d["task"]} parked, ask: #{cut(d["ask"], @ask)}"

  def line("verdict", %{"verdict" => "held"} = d),
    do: "  task #{d["task"]} held, no ask: #{d["hold"]}"

  def line("verdict", %{"verdict" => v} = d) when v in ["stalled", "refused"],
    do: "  task #{d["task"]} #{v}: #{cut(d["reason"], @ask)}"

  def line("harness_fault", d), do: "  harness fault: #{cut(d["reason"], @ask)}"

  def line("loop_ended", d), do: "loop ended: #{d["outcome"]}, exit #{d["exit"]}"

  def line(_kind, _data), do: nil

  @doc "`text` on one line, cut to `n` characters with an ellipsis."
  @spec cut(term(), pos_integer()) :: String.t()
  def cut(text, n) do
    one = text |> to_string() |> String.replace(~r/\s+/, " ") |> String.trim()
    if String.length(one) <= n, do: one, else: String.slice(one, 0, n - 3) <> "..."
  end
end
