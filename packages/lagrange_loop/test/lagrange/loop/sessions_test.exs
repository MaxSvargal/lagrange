defmodule Lagrange.Loop.SessionsTest do
  # protects: coding-loop/FR-1884 the loop records each session it starts;
  # coding-loop/FR-1885 a session the usage limit stopped is resumed on its
  # id at the reset, after a marker in its log; coding-loop/FR-1886 resumes
  # are bounded by the setting, a finished session and a held account;
  # coding-loop/FR-1887 the health pass names waiting sessions and failed
  # resumes. Every agent CLI start goes through a fake runner.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, HealthPass, LimitHold, Sessions}

  @limit "You've hit your 5-hour limit · resets 11:10pm (Europe/Moscow)"
  @written ~U[2026-11-29 18:00:00Z]

  defp lane!(dir, id, lines, extra \\ %{}) do
    log = Path.join(dir, "#{id}.log")
    File.write!(log, Enum.join(lines, "\n") <> "\n")

    :ok =
      Sessions.add(
        Map.merge(
          %{
            "id" => id,
            "kind" => "lane",
            "account" => Path.join(dir, "acct"),
            "cwd" => dir,
            "model" => "opus",
            "flags" => ["--dangerously-skip-permissions"],
            "log" => log
          },
          extra
        )
      )

    log
  end

  defp seams(now, extra \\ []) do
    test = self()

    Keyword.merge(
      [
        now: now,
        mtime: fn _ -> @written end,
        offset: fn "Europe/Moscow" -> 10_800 end,
        margin: 120,
        resumes: 3,
        limit_wait: 60,
        runner: fn spec ->
          send(test, {:started, spec})
          :ok
        end
      ],
      extra
    )
  end

  defp append!(log, line), do: File.write!(log, line <> "\n", [:append])

  defp request(dir),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: dir,
      model: [model: "haiku"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

  defp refusal(id) do
    past = System.system_time(:second) - 60

    {:ok,
     %{
       session_id: id,
       text: "",
       note: nil,
       wall_ms: 1,
       halted: false,
       events: [
         %{
           "type" => "rate_limit_event",
           "rate_limit_info" => %{
             "status" => "rejected",
             "rateLimitType" => "five_hour",
             "resetsAt" => past
           }
         },
         %{"type" => "result", "is_error" => true, "result" => "You've hit your limit"}
       ]
     }}
  end

  defp turn_opts do
    [
      pool: Accounts.pool(nil, []),
      machine: nil,
      waiting: fn -> :ok end,
      limit_wait: 60,
      notify: fn _ -> :ok end
    ]
  end

  describe "coding-loop/FR-1884 the record" do
    @tag scenario: "coding-loop/FR-1884/S1"
    test "an added lane session is listed with its fields", %{dir: dir} do
      log = lane!(dir, "lane-1", ["started"])

      assert [line] = Sessions.lines()

      for part <- [
            "lane-1",
            "lane",
            Path.join(dir, "acct"),
            dir,
            "opus",
            "--dangerously-skip-permissions",
            log,
            "running",
            "resumes 0"
          ] do
        assert line =~ part
      end
    end

    @tag scenario: "coding-loop/FR-1884/S2"
    test "a refused slot turn is recorded as limited", %{dir: dir} do
      run = fn _request -> refusal("turn-1") end

      assert {:error, _} = Accounts.turn(request(dir), run, turn_opts())

      record = Sessions.get("turn-1")
      assert record["kind"] == "coder"
      assert record["account"] == LimitHold.account([])
      assert record["cwd"] == dir
      assert record["model"] == "haiku"
      assert record["state"] == "limited"
    end
  end

  describe "coding-loop/FR-1885 the resume" do
    @tag scenario: "coding-loop/FR-1885/S1"
    test "a lane resumes after its reset, not before", %{dir: dir} do
      log = lane!(dir, "lane-2", ["working", @limit])

      Sessions.pass(seams(~U[2026-11-29 20:11:00Z]))
      refute_received {:started, _}

      assert %{"state" => "waiting", "resume_at" => "2026-11-29T20:12:00Z"} =
               Sessions.get("lane-2")

      Sessions.pass(seams(~U[2026-11-29 20:13:00Z]))
      assert_received {:started, spec}
      refute_received {:started, _}

      assert spec.argv == [
               "claude",
               "-p",
               Sessions.continue_prompt(),
               "--resume",
               "lane-2",
               "--dangerously-skip-permissions",
               "--model",
               "opus"
             ]

      assert spec.cwd == dir
      assert spec.log == log

      assert [_, _, marker] = log |> File.read!() |> String.split("\n", trim: true)
      assert marker =~ "[lagrange-loop] resume 1 of 3 of session lane-2"
      assert %{"state" => "resumed", "resumes" => 1} = Sessions.get("lane-2")
    end

    @tag scenario: "coding-loop/FR-1885/S2"
    test "the old limit line is not read again after the marker", %{dir: dir} do
      log = lane!(dir, "lane-3", ["working", @limit])
      Sessions.pass(seams(~U[2026-11-29 20:13:00Z]))
      assert_received {:started, _}

      append!(log, "continuing the task")
      Sessions.pass(seams(~U[2026-11-29 23:00:00Z]))
      Sessions.pass(seams(~U[2026-11-30 02:00:00Z]))

      refute_received {:started, _}
      assert %{"state" => "resumed", "resumes" => 1} = Sessions.get("lane-3")
    end

    @tag scenario: "coding-loop/FR-1885/S3"
    test "a refused slot turn is called again on its session", %{dir: dir} do
      test = self()

      run = fn request ->
        send(test, {:ran, request.resume, request.prompt})

        if request.resume,
          do:
            {:ok,
             %{
               session_id: request.resume,
               text: "",
               note: nil,
               events: [],
               wall_ms: 1,
               halted: false
             }},
          else: refusal("turn-2")
      end

      assert {:ok, _} = Accounts.turn(request(dir), run, turn_opts())

      assert_received {:ran, nil, "p"}
      assert_received {:ran, "turn-2", prompt}
      assert prompt == Sessions.continue_prompt()
      assert %{"state" => "ended", "resumes" => 1} = Sessions.get("turn-2")
    end
  end

  describe "coding-loop/FR-1886 the bounds" do
    @tag scenario: "coding-loop/FR-1886/S1"
    test "the resume count stops at the setting", %{dir: dir} do
      log = lane!(dir, "lane-4", ["working", @limit])

      for _ <- 1..3 do
        Sessions.pass(seams(~U[2026-11-29 20:13:00Z], resumes: 2))
        append!(log, @limit)
      end

      assert_received {:started, _}
      assert_received {:started, _}
      refute_received {:started, _}
      assert %{"state" => "given_up", "resumes" => 2} = Sessions.get("lane-4")
    end

    @tag scenario: "coding-loop/FR-1886/S2"
    test "a finished session is never resumed", %{dir: dir} do
      lane!(dir, "lane-5", ["LGX-DONE abc123 change", @limit])

      Sessions.pass(seams(~U[2026-11-29 20:13:00Z]))

      refute_received {:started, _}
      assert %{"state" => "ended"} = Sessions.get("lane-5")
    end

    @tag scenario: "coding-loop/FR-1886/S3"
    test "a held account waits for its hold", %{dir: dir} do
      t0 = DateTime.truncate(DateTime.utc_now(), :second)

      LimitHold.place(
        Path.join(dir, "acct"),
        DateTime.add(t0, 3600),
        "rate_limit refused",
        "test"
      )

      lane!(dir, "lane-6", ["You've hit your 5-hour limit"])
      mtime = fn _ -> DateTime.add(t0, -7200) end

      Sessions.pass(seams(DateTime.add(t0, 1800), mtime: mtime))
      refute_received {:started, _}
      due = DateTime.to_iso8601(DateTime.add(t0, 3720))
      assert %{"state" => "waiting", "resume_at" => ^due} = Sessions.get("lane-6")

      Sessions.pass(seams(DateTime.add(t0, 3780), mtime: mtime))
      assert_received {:started, _}
    end

    @tag scenario: "coding-loop/FR-1886/S3"
    test "a limit on one account never pauses a session another account has room for", %{
      dir: dir
    } do
      t0 = DateTime.truncate(DateTime.utc_now(), :second)
      held = Path.join(dir, "acct")
      free = Path.join(dir, "free")
      LimitHold.place(held, DateTime.add(t0, 86_400), "quota refused", "test")
      lane!(dir, "lane-9", ["You've hit your weekly limit"])
      accounts = [%{dir: held, user: nil}, %{dir: free, user: nil}]

      Sessions.pass(seams(t0, mtime: fn _ -> t0 end, accounts: accounts))

      assert_received {:started, spec}
      assert spec.account == free
      assert %{"state" => "resumed", "account" => ^free} = Sessions.get("lane-9")
    end

    @tag scenario: "coding-loop/FR-1886/S3"
    test "a limited slot turn stops waiting on its reset while another account has room", %{
      dir: dir
    } do
      run = fn _request -> refusal("turn-9") end
      assert {:error, _} = Accounts.turn(request(dir), run, turn_opts())
      assert %{"state" => "limited"} = Sessions.get("turn-9")

      Sessions.pass(accounts: [%{dir: LimitHold.account([]), user: nil}])
      assert %{"state" => "limited"} = Sessions.get("turn-9")

      Sessions.pass(accounts: [%{dir: Path.join(dir, "free"), user: nil}])
      assert %{"state" => "moved"} = Sessions.get("turn-9")
      assert Sessions.findings() |> Enum.filter(&(&1.key =~ "turn-9")) == []
    end
  end

  describe "coding-loop/FR-1887 the alerts" do
    setup %{dir: dir} do
      {:ok, root: repo!(dir, %{})}
    end

    defp health(ctx, now, extra \\ []) do
      HealthPass.run(ctx.root,
        log: Path.join(ctx.dir, "no-decisions.tsv"),
        units: nil,
        now: now,
        config: [],
        sessions: seams(now, extra)
      )
    end

    @tag scenario: "coding-loop/FR-1887/S1"
    test "a waiting session is one alert until it resumes", ctx do
      lane!(ctx.dir, "lane-7", ["working", @limit])

      first = health(ctx, ~U[2026-11-29 20:11:00Z])
      assert "alert:session:waiting:lane-7" in first.opened
      finding = Enum.find(first.findings, &(&1.key == "session:waiting:lane-7"))
      assert finding.cause =~ Path.join(ctx.dir, "acct")
      assert finding.cause =~ "2026-11-29T20:12:00Z"

      second = health(ctx, ~U[2026-11-29 20:13:00Z])
      assert_received {:started, _}
      assert "alert:session:waiting:lane-7" in second.resolved
    end

    @tag scenario: "coding-loop/FR-1887/S2"
    test "a failed resume is an alert", ctx do
      lane!(ctx.dir, "lane-8", ["working", @limit])

      pass =
        health(ctx, ~U[2026-11-29 20:13:00Z],
          runner: fn _ -> {:error, "sudo: a password is required"} end
        )

      assert %{"state" => "resume_failed"} = Sessions.get("lane-8")
      assert "alert:session:failed:lane-8" in pass.opened
      finding = Enum.find(pass.findings, &(&1.key == "session:failed:lane-8"))
      assert finding.cause =~ "sudo: a password is required"
    end
  end
end
