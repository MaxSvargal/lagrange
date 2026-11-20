# protects: coding-loop/FR-607 the loop commits a task under the first marker or note subject that is printable ASCII, else the change's title and the task id, and records each subject it dropped
defmodule Lagrange.Loop.SubjectGuardTest do
  use Lagrange.Loop.Case, async: true

  @change "add-stock-check"

  defp note(subject),
    do: %{"done" => "did it", "fragile" => "nothing", "next" => "next", "subject" => subject}

  defp closed!(dir, line, subject) do
    root = repo!(dir, %{@change => %{tasks: tasks([line])}})

    {{:ok, :converged, loop}, _script} =
      run_loop(root, [@change], [%{write: %{"lib/a.ex" => "a"}, note: note(subject)}])

    [run] = runs(loop)
    [closed] = events(loop, "closed")
    {subjects(root, run.branch), closed.data}
  end

  @tag scenario: "coding-loop/FR-607/S1"
  test "a note subject outside ASCII falls back to the title", %{dir: dir} do
    {subjects, closed} = closed!(dir, "2.1 Check the stock", "V\u00e9rifier le stock")

    assert subjects == ["Add stock check 2.1"]
    assert closed["dropped"] == ["V\u00e9rifier le stock"]
  end

  @tag scenario: "coding-loop/FR-607/S2"
  test "an ASCII note subject is kept after a dropped marker", %{dir: dir} do
    {subjects, closed} =
      closed!(dir, "2.1 Check the stock {subject: V\u00e9rifier}", "Check the stock")

    assert subjects == ["Check the stock"]
    assert closed["dropped"] == ["V\u00e9rifier"]
  end
end
