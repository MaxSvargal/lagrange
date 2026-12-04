defmodule Lagrange.Engine.SeamDispatchTest do
  @moduledoc "The pipeline seams are called through their behaviours' dispatch functions."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Lifecycle
  alias Lagrange.Engine.Observer
  alias Lagrange.Engine.ProfileSource
  alias Lagrange.Engine.PromptSource
  alias Lagrange.Engine.Restorable

  defmodule FullLifecycle do
    @behaviour Lagrange.Engine.Lifecycle
    def on_pause(_run_id, _opts), do: {:ok, [:sentinel]}
    def on_fork(_source, _successor, _opts), do: {:error, :sentinel}
    def paused_items(_run_id, _opts), do: {:ok, [:sentinel]}
    def resume_item(_item, _instruction, _opts), do: {:error, :sentinel}
    def pausable(_run_id, _target, _opts), do: {:error, :sentinel}
    def resumed_input(_input, _run, _decision), do: %{sentinel: true}
    def on_run_ended(_run, _opts), do: {:error, :sentinel}
    def on_decision_expired(_gate), do: :sentinel
    def queue_held_brief(_thread, _tenant), do: {:ok, :sentinel}
  end

  defmodule BareLifecycle do
    @behaviour Lagrange.Engine.Lifecycle
  end

  defmodule FullRestorable do
    @behaviour Lagrange.Engine.Restorable
    def applied(_run), do: ["sentinel"]
    def unwind(_run, _versions), do: {:error, "sentinel"}
    def failures(_run), do: "sentinel"
  end

  defmodule BareRestorable do
    @behaviour Lagrange.Engine.Restorable
  end

  defmodule FullPrompt do
    @behaviour Lagrange.Engine.PromptSource
    def declared(_role), do: ["sentinel"]
    def inputs(_role, _given), do: %{"sentinel" => 1}
    def measures(_run, _ash), do: %{"sentinel" => 1}
    def methods, do: ["sentinel"]
    def method_subjects, do: %{sentinel: 1}
    def partials, do: %{sentinel: 1}
    def preamble_assigns, do: %{sentinel: 1}
    def fields, do: ["sentinel"]
    def said(_input), do: "sentinel"
    def links(_text), do: [%{"url" => "sentinel"}]
  end

  defmodule BarePrompt do
    @behaviour Lagrange.Engine.PromptSource
  end

  defmodule FullProfile do
    @behaviour Lagrange.Engine.ProfileSource
    def max_turns, do: 7
    def tools, do: ["sentinel"]
    def effort(_subject), do: [effort: :sentinel]
  end

  defmodule BareProfile do
    @behaviour Lagrange.Engine.ProfileSource
  end

  defmodule FullObserver do
    @behaviour Lagrange.Engine.Observer
    def method_worker, do: __MODULE__
    def methods, do: [%{name: :sentinel}]
    def map_node, do: %{id: "sentinel"}
    def live_registries, do: [{:sentinel, :sentinel, :sentinel}]
    def live_states(_kind, _keys), do: %{"sentinel" => {nil, nil, false}}
  end

  defmodule BareObserver do
    @behaviour Lagrange.Engine.Observer
  end

  @tag subject: "Lagrange.Engine.Lifecycle/defined-callbacks-answer"
  test "a lifecycle that defines the callbacks answers its own" do
    s = FullLifecycle
    assert Lifecycle.on_pause(s, "r", []) == {:ok, [:sentinel]}
    assert Lifecycle.on_fork(s, "a", "b", []) == {:error, :sentinel}
    assert Lifecycle.paused_items(s, "r", []) == {:ok, [:sentinel]}
    assert Lifecycle.resume_item(s, :item, nil, []) == {:error, :sentinel}
    assert Lifecycle.pausable(s, "r", :t, []) == {:error, :sentinel}
    assert Lifecycle.resumed_input(s, %{}, %{}, %{}) == %{sentinel: true}
    assert Lifecycle.on_run_ended(s, %{}, []) == {:error, :sentinel}
    assert Lifecycle.on_decision_expired(s, %{}) == :sentinel
    assert Lifecycle.queue_held_brief(s, "t", "n") == {:ok, :sentinel}
  end

  @tag subject: "Lagrange.Engine.Lifecycle/missing-callbacks-default"
  test "a lifecycle that declares only the behaviour, or nil, answers the defaults" do
    for s <- [BareLifecycle, nil] do
      assert Lifecycle.on_pause(s, "r", []) == {:ok, []}
      assert Lifecycle.on_fork(s, "a", "b", []) == :ok
      assert Lifecycle.paused_items(s, "r", []) == {:ok, []}
      assert Lifecycle.resume_item(s, :item, nil, []) == {:ok, :item}
      assert Lifecycle.pausable(s, "r", :t, []) == :ok
      assert Lifecycle.resumed_input(s, %{a: 1}, %{}, %{}) == %{a: 1}
      assert Lifecycle.on_run_ended(s, %{}, []) == :ok
      assert Lifecycle.on_decision_expired(s, %{}) == :ok
      assert Lifecycle.queue_held_brief(s, "t", "n") == {:ok, :none}
    end
  end

  @tag subject: "Lagrange.Engine.Restorable"
  test "a restorable answers its own, or the defaults" do
    assert Restorable.applied(FullRestorable, %{}) == ["sentinel"]
    assert Restorable.unwind(FullRestorable, %{}, []) == {:error, "sentinel"}
    assert Restorable.failures(FullRestorable, %{}) == "sentinel"

    for s <- [BareRestorable, nil] do
      assert Restorable.applied(s, %{}) == []
      assert Restorable.unwind(s, %{}, []) == :ok
      assert Restorable.failures(s, %{}) == "(none recorded)"
    end
  end

  @tag subject: "Lagrange.Engine.PromptSource"
  test "a prompt source answers its own, or the defaults" do
    s = FullPrompt
    assert PromptSource.declared(s, :r) == ["sentinel"]
    assert PromptSource.inputs(s, :r, %{}) == %{"sentinel" => 1}
    assert PromptSource.measures(s, %{}, []) == %{"sentinel" => 1}
    assert PromptSource.methods(s) == ["sentinel"]
    assert PromptSource.method_subjects(s) == %{sentinel: 1}
    assert PromptSource.partials(s) == %{sentinel: 1}
    assert PromptSource.preamble_assigns(s) == %{sentinel: 1}
    assert PromptSource.fields(s) == ["sentinel"]
    assert PromptSource.said(s, %{}) == "sentinel"
    assert PromptSource.links(s, "") == [%{"url" => "sentinel"}]

    for s <- [BarePrompt, nil] do
      assert PromptSource.declared(s, :r) == []
      assert PromptSource.inputs(s, :r, %{}) == %{}
      assert PromptSource.measures(s, %{}, []) == %{}
      assert PromptSource.methods(s) == []
      assert PromptSource.method_subjects(s) == %{}
      assert PromptSource.partials(s) == %{}
      assert PromptSource.preamble_assigns(s) == %{}
      assert PromptSource.fields(s) == []
      assert PromptSource.said(s, %{}) == ""
      assert PromptSource.links(s, "") == []
    end
  end

  @tag subject: "Lagrange.Engine.ProfileSource"
  test "a profile source answers its own, or the defaults" do
    assert ProfileSource.max_turns(FullProfile) == 7
    assert ProfileSource.tools(FullProfile) == ["sentinel"]
    assert ProfileSource.effort(FullProfile, "x") == [effort: :sentinel]

    for s <- [BareProfile, nil] do
      assert ProfileSource.max_turns(s) == nil
      assert ProfileSource.tools(s) == :default
      assert ProfileSource.effort(s, "x") == []
    end
  end

  @tag subject: "Lagrange.Engine.Observer"
  test "an observer answers its own, or the defaults" do
    s = FullObserver
    assert Observer.method_worker(s) == FullObserver
    assert Observer.methods(s) == [%{name: :sentinel}]
    assert Observer.map_node(s) == %{id: "sentinel"}
    assert Observer.live_registries(s) == [{:sentinel, :sentinel, :sentinel}]
    assert Observer.live_states(s, :k, []) == %{"sentinel" => {nil, nil, false}}

    for s <- [BareObserver, nil] do
      assert Observer.method_worker(s) == nil
      assert Observer.methods(s) == []
      assert Observer.map_node(s) == %{}
      assert Observer.live_registries(s) == []
      assert Observer.live_states(s, :k, []) == %{}
    end
  end
end
