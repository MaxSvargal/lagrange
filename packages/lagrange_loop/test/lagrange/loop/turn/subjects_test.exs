# protects: coding-loop/FR-2182 a turn's listed subjects are each answered, and the runner checks the answers
defmodule Lagrange.Loop.Turn.SubjectsTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, Turn}

  @access %{
    class: :access,
    answers: ["met", "missing", "n/a"],
    blocking: ["missing"],
    evidence: ["met"],
    reason: ["n/a"]
  }

  defmodule Judge do
    @moduledoc false
    use Lagrange.Loop.Turn

    @impl true
    def name, do: :subject_probe

    @impl true
    def entry(_task, _ctx), do: :reviewer

    @impl true
    def tools(_ctx), do: "Read"

    @impl true
    def schema do
      %{
        "type" => "object",
        "properties" => %{"verdict" => %{"type" => "string"}},
        "required" => ["verdict"]
      }
    end

    @impl true
    def prompt(_task, _args), do: "Judge."

    @impl true
    def subjects(task, _ctx), do: task.subjects

    @impl true
    def check(%{"verdict" => "block"}, _ctx),
      do: [%{step: "judge", message: "own", blocking: true}]

    def check(_answer, _ctx), do: []
  end

  defp subject(id, overrides \\ %{}),
    do: Map.merge(@access, Map.merge(%{id: id, text: "Subject #{id}."}, overrides))

  # A seat in `dir` whose account answers `note`; recorded events go to the test process.
  defp seat(dir, note) do
    me = self()

    %{
      config: Config.validate([]),
      worktree: dir,
      radius: :normal,
      session_entry: nil,
      spent: 0,
      soft: nil,
      launch_id: "c/1.1",
      task_kind: fn -> :review end,
      record: fn kind, data -> send(me, {:event, kind, data}) end,
      account: fn request, _launch ->
        send(me, {:request, request})
        {:ok, %{session_id: "s1", events: [], note: note, text: "", wall_ms: 1, halted: false}}
      end
    }
  end

  defp run(dir, subjects, note) do
    task = %{id: "1.1", change: "c", subjects: subjects}
    {:ok, turn} = Turn.run(Judge, seat(dir, note), %{prompt: "Judge.", resume: nil}, task)
    turn
  end

  defp foo!(dir) do
    File.mkdir_p!(Path.join(dir, "test"))
    File.write!(Path.join(dir, "test/foo_test.exs"), Enum.map_join(1..40, "", &"# line #{&1}\n"))
  end

  defp messages(turn), do: for(%{step: "subjects"} = f <- turn.findings, do: f.message)

  @tag scenario: "coding-loop/FR-2182/S1"
  test "an unanswered subject blocks a pass", %{dir: dir} do
    foo!(dir)
    answers = [%{"subject" => "a1", "answer" => "met", "evidence" => "test/foo_test.exs:12"}]
    turn = run(dir, [subject("a1"), subject("a2")], %{"verdict" => "pass", "answers" => answers})

    assert [message] = messages(turn)
    assert message =~ "a2"
    assert message =~ "unanswered"
    assert turn.note["verdict"] == "block"
    assert %{subjects: [_, _], answers: ^answers} = turn.subjects
    # The kind's own check runs after the subject check, on the verdict it turned to block.
    assert [%{step: "subjects"}, %{step: "judge", message: "own"}] = turn.findings

    assert_received {:request, request}
    assert request.prompt =~ "`a1`"
    assert request.prompt =~ "`a2`"
    assert request.prompt =~ "`n/a`"
    assert Map.has_key?(request.schema["properties"], "answers")
    assert Map.has_key?(request.schema["properties"], "verdict")
  end

  @tag scenario: "coding-loop/FR-2182/S2"
  test "evidence that does not exist blocks", %{dir: dir} do
    foo!(dir)
    answers = [%{"subject" => "a1", "answer" => "met", "evidence" => "test/foo_test.exs:999"}]
    turn = run(dir, [subject("a1")], %{"verdict" => "pass", "answers" => answers})

    assert [message] = messages(turn)
    assert message =~ "a1"
    assert message =~ "test/foo_test.exs:999"
    assert turn.note["verdict"] == "block"
  end

  @tag scenario: "coding-loop/FR-2182/S2"
  test "evidence on the file's last line passes, and a reason answer needs a reason", %{dir: dir} do
    foo!(dir)

    answers = [
      %{"subject" => "a1", "answer" => "met", "evidence" => "test/foo_test.exs:40"},
      %{"subject" => "a2", "answer" => "n/a", "reason" => " "}
    ]

    turn = run(dir, [subject("a1"), subject("a2")], %{"verdict" => "pass", "answers" => answers})

    assert [message] = messages(turn)
    assert message =~ "a2"
    assert message =~ "no reason"
  end

  @tag scenario: "coding-loop/FR-2182/S3"
  test "a departed answer blocks and an extra answer does not", %{dir: dir} do
    decision =
      subject("d1", %{
        class: :decision,
        answers: ["met", "departed"],
        blocking: ["departed"],
        evidence: [],
        reason: []
      })

    answers = [
      %{"subject" => "d1", "answer" => "departed"},
      %{"subject" => "zz", "answer" => "met"}
    ]

    turn = run(dir, [decision], %{"verdict" => "pass", "answers" => answers})

    assert [message] = messages(turn)
    assert message =~ "d1"
    assert message =~ "departed"
    refute Enum.any?(messages(turn), &(&1 =~ "zz"))
    assert_received {:event, "extra_answer", %{"subject" => "zz"}}
  end

  @tag scenario: "coding-loop/FR-2182/S4"
  test "an answer outside the set blocks", %{dir: dir} do
    turn =
      run(dir, [subject("a1")], %{
        "verdict" => "pass",
        "answers" => [%{"subject" => "a1", "answer" => "ok"}]
      })

    assert [message] = messages(turn)
    assert message =~ "a1"
    assert message =~ ~s("ok")
    assert turn.note["verdict"] == "block"
  end

  @tag scenario: "coding-loop/FR-2182/S4"
  test "a subject answered twice blocks, and a kind without subjects keeps its request", %{
    dir: dir
  } do
    twice = [%{"subject" => "a1", "answer" => "n/a", "reason" => "r"}]

    turn = run(dir, [subject("a1")], %{"verdict" => "pass", "answers" => twice ++ twice})
    assert [message] = messages(turn)
    assert message =~ "2 times"

    plain = run(dir, [], %{"verdict" => "pass"})
    refute Map.has_key?(plain, :subjects)
    assert plain.note["verdict"] == "pass"
    assert_received {:request, _first}
    assert_received {:request, request}
    assert request.prompt == "Judge."
    assert request.schema == Judge.schema()
  end
end
