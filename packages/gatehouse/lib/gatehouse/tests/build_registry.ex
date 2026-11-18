defmodule Gatehouse.Tests.BuildRegistry do
  @moduledoc """
  The builds a push gate's writers still owe its suite lanes, one registry
  per VM (`testing/FR-1124`, design D10b of `spend-the-prepush-on-what-changed`).

  The gate opens it before any writer or the suites step starts, listing
  each writer that reports per package with the projects it will build, so
  a lane never misses a writer that has not started yet. A writer marks
  each project `:done` or `:failed` as it finishes it, and a project it
  skips on its hash `:done` at once; when its step ends (`ended/2`), every
  project it still holds is marked by the step's status. A lane directory
  is ready when every listed writer has marked its project and that
  project's in-repo path dependencies `:done`; a directory whose graph
  cannot be read waits for every listed project. With no registry open,
  and for a directory outside the registry's root, nothing waits.
  """
  @moduledoc tier: :internal

  use GenServer

  @name __MODULE__
  # A step that ends with one of these leaves the builds it wrote usable.
  @green [:ok, :warned, :earlier, :cached, :unaffected, :skipped]

  @typedoc "`%{writer step name => [project path relative to the root]}`."
  @type writers :: %{String.t() => [Path.t()]}

  @doc "Runs `fun` with the registry open over `writers` for the tree at `root`, closing it after."
  @spec with_open(Path.t(), writers(), (-> result)) :: result when result: term()
  def with_open(root, writers, fun) do
    {:ok, pid} = GenServer.start(__MODULE__, {Path.expand(root), writers}, name: @name)

    try do
      fun.()
    after
      GenServer.stop(pid)
    end
  end

  @doc "Marks `project` of `writer` `:done` or `:failed`; a no-op with no registry open."
  @spec mark(String.t(), Path.t(), :done | :failed) :: :ok
  def mark(writer, project, mark) when mark in [:done, :failed],
    do: cast({:mark, writer, [project], mark})

  @doc "Marks every project `writer` still holds `:done` or `:failed`."
  @spec finish(String.t(), :done | :failed) :: :ok
  def finish(writer, mark) when mark in [:done, :failed], do: cast({:mark, writer, :held, mark})

  @doc """
  Marks the projects a gate step still holds as it ends with `status`: done
  on a green end, failed otherwise. A step the registry does not list is left out.
  """
  @spec ended(String.t(), atom()) :: :ok
  def ended(step, status), do: finish(step, if(status in @green, do: :done, else: :failed))

  @doc "Whether a registry is open in this VM."
  @spec open?() :: boolean()
  def open?, do: Process.whereis(@name) != nil

  @doc """
  Marks `:done` every project of a listed writer that is not among a gate
  run's `steps`: nothing writes it in this run, so no lane waits for it.
  """
  @spec only([String.t()]) :: :ok
  def only(steps), do: cast({:only, steps})

  @doc """
  Waits until the lane directory `dir` (absolute) is ready: `:ok`, or
  `{:failed, [{writer, project}]}` naming each failed build it reads.
  """
  @spec await(Path.t()) :: :ok | {:failed, [{String.t(), Path.t()}]}
  def await(dir) do
    case Process.whereis(@name) do
      nil -> :ok
      pid -> call(pid, {:await, Path.expand(dir)})
    end
  end

  # A registry closed while a lane waits ends the run's writers too.
  defp call(pid, request) do
    GenServer.call(pid, request, :infinity)
  catch
    :exit, _closed -> :ok
  end

  defp cast(request) do
    case Process.whereis(@name) do
      nil -> :ok
      pid -> GenServer.cast(pid, request)
    end
  end

  @impl true
  def init({root, writers}) do
    marks =
      for {writer, projects} <- writers,
          project <- projects,
          into: %{},
          do: {{writer, project}, :pending}

    {:ok, %{root: root, marks: marks, waiting: []}}
  end

  @impl true
  def handle_cast({:only, steps}, state) do
    marks =
      Map.new(state.marks, fn {{writer, _project} = key, now} ->
        {key, if(writer in steps, do: now, else: :done)}
      end)

    {:noreply, answer(%{state | marks: marks})}
  end

  def handle_cast({:mark, writer, projects, mark}, state) do
    marks =
      Map.new(state.marks, fn {{owner, project} = key, now} ->
        {key, if(owner == writer and marks?(projects, project, now), do: mark, else: now)}
      end)

    {:noreply, answer(%{state | marks: marks})}
  end

  @impl true
  def handle_call({:await, dir}, from, state) do
    {:noreply, answer(%{state | waiting: [{from, needed(state, dir)} | state.waiting]})}
  end

  # `:held` marks what is still pending; a list marks its projects.
  defp marks?(:held, _project, now), do: now == :pending
  defp marks?(projects, project, _now), do: project in projects

  # Answers each waiter whose marks are all in, keeping the others.
  defp answer(state) do
    {answered, waiting} =
      state.waiting
      |> Enum.map(fn {from, keys} -> {from, keys, verdict(state.marks, keys)} end)
      |> Enum.split_with(fn {_from, _keys, verdict} -> verdict != :pending end)

    for {from, _keys, verdict} <- answered, do: GenServer.reply(from, verdict)
    %{state | waiting: for({from, keys, _} <- waiting, do: {from, keys})}
  end

  defp verdict(marks, keys) do
    found = Map.take(marks, keys)
    failed = for {key, :failed} <- found, do: key

    cond do
      Enum.any?(found, fn {_key, mark} -> mark == :pending end) -> :pending
      failed != [] -> {:failed, Enum.sort(failed)}
      true -> :ok
    end
  end

  # The marks `dir` reads: its project's and its path dependencies' for each
  # writer, every mark when its graph cannot be read, none outside the root.
  defp needed(state, dir) do
    case Path.relative_to(dir, state.root) do
      ^dir ->
        []

      project ->
        case Gatehouse.ProjectKey.path_deps(state.root, project) do
          {:ok, deps} ->
            for {_writer, p} = key <- Map.keys(state.marks), p in [project | deps], do: key

          :error ->
            Map.keys(state.marks)
        end
    end
  end
end
