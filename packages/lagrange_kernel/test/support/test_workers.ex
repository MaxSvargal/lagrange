defmodule Lagrange.Platform.TestSupport.NoteWriter do
  @moduledoc """
  A worker that writes one note into whatever tenant its args name.

  Deliberately trivial: the point of the US2 tests is *which* tenant the write
  lands in, so the work itself must be the smallest thing that leaves a trace.
  """
  use Lagrange.Tenancy.Workers.TenantWorker, queue: :tenant_work, max_attempts: 3

  @impl true
  def perform_scoped(%Oban.Job{args: args}, scope) do
    case Lagrange.Platform.TestSupport.Notes.create_note(args["body"], scope: scope) do
      {:ok, note} -> {:ok, note.id}
      {:error, reason} -> {:error, reason}
    end
  end
end

defmodule Lagrange.Platform.TestSupport.FlakyNoteWriter do
  @moduledoc """
  Fails on its first attempt, succeeds on the retry.

  Used to prove a retry **rebuilds** scope from args rather than inheriting
  anything from the attempt that failed.
  """
  use Lagrange.Tenancy.Workers.TenantWorker, queue: :tenant_work, max_attempts: 3

  @impl true
  def perform_scoped(%Oban.Job{args: args, attempt: attempt}, scope) do
    # Record the tenant this attempt resolved to, so the test can assert every
    # attempt independently resolved the right one.
    send(
      :erlang.list_to_pid(String.to_charlist(args["reply_to"])),
      {:attempt, attempt, Lagrange.Scope.tenant_id(scope)}
    )

    if attempt < 2 do
      {:error, :deliberate_failure}
    else
      Lagrange.Platform.TestSupport.Notes.create_note(args["body"], scope: scope)
      :ok
    end
  end
end

defmodule Lagrange.Platform.TestSupport.SystemNoteWriter do
  @moduledoc "A `mode: :system` worker that writes one note into the tenant its args name."
  use Lagrange.Tenancy.Workers.TenantWorker, queue: :tenant_work, mode: :system

  @impl true
  def perform_scoped(%Oban.Job{args: args}, opts) do
    case Lagrange.Platform.TestSupport.Notes.create_note(args["body"], opts) do
      {:ok, note} -> {:ok, note.id}
      {:error, reason} -> {:error, reason}
    end
  end
end

defmodule Lagrange.Platform.TestSupport.NoteReader do
  @moduledoc "A worker that reads the notes of the tenant its args name and returns their bodies (`platform/FR-249`)."
  use Lagrange.Tenancy.Workers.TenantWorker, queue: :tenant_work

  @impl true
  def perform_scoped(%Oban.Job{}, scope) do
    with {:ok, notes} <- Lagrange.Platform.TestSupport.Notes.list_notes(scope: scope),
         do: {:ok, notes |> Enum.map(& &1.body) |> Enum.sort()}
  end
end
