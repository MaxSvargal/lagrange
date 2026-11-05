if Mix.env() == :test do
  defmodule Lagrange.Engine.Port.Conformance do
    @moduledoc """
    The suite every Agent Runs adapter is held to (007 T028, T030, T031).

        defmodule MyAdapterConformanceTest do
          # Sync: the adapter under test keeps node-wide state
          use MyApp.DataCase, async: false
          use Lagrange.Engine.Port.Conformance,
            adapter: MyAdapter,
            driver: MyDriver,
            dispatcher: MyApp.AgentRunsDispatcher
        end

    Modelled on `ExSandbox.Conformance`, which is the shipped precedent in this
    repository for *one contract, several implementations* -- including its
    central rule:

    > If a mechanism needs the suite edited to pass, that is evidence the
    > **contract** leaked an implementation assumption. Fix the contract, not the
    > test.

    ## There are no exclusions, and one legitimate non-run

    No skip flag, no adapter allowlist. What there is, borrowed from
    `ExSandbox.Conformance`'s third outcome, is **unimplemented** -- and the
    distinction that makes it not an exclusion is that the *adapter* declares it,
    at run time, by refusing with `{:error, {:unimplemented, operation}}`. The
    suite cannot be asked to skip a check and a consumer cannot request one.

    | Suite observes | Verdict |
    |---|---|
    | The obligation holds | ✅ |
    | The obligation is broken | ❌ |
    | The adapter refuses the operation by name | ⚠️ unimplemented -- reported, and pinned elsewhere |

    ⚠️ The third row is only safe because it is pinned: `Port.Live` reports
    exactly one operation unimplemented today (`supply_decision`, whose
    `Gate` is Phase 5), and `Lagrange.Engine.Port.UnimplementedTest` asserts
    that set exactly. The day Phase 5 lands, that pin fails and this check stops
    being reported and starts being run. Without the pin, "unimplemented" would
    be a place for obligations to go and quietly stay.

    ## What the checks are

    The seven from `contracts/agent-runs-port.md` § *Conformance*, plus T030's
    numbering property and `028` Phase 2's transcript kinds. Check 4 is the one
    that can report unimplemented.

    ⚠️ Check 9 is here rather than in a unit test because the transcript kinds are a
    **contract change**, and a kind is only in the contract once a subscriber can
    receive it. Constructing a `:model_output` row proves the attribute's
    constraint accepts the atom; it proves nothing about the four pieces between
    the write and a reader, each of which can reject an unknown kind on its own.
    """
    @moduledoc tier: :internal

    defmacro __using__(opts) do
      quote bind_quoted: [opts: opts] do
        @adapter Keyword.fetch!(opts, :adapter)
        @driver Keyword.fetch!(opts, :driver)
        @dispatcher Keyword.fetch!(opts, :dispatcher)

        alias Lagrange.Engine.Port.AgentRuns
        alias Lagrange.Engine.Port.EventView
        alias Lagrange.Engine.Port.RunView

        import Lagrange.Engine.Port.Conformance.Helpers

        setup do
          @dispatcher.choose(@adapter)

          context = @driver.setup_conformance()
          assert @dispatcher.current() == @adapter
          {:ok, context}
        end

        describe "check 1: the history/live join (#{inspect(opts[:adapter])})" do
          test "history arrives before live events, with no gap and no duplicate", ctx do
            {:ok, run} = AgentRuns.start_run(ctx.thread_id, "join", scope: ctx.scope)
            a = admitted_seq(run.id, ctx.scope)

            assert {:ok, a + 1} == @driver.emit(run.id, :stage_started, %{"n" => 1}, [])
            assert {:ok, a + 2} == @driver.emit(run.id, :plan, %{"n" => 2}, [])

            {:ok, subscription, history} = AgentRuns.subscribe(run.id, scope: ctx.scope)
            assert Enum.map(history, & &1.seq) == Enum.to_list(1..(a + 2))

            assert {:ok, a + 3} == @driver.emit(run.id, :self_check, %{"n" => 3}, [])

            # The duplicate research R5 measured in the dependency, produced on
            # purpose: an event delivered live and again in a replay.
            :ok = @driver.replay(run.id, a + 2)

            {_subscription, live} = drain(subscription)

            assert Enum.map(live, & &1.seq) == [a + 3],
                   "the replayed event 2 was delivered a second time"

            assert contiguous_from_one?(history ++ live)
          end

          test "an event arriving before an earlier one is held, not dropped", ctx do
            {:ok, run} = AgentRuns.start_run(ctx.thread_id, "out of order", scope: ctx.scope)
            {:ok, subscription, admitted} = AgentRuns.subscribe(run.id, scope: ctx.scope)
            a = length(admitted)

            # 1 is recorded but not delivered; 2 is delivered. The subscriber must
            # not see 2 yet -- and must not lose 1 when it arrives afterwards.
            assert {:ok, a + 1} ==
                     @driver.emit(run.id, :stage_started, %{"n" => 1}, deliver: false)

            assert {:ok, a + 2} == @driver.emit(run.id, :plan, %{"n" => 2}, [])

            {subscription, early} = drain(subscription)
            assert early == [], "event 2 was released while event 1 was still missing"

            :ok = @driver.replay(run.id, a + 1)
            {_subscription, released} = drain(subscription)

            assert Enum.map(released, & &1.seq) == [a + 1, a + 2],
                   "the held event was not released in order once the gap filled"
          end
        end

        describe "check 2: exactly one terminal event (#{inspect(opts[:adapter])})" do
          test "a run that ends emits one, and a second attempt to end it is refused", ctx do
            {:ok, run} = AgentRuns.start_run(ctx.thread_id, "terminal", scope: ctx.scope)
            {:ok, subscription, _history} = AgentRuns.subscribe(run.id, scope: ctx.scope)

            :ok = @driver.terminate(run.id, :execution_failed)
            {_subscription, live} = drain(subscription)

            assert [%EventView{kind: :terminal}] = Enum.filter(live, &(&1.kind == :terminal))

            # The second ending. Refused rather than appended, and the refusal is
            # the database's partial unique index on the live side -- see
            # `Lagrange.Engine.RunEvent`.
            assert {:error, _reason} = AgentRuns.cancel_run(run.id, scope: ctx.scope)

            {:ok, [history]} = AgentRuns.thread_history(ctx.thread_id, scope: ctx.scope)
            assert Enum.count(history.events, &(&1.kind == :terminal)) == 1
          end
        end

        describe "check 3: a cancelled run emits terminal and then nothing (#{inspect(opts[:adapter])})" do
          test "cancellation is announced, and the run stops being cancellable", ctx do
            {:ok, run} = AgentRuns.start_run(ctx.thread_id, "cancel", scope: ctx.scope)
            {:ok, subscription, _history} = AgentRuns.subscribe(run.id, scope: ctx.scope)

            {:ok, cancelled} = AgentRuns.cancel_run(run.id, scope: ctx.scope)
            assert cancelled.state == :cancelled
            assert RunView.terminal?(cancelled)

            {subscription, live} = drain(subscription)
            assert [%EventView{kind: :terminal}] = live

            assert {:error, _reason} = AgentRuns.cancel_run(run.id, scope: ctx.scope)
            {_subscription, after_cancel} = drain(subscription)
            assert after_cancel == [], "a cancelled run emitted after its terminal event"
          end
        end

        describe "check 4: a decision to an expired gate (#{inspect(opts[:adapter])})" do
          test "is refused distinguishably from one to an open gate", ctx do
            {:ok, run} = AgentRuns.start_run(ctx.thread_id, "gate", scope: ctx.scope)

            case AgentRuns.supply_decision(run.id, %{"choice" => "a"}, scope: ctx.scope) do
              {:error, {:unimplemented, :supply_decision}} ->
                # ⚠️ Reported, not passed. See the moduledoc: this outcome is only
                # legitimate because `Lagrange.Engine.Port.UnimplementedTest` asserts
                # the exact set of operations allowed to produce it, so it cannot
                # become a quiet resting place for an obligation.
                :unimplemented

              _answered ->
                :ok = open_gate(@driver, run.id, %{"choose" => ["a", "b"]})

                assert {:ok, _view} =
                         AgentRuns.supply_decision(run.id, %{"choice" => "a"}, scope: ctx.scope)

                # ⚠️ The first run is released before a second is started, and the
                # suite has to do it: deciding resumed that run, and `FR-070`
                # allows one executing run per thread. The fake enforces that too
                # -- it did not until this check found the gap, and a fake
                # permitting what the platform refuses is the contract's warning
                # about fakes one step removed.
                {:ok, _cancelled} = AgentRuns.cancel_run(run.id, scope: ctx.scope)

                {:ok, other} = AgentRuns.start_run(ctx.thread_id, "expired", scope: ctx.scope)
                :ok = open_gate(@driver, other.id, %{"choose" => ["a"]})
                :ok = expire_gate(@driver, other.id)

                assert {:error, reason} =
                         AgentRuns.supply_decision(other.id, %{"choice" => "a"}, scope: ctx.scope)

                # ⚠️ The shape is the obligation, not merely that it failed.
                # `FR-056` asks for a refusal that **names the state found**; a
                # bare `{:error, _}` satisfies a weaker reading of the contract
                # while telling a person nothing about what to do next, and it
                # would pass against an adapter that refused every decision.
                assert {:gate_not_open, _id, :expired} = reason
            end
          end
        end

        describe "check 5: a run survives a disconnect and reconnect (#{inspect(opts[:adapter])})" do
          test "the reconnect delivers what was missed and nothing that was not", ctx do
            {:ok, run} = AgentRuns.start_run(ctx.thread_id, "reconnect", scope: ctx.scope)
            {:ok, subscription, admitted} = AgentRuns.subscribe(run.id, scope: ctx.scope)
            a = length(admitted)

            assert {:ok, a + 1} == @driver.emit(run.id, :stage_started, %{}, [])
            {subscription, seen} = drain(subscription)
            assert Enum.map(seen, & &1.seq) == [a + 1]

            :ok = AgentRuns.unsubscribe(subscription)
            assert {:ok, a + 2} == @driver.emit(run.id, :plan, %{}, [])
            flush()

            {:ok, _subscription, history} =
              AgentRuns.subscribe(run.id, scope: ctx.scope, after_seq: subscription.last_seq)

            assert Enum.map(history, & &1.seq) == [a + 2],
                   "the reconnect re-delivered what the subscriber already had, or lost what it missed"
          end
        end

        describe "check 6: deleting a thread cancels its in-progress run (#{inspect(opts[:adapter])})" do
          test "the run is cancelled and says so", ctx do
            {:ok, run} = AgentRuns.start_run(ctx.thread_id, "delete", scope: ctx.scope)

            {:ok, %{cancelled: cancelled}} =
              AgentRuns.delete_thread(ctx.thread_id, scope: ctx.scope)

            assert [%RunView{id: id, state: :cancelled}] = cancelled
            assert id == run.id
          end
        end

        describe "check 7: one run's subscriber receives nothing of another's (#{inspect(opts[:adapter])})" do
          test "including across a reconnect while the other run is emitting", ctx do
            {:ok, a} = AgentRuns.start_run(ctx.thread_id, "run a", scope: ctx.scope)
            {:ok, b} = AgentRuns.start_run(ctx.thread_id, "run b", scope: ctx.scope)

            {:ok, subscription, admitted} = AgentRuns.subscribe(a.id, scope: ctx.scope)
            assert Enum.all?(admitted, &(&1.run_id == a.id))
            n = length(admitted)

            {:ok, _} = @driver.emit(b.id, :plan, %{"run" => "b"}, [])
            assert {:ok, n + 1} == @driver.emit(a.id, :plan, %{"run" => "a"}, [])

            {subscription, seen} = drain(subscription)
            assert Enum.map(seen, & &1.run_id) == [a.id]

            # ⚠️ The other run emits **during** the disconnect and the reconnect.
            # Research R4 measured the dependency delivering exactly this to a
            # reconnecting subscriber, and a reconnect test against a quiet system
            # passes despite it -- which is why the concurrent emitter is part of
            # the check rather than part of its setup.
            :ok = AgentRuns.unsubscribe(subscription)
            {:ok, _} = @driver.emit(b.id, :self_check, %{"run" => "b"}, [])

            {:ok, reconnected, history} =
              AgentRuns.subscribe(a.id, scope: ctx.scope, after_seq: subscription.last_seq)

            {:ok, _} = @driver.emit(b.id, :stage_finished, %{"run" => "b"}, [])
            assert {:ok, n + 2} == @driver.emit(a.id, :stage_finished, %{"run" => "a"}, [])

            {_reconnected, live} = drain(reconnected)

            for event <- history ++ live do
              assert event.run_id == a.id,
                     "a subscriber to run #{a.id} received an event of run #{event.run_id}"
            end

            assert Enum.map(live, & &1.seq) == [n + 2]
          end
        end

        describe "check 8 (T030): seq is contiguous from 1 (#{inspect(opts[:adapter])})" do
          test "a run's whole history numbers 1..n with no repeats", ctx do
            {:ok, run} = AgentRuns.start_run(ctx.thread_id, "numbering", scope: ctx.scope)

            for kind <- [:stage_started, :plan, :self_check, :stage_finished] do
              {:ok, _seq} = @driver.emit(run.id, kind, %{}, [])
            end

            :ok = @driver.terminate(run.id, :execution_failed)

            {:ok, [history]} = AgentRuns.thread_history(ctx.thread_id, scope: ctx.scope)
            seqs = Enum.map(history.events, & &1.seq)

            assert seqs == Enum.to_list(1..length(seqs)),
                   "history was #{inspect(seqs)}; a gap or a repeat is a lost or doubled event"
          end
        end

        describe "check 9 (028 T-contract): the transcript kinds (#{inspect(opts[:adapter])})" do
          # ⚠️ Here rather than in a unit test on `Lagrange.Engine.RunEvent`, and the
          # difference is the whole point of the transcript kinds being raised as
          # a contract change.
          test "model prose and a tool invocation reach a subscriber", ctx do
            {:ok, run} = AgentRuns.start_run(ctx.thread_id, "transcript", scope: ctx.scope)
            a = admitted_seq(run.id, ctx.scope)

            {:ok, s1} =
              @driver.emit(
                run.id,
                :model_output,
                %{"text" => "I will start by reading the file."},
                []
              )

            {:ok, s2} =
              @driver.emit(
                run.id,
                :tool_call,
                %{
                  "tool_use_id" => "toolu_01",
                  "name" => "Read",
                  "input" => %{"path" => "index.html"},
                  "status" => "invoked"
                },
                []
              )

            assert {s1, s2} == {a + 1, a + 2}

            {:ok, subscription, history} = AgentRuns.subscribe(run.id, scope: ctx.scope)
            emitted = Enum.drop(history, a)
            assert Enum.map(emitted, & &1.kind) == [:model_output, :tool_call]

            [prose, call] = emitted

            assert prose.payload["text"] == "I will start by reading the file.",
                   "the prose arrived as a kind the subscriber accepted but with no text"

            assert call.payload["tool_use_id"] == "toolu_01"
            assert call.payload["name"] == "Read"
            assert call.payload["input"] == %{"path" => "index.html"}

            # And live, not only in history: the two halves of the stream are
            # separate code paths and only one of them was just checked.
            {:ok, s3} =
              @driver.emit(
                run.id,
                :tool_call,
                %{
                  "tool_use_id" => "toolu_01",
                  "name" => "Read",
                  "status" => "ok",
                  "result" => ""
                },
                []
              )

            {_subscription, live} = drain(subscription)
            assert s3 == a + 3
            assert [%EventView{kind: :tool_call, seq: ^s3}] = live
          end

          test "a failed call and a successful empty one do not arrive as the same row", ctx do
            {:ok, run} = AgentRuns.start_run(ctx.thread_id, "tool outcomes", scope: ctx.scope)
            a = admitted_seq(run.id, ctx.scope)

            # ⚠️ Both results are empty. That is the case this check is about,
            # and the case a payload that reported outcome through the presence of
            # a result would get wrong -- the discriminator problem one
            # level down, where a run that produced nothing reported its error
            # flag as `false`.
            {:ok, _} =
              @driver.emit(
                run.id,
                :tool_call,
                %{"tool_use_id" => "a", "name" => "Grep", "status" => "ok", "result" => ""},
                []
              )

            {:ok, _} =
              @driver.emit(
                run.id,
                :tool_call,
                %{"tool_use_id" => "b", "name" => "Grep", "status" => "error", "result" => ""},
                []
              )

            {:ok, _subscription, history} = AgentRuns.subscribe(run.id, scope: ctx.scope)

            assert [succeeded, failed] = Enum.drop(history, a)
            assert succeeded.payload["result"] == failed.payload["result"]

            assert succeeded.payload["status"] == "ok"
            assert failed.payload["status"] == "error"

            refute succeeded.payload["status"] == failed.payload["status"],
                   "a tool call that failed is indistinguishable from one that " <>
                     "succeeded and returned nothing"
          end
        end
      end
    end
  end
end
