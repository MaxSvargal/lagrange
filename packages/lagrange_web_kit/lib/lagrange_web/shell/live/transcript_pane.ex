defmodule LagrangeWeb.Shell.Live.TranscriptPane do
  @moduledoc """
  The transcript's slice (ADR 0005): the
  selected conversation's run, its subscription, and everything the socket
  holds about it. Owns the `transcript_` assigns and the
  `:transcript_turns` stream.

  `LagrangeWeb.Shell.Transcript` draws what this folds and is pure: the
  fold (`fold/7`), the row ids and the components live there, and every
  function that takes a socket is here.

  ## What the shell still calls

  Starting a run, changing conversation and posting a platform sentence all
  happen in the product's `Live.StudioLive` and in the other slices, so `track/2`,
  `retrack/1`, `prompt/2`, `note/4`, `revisions/2` and `directives/1` are the
  API rather than internals. The run is followed through
  `LagrangeWeb.Shell.Live.RunFeed`: the shell's `handle_feed/2` hands each delivery to
  `feed/2`.

  ⚠️ `open_transcript_file` is the shell's event (it changes the view); the
  shell reads this fold through `recorded_file/2`.
  """
  @moduledoc tier: :public
  import Phoenix.Component, only: [assign: 3]

  alias Lagrange.Engine.Port.AgentRuns
  alias LagrangeWeb.Shell.Live.RunFeed
  alias LagrangeWeb.Shell.Plan
  alias LagrangeWeb.Shell.Transcript
  alias LagrangeWeb.Shell.Transcript.Presenter
  alias LagrangeWeb.Shell.Live.TranscriptPane.Attachments
  alias LagrangeWeb.Shell.Live.TranscriptPane.Feed
  alias LagrangeWeb.Shell.Live.TranscriptPane.Host
  alias LagrangeWeb.Shell.Live.TranscriptPane.TurnBody

  require Logger
  require Phoenix.LiveView

  @doc "Establishes this module's assigns. Call once, from `mount/3`."
  @spec init(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def init(socket) do
    socket
    |> assign(:transcript_thread, :none)
    |> assign(:transcript_feed, Feed.new())
    |> assign(:transcript_notes, [])
    |> assign(:transcript_sending, nil)
    |> assign(:transcript_prompt, nil)
    # The conversation's EARLIER runs, each `%{run:, events:, unread?:}`, oldest
    # first. Read once per subscribe and never streamed: a run that ended says
    # nothing more, so only the latest run is subscribed to. Runs older than
    # `@recent` come `unread?`; `load_earlier_runs` reads them `@page` at a time.
    |> assign(:transcript_history, [])
    # The tracked conversation's revisions, read from their rows rather than
    # remembered, so unlike a note they survive a reconnect.
    |> assign(:transcript_revisions, [])
    # The terminal outcomes THIS connection watched arrive, keyed by revision
    # id. Empty on every fresh mount, which is why it cannot become a second
    # story about what happened -- see `revisions/2`.
    |> assign(:transcript_revision_outcomes, %{})
    # The sentences a person sent to the run that is working, and what became of
    # each. Rows and not notes: a steer outlives the connection that sent it,
    # and its fate changes after it is written.
    |> assign(:transcript_directives, [])
    # The messages the revisions and steers above came from, keyed by id: the
    # fate each sentence is drawn with, and where it went.
    |> assign(:transcript_messages, %{})
    |> assign(:transcript_sends, [])
    # What was drawn, keyed the way the stream is. `sync_turns/1` compares
    # against it; nothing else reads it.
    |> assign(:transcript_drawn, %{})
    # The disclosures THIS reader has opened, held by the dom id of the
    # collapsible root that carries each one.
    #
    # ⚠️ Display state only: it reaches no resource, no address and no other
    # reader, and it dies with this process (see `disclose/2`).
    # The gallery template the conversation started from.
    |> assign(:transcript_template, nil)
    # A stream cannot be asked whether it is empty, and `FR-029`'s "nothing yet"
    # is a state this surface must be able to say. So it is computed where the
    # turns are.
    |> assign(:transcript_empty?, true)
    # The plan, pinned above the feed rather than drawn
    # in it. Computed where the turns are and for the same reason: the live
    # path and the reload path must produce one reading of one event list.
    |> assign(:transcript_plan, nil)
    # The stage now running said what it would be doing
    # while it ran; this is that, folded from the same list for the same
    # reason. `nil` is a state and not an absence -- see `waiting_lines/1`.
    |> assign(:transcript_waiting, nil)
    # The run the composer's trailing control can stop.
    # Computed where the turns are, for the third time and the same reason.
    |> assign(:transcript_run_id, nil)
    |> assign(:transcript_running?, false)
    # What the turns above were folded
    # from and the fold itself, so a delivery folds only its tail. `nil` until
    # the first fold; `sync_turns/2` owns it.
    |> assign(:transcript_fold, nil)
    # The conversation `track/2` is reading off this process, until the read
    # lands. A transcript still being read is not one with nothing in it.
    |> assign(:transcript_reading, nil)
    |> Phoenix.LiveView.stream(:transcript_turns, [], dom_id: &Presenter.dom_id/1)
    |> Phoenix.LiveView.attach_hook(:transcript_pane, :handle_async, &landed/3)
  end

  @read :transcript_read
  @recent 3
  @peeked_turns 50
  @page 5

  @doc "`load_earlier_runs`: the next page of earlier runs' events (`agents/FR-431/S5`)."
  def handle_event("load_earlier_runs", _params, socket), do: {:noreply, load_earlier(socket)}

  defp load_earlier(socket) do
    history = socket.assigns.transcript_history
    ids = history |> Enum.filter(& &1.unread?) |> Enum.take(-@page) |> Enum.map(& &1.run.id)

    with [_ | _] <- ids,
         {:ok, read} <- thread_history(socket, socket.assigns.transcript_thread, only: ids) do
      read = Map.new(read, &{&1.run.id, &1})

      socket
      |> assign(:transcript_history, Enum.map(history, &Map.get(read, &1.run.id, &1)))
      |> sync_turns()
    else
      _none -> socket
    end
  end

  # Run events reach `event/2` through the shell, which offers them to this
  # slice and to the canvas in an order it owns. Nothing arrives here.
  def handle_info(_message, _socket), do: :skip

  @doc """
  Points the transcript at exactly this conversation, restarting the
  subscription when it has changed.

  A no-op when the conversation is the one already tracked, so a rename or a
  broadcast-driven refetch does not restart the stream.

  On a connected socket the conversation is read off the view's process and
  drawn when the read lands, so the run, its feed and the conversation's
  rows are not yet assigned when this returns. The host's `c:Host.tracked/1`
  is called once they are, and `@transcript_reading` names the conversation
  until then. A newer `track/2` or a `retrack/1` supersedes a read still
  running. A socket not yet connected reads in place.
  """
  @spec track(Phoenix.LiveView.Socket.t(), String.t() | nil) :: Phoenix.LiveView.Socket.t()
  def track(socket, thread_id) do
    if thread_id == socket.assigns.transcript_thread do
      socket
    else
      socket
      |> cancel_read()
      |> unsubscribe()
      |> assign(:transcript_thread, thread_id)
      |> assign(:transcript_template, nil)
      |> assign(:transcript_feed, Feed.new())
      # A different conversation is a different transcript, so the platform's
      # turns go with the events they were said among. The contrast is
      # `retrack/1`, which deliberately keeps them.
      |> assign(:transcript_notes, [])
      |> assign(:transcript_sending, nil)
      |> assign(:transcript_prompt, nil)
      |> assign(:transcript_history, [])
      # For the notes' reason above, and one more: these are rows of ONE
      # conversation's designs, so carrying them would draw another
      # conversation's revisions under this one's title.
      |> assign(:transcript_revisions, [])
      |> assign(:transcript_revision_outcomes, %{})
      # The steers and the messages go for the same reason, and `read/3`
      # brings this conversation's back from their rows: a steer outlives the
      # connection that sent it, so a fresh mount draws the same three states
      # this thread's last connection saw.
      |> assign(:transcript_directives, [])
      |> assign(:transcript_messages, %{})
      |> assign(:transcript_sends, [])
      |> start_read(thread_id)
      |> sync_turns()
    end
  end

  # ⚠️ Guarded, not matched on `nil`: `transcript_thread` starts at `:none`,
  # which `retrack/1` reads back, and must never reach the port as a thread id.
  defp start_read(socket, thread_id) when not is_binary(thread_id), do: socket

  defp start_read(socket, thread_id) do
    scope = socket.assigns.scope
    open = socket.assigns[:open_conversation]

    if Phoenix.LiveView.connected?(socket) do
      socket
      |> assign(:transcript_reading, thread_id)
      |> Phoenix.LiveView.start_async(@read, fn -> read(scope, open, thread_id) end)
    else
      land(socket, read(scope, open, thread_id))
    end
  end

  # ⚠️ Cancelling does not unsend a result already in the mailbox, so `landed/3`
  # also drops a read whose conversation is no longer the one being read.
  defp cancel_read(socket),
    do: socket |> Phoenix.LiveView.cancel_async(@read) |> assign(:transcript_reading, nil)

  defp landed(@read, {:ok, %{thread: thread_id} = read}, socket) do
    if thread_id == socket.assigns.transcript_reading,
      do: {:halt, socket |> land(read) |> sync_turns() |> tracked()},
      else: {:halt, socket}
  end

  defp landed(@read, {:exit, reason}, socket) do
    case socket.assigns.transcript_reading do
      nil ->
        {:halt, socket}

      thread_id ->
        Logger.warning("conversation #{thread_id} was not read: #{inspect(reason)}")
        {:halt, socket |> assign(:transcript_reading, nil) |> sync_turns()}
    end
  end

  defp landed(_name, _result, socket), do: {:cont, socket}

  defp tracked(socket) do
    host = Host.configured()

    if Code.ensure_loaded?(host) and function_exported?(host, :tracked, 1),
      do: host.tracked(socket),
      else: socket
  end

  @doc """
  A conversation's last turns as markup, read through
  `read.scope` with nothing assigned or subscribed to, or `nil` when that scope
  sees no turns. Runs off the LiveView's process.
  """
  @spec peek(%{scope: term(), names: map(), panes: term(), lanes: list()}, String.t()) ::
          String.t() | nil
  def peek(%{scope: scope, names: names, panes: panes} = read, thread_id) do
    revisions = read_revisions(scope, thread_id)
    directives = read_directives(scope, thread_id)
    ids = Enum.flat_map(revisions ++ directives, &List.wrap(Map.get(&1, :message_id)))
    messages = messages(scope, thread_id, Enum.uniq(ids))

    history =
      case read_history(scope, nil, thread_id, recent: @recent) do
        {:ok, runs} -> runs
        :none -> []
      end

    fold =
      Presenter.fold(
        [],
        [],
        nil,
        with_messages(revisions, messages, names),
        directives
        |> with_words()
        |> with_messages(messages, names)
        |> Kernel.++(send_groups(sends(scope, thread_id), names)),
        history,
        nil,
        panes
      )

    case fold |> Presenter.held() |> Enum.take(-@peeked_turns) do
      [] -> nil
      turns -> at_rest(turns, read)
    end
  end

  defp at_rest(turns, %{panes: panes, lanes: lanes}) do
    %{
      turns: Enum.map(turns, fn {id, turn} -> {id, drawn_turn(turn)} end),
      panes: panes,
      lanes: lanes,
      __changed__: nil
    }
    |> Transcript.turns_at_rest()
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  defp drawn_turn(turn),
    do: turn |> Presenter.header() |> Map.put(:rows, Presenter.turn_rows(turn))

  @doc """
  Draws what the person asked for, at the head of the transcript.

  ⚠️ The complaint this answers, verbatim: *"After first submit, I still do not
  see my message in chat"*. The feed was the run's events and the platform's
  sentences, and the one turn a chat is expected to open with -- the person's
  own -- was the one turn nothing drew. A reader saw an agent answering a
  question that was not on the page.

  Called from the submit so the message appears on the keystroke that sent it,
  and re-established from `Run`'s `instruction` when a read lands so a
  reload draws the same turn from the row rather than from a socket that is
  gone -- which is the difference between this and a note.
  """
  @spec prompt(Phoenix.LiveView.Socket.t(), String.t() | map() | nil) ::
          Phoenix.LiveView.Socket.t()
  def prompt(socket, %{"text" => _text} = prompt),
    do: socket |> assign(:transcript_prompt, prompt) |> sync_turns()

  def prompt(socket, text) when is_binary(text) or is_nil(text) do
    prompt =
      case socket.assigns.transcript_prompt do
        %{"text" => ^text} = held -> held
        _another -> text
      end

    socket |> assign(:transcript_prompt, prompt) |> sync_turns()
  end

  @doc """
  Draws a sentence still being read as the person's turn, or takes it away
  (`nil`) once the rows it became are read.
  """
  @spec sending(Phoenix.LiveView.Socket.t(), String.t() | nil) :: Phoenix.LiveView.Socket.t()
  def sending(socket, nil), do: socket |> assign(:transcript_sending, nil) |> sync_turns()

  def sending(socket, text) when is_binary(text) do
    sending = %{
      kind: :sending,
      id: System.unique_integer([:positive]),
      text: text,
      copies: copies(read_rows(socket.assigns), text)
    }

    socket |> assign(:transcript_sending, sending) |> sync_turns()
  end

  @doc """
  Re-points the transcript at the tracked conversation's **latest** run.

  `track/2` is a no-op when the conversation has not changed, which is what
  keeps a rename or a broadcast-driven refetch from restarting the stream. A run
  that starts on the conversation already shown is exactly the case that rule
  excludes and the one `FR-027` needs: the composer's submit does not change
  which conversation is selected, it changes which run is the latest one on it.

  So this forces the restart the conversation-keyed check would skip. It is
  called from the handler that started the run, and re-reads the latest run
  through the port rather than being handed the one that was just started --
  attachment is a function of state, never of what this connection did
  (`FR-027a`, ported from the predecessor's `015-FR-035`).

  The read runs as `track/2`'s does: off the view's process on a connected
  socket, landing with `c:Host.tracked/1`, and superseded by a newer
  `track/2` or `retrack/1`.
  """
  @spec retrack(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def retrack(socket) do
    thread_id = socket.assigns.transcript_thread

    socket
    |> cancel_read()
    |> unsubscribe()
    |> assign(:transcript_feed, Feed.new())
    # The notes are KEPT: a new run does not unsay what the platform said about
    # the last one, and the sentence a builder is acting on is the one that
    # precedes the resubmit landing here.
    #
    # ⚠️ Their stamps are dropped. A stamp is a position among events that are
    # now gone, and a note stamped `12` would sit in the middle of a fresh run
    # claiming to have been said during work that had not started.
    |> assign(
      :transcript_notes,
      Enum.map(socket.assigns.transcript_notes, &%{&1 | after_seq: nil})
    )
    |> start_read(thread_id)
    |> sync_turns()
  end

  @doc """
  Posts a sentence the platform is saying about the run into the transcript.

  This is the surface's ONLY channel for such a sentence. A refused submit, a
  refused reference, a refused selection, an abandoned set and an approved
  handoff all arrive here; none of them is a flash, and none of them is a
  region beside the composer.

  `:at` says where in the feed it belongs: `:now` (the default) is after
  everything currently drawn, `:end` is after everything this run will draw --
  which is what a note restored at mount from a durable row needs, because at
  that moment nothing is drawn yet.

  ## Why this is a view-level feed and not a run event

  `AgentRuns` records what an agent did. None of these sentences is that: a
  reference refusal is announced by the product's planning worker
  about a `Design.Reference` row, and a composer refusal is decided here before
  any run exists. Writing them through the port would make it the recorder of
  things no agent said.

  ⚠️ The cost, stated rather than hidden: a note does not survive a reload. The
  facts that must survive one are on their own rows -- a refused reference is
  `state: :refused` with its reason on `Design.Reference`.

  A revision is the first turn that took that road: its
  sentence and its outcome are folded from the product's revision records
  (`design_variant_edits`) by `revisions/2` rather than posted here, so they
  are still on the page after a reload and after the connection that asked for
  them is gone.

  That table belongs to the product, written by its recorder; the transcript
  only reads it. A sentence `note/4` carries has no row of its own anywhere.
  """
  @spec note(Phoenix.LiveView.Socket.t(), String.t(), :refusal | :outcome, keyword()) ::
          Phoenix.LiveView.Socket.t()
  def note(socket, text, tone, opts \\ [])

  def note(socket, text, tone, opts) when is_binary(text) and tone in [:refusal, :outcome] do
    notes = socket.assigns.transcript_notes

    at = Keyword.get(opts, :at, :now)

    entry = %{
      at: length(notes) + 1,
      after_seq: stamp(socket, at),
      occurred_at: if(at == :now, do: DateTime.utc_now()),
      text: text,
      tone: tone,
      link: browsable(Keyword.get(opts, :link)),
      actions: Keyword.get(opts, :actions, [])
    }

    socket |> assign(:transcript_notes, notes ++ [entry]) |> sync_turns()
  end

  @doc """
  Takes every note's controls away: the offer they acted on was answered, and
  a second press would answer it twice.
  """
  @spec settle_actions(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def settle_actions(socket) do
    socket
    |> assign(
      :transcript_notes,
      Enum.map(socket.assigns.transcript_notes, &Map.put(&1, :actions, []))
    )
    |> sync_turns()
  end

  # ⚠️ Scheme allowlist, because a reference address is a search provider's
  # answer -- external data that becomes something a person clicks. `http`/
  # `https` only, so no `javascript:` or `data:` href can be rendered here.
  #
  # ⚠️ A link that does not pass is dropped rather than shown as inert text: a
  # half-rendered address is a thing a reader tries to retype.
  defp browsable(url) when is_binary(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host} when scheme in ["http", "https"] and is_binary(host) ->
        url

      _other ->
        nil
    end
  end

  defp browsable(_absent), do: nil

  # `:now` is a position among the events already drawn, which is what a
  # sentence said *while* a run streams needs.
  #
  # ⚠️ `:end` is after every event, loaded or not, so a note restored at mount
  # draws below the run it explains; `Presenter`'s interleave relies on the atom
  # sorting after every integer.
  defp stamp(socket, :now), do: Feed.last_seq(socket.assigns.transcript_feed)
  defp stamp(_socket, :end), do: :infinity

  @doc """
  Draws the events `LagrangeWeb.Shell.Live.RunFeed` delivered, in `seq` order and
  without duplicates. A push, not `before ++ delivered`: copying the whole
  run per event is quadratic over the run.
  """
  @spec feed(Phoenix.LiveView.Socket.t(), [map()]) :: Phoenix.LiveView.Socket.t()
  def feed(socket, delivered) when is_list(delivered) do
    case drawn(delivered) do
      [] ->
        socket

      drawn ->
        before = socket.assigns.transcript_feed

        socket
        |> assign(:transcript_feed, Feed.push(before, drawn))
        |> sync_turns({before, drawn})
    end
  end

  @undrawn [:artifact_recorded]

  defp drawn(events), do: Enum.reject(events, &(&1.kind in @undrawn))

  # Everything `land/2` draws a conversation from, read through `scope` alone
  # so it can run off the view's process.
  defp read(scope, open, thread_id) do
    revisions = read_revisions(scope, thread_id)
    directives = read_directives(scope, thread_id, open: open)
    ids = Enum.flat_map(revisions ++ directives, &List.wrap(Map.get(&1, :message_id)))

    %{
      thread: thread_id,
      # Read on the conversation's arrival and on each new run, never on an
      # event: which template a conversation started from does not change
      # while its run streams.
      template: Host.configured().template(scope, thread_id, open: open),
      directives: directives,
      revisions: revisions,
      messages: messages(scope, thread_id, Enum.uniq(ids)),
      sends: sends(scope, thread_id),
      history: read_history(scope, open && open.thread, thread_id, recent: @recent)
    }
  end

  # ⚠️ The revisions are assigned before the `with` below: it gives up on a
  # conversation with no run, and such a conversation's only turns may be
  # revisions. Their messages come with them: `prompt/2` folds, and a
  # revision folded without its message draws the bubble of a send it
  # belongs to.
  defp land(socket, read) do
    socket
    |> assign(:transcript_reading, nil)
    |> assign(:transcript_template, read.template)
    |> assign(:transcript_directives, read.directives)
    |> assign(:transcript_revisions, read.revisions)
    |> assign(:transcript_messages, read.messages)
    |> assign(:transcript_sends, read.sends)
    |> follow_latest(read.history)
  end

  # The conversation, not the latest run: a build that ended does not take
  # what was said before it off the page. Earlier runs are read once and drawn
  # above; only the latest is subscribed, from the `seq` the read already
  # holds, so its events are not fetched twice and none written since is
  # missed. The events written since reach `feed/2` through the host's
  # `handle_feed/2` (`web-shell/FR-412`), so the read is drawn first.
  defp follow_latest(socket, history) do
    with {:ok, [_ | _] = runs} <- history,
         {earlier, [%{run: run, events: read} = latest]} <- Enum.split(runs, -1) do
      if Map.get(latest, :source?, false) do
        assign(socket, :transcript_history, runs)
      else
        socket
        |> assign(:transcript_history, earlier)
        |> assign(:transcript_feed, Feed.new(drawn(read)))
        # ⚠️ Re-established from the run's own row after a reload: it is the same
        # string `prompt/2` showed on submit, because the composer's text is the
        # run's `instruction`.
        |> prompt(prompt_of(latest))
        |> RunFeed.follow(run, history: read)
        |> elem(0)
      end
    else
      # A conversation with no runs, or a run the scope cannot read. Neither is
      # an error to show: the first is the ordinary state of a new
      # conversation, and the second is the policy doing its job.
      _none -> socket
    end
  end

  defp prompt_of(%{run: run} = entry) do
    case Map.get(entry, :attachments, []) do
      [] ->
        %{"text" => run.instruction, "fork_run" => run.id}

      attachments ->
        %{"text" => run.instruction, "fork_run" => run.id, "attachments" => attachments}
    end
  end

  @doc """
  Re-reads the tracked conversation's revisions and redraws.

  Called wherever this connection learns a revision changed: the submit that
  opened one, and the terminal chunk that settled it. `read/3` is what
  reads them at mount; this is the same read on demand, because a row that
  changed after mount is not a row this socket was told about.

  `observed` carries the terminal state this connection watched arrive, keyed by
  revision id, for the one case the read alone cannot answer.

  ## Why an observation is carried at all

  The product's recorder folds the terminal chunk into the row, and the
  connection watching the stream is handed the same chunk independently. The two
  commits are not ordered, so a read taken on the terminal chunk races the
  writer and comes back `:streaming` -- leaving the transcript saying "Revising
  this design." about a revision the person just watched finish, until something
  else happened to re-read.
  `studio_design_revision_test.exs`'s failed-revision case covers exactly that.

  This is not a second authority over the row. It is the same chunk, reaching
  the same conclusion, arriving here before the write lands; the row still says
  what it says, and on the next mount `observed` is empty and the row is all
  there is. The product's `Live.Studio.CanvasPane.settle_revision/4` already swaps
  in the document it folded rather than re-reading, for this same race and with
  the same reasoning.
  """
  @spec revisions(Phoenix.LiveView.Socket.t(), map()) :: Phoenix.LiveView.Socket.t()
  def revisions(socket, observed \\ %{}) do
    outcomes = Map.merge(socket.assigns[:transcript_revision_outcomes] || %{}, observed)

    socket
    |> assign(:transcript_revision_outcomes, outcomes)
    |> assign(
      :transcript_revisions,
      socket.assigns.scope
      |> read_revisions(socket.assigns.transcript_thread)
      |> settle_with(outcomes)
    )
    |> read_messages()
    |> sync_turns()
  end

  @doc """
  Re-reads the tracked conversation's steers and redraws.

  Called wherever this connection learns a steer changed: the send that
  recorded one, and the run events that can have delivered or abandoned it.
  The rows are the authority, so this is a read and never a note.
  """
  @spec directives(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def directives(socket) do
    socket
    |> assign(
      :transcript_directives,
      read_directives(socket.assigns.scope, socket.assigns.transcript_thread)
    )
    |> read_messages()
    |> sync_turns()
  end

  @doc """
  Re-reads what can have changed when a sentence of the tracked conversation
  settled elsewhere: the steers, the revisions and the
  messages both came from. The product's `Live.StudioLive` calls it on
  `{:message_settled, _}`, which is how a delivery made by a worker reaches a
  connection that is only watching.
  """
  @spec settled(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def settled(socket) do
    socket
    |> assign(
      :transcript_directives,
      read_directives(socket.assigns.scope, socket.assigns.transcript_thread)
    )
    |> revisions()
  end

  # ⚠️ A row already terminal wins over the observation: its reason is what the
  # next mount draws, so this connection never shows a sentence others cannot.
  defp settle_with(revisions, outcomes) when map_size(outcomes) == 0, do: revisions

  defp settle_with(revisions, outcomes) do
    Enum.map(revisions, fn revision ->
      case Map.fetch(outcomes, revision.id) do
        {:ok, outcome} when revision.state == :streaming -> struct!(revision, outcome)
        _row_already_settled_or_unobserved -> revision
      end
    end)
  end

  # For `start_read/2`'s reason: `transcript_thread` is `:none` before anything is
  # tracked, and a conversation id is the only thing worth a read.
  defp read_directives(scope, thread_id, opts \\ [])

  defp read_directives(_scope, thread_id, _opts) when not is_binary(thread_id), do: []

  defp read_directives(scope, thread_id, opts),
    do: Host.configured().directives(scope, thread_id, opts)

  defp read_revisions(_scope, thread_id) when not is_binary(thread_id), do: []

  defp read_revisions(scope, thread_id), do: Host.configured().revisions(scope, thread_id)

  # The sentences the revisions and steers came from, in one read for the
  # conversation's messages they name, never one per row. The message's fate is
  # what a sentence is drawn with, so a reload shows what the connection that
  # sent it showed.
  defp read_messages(socket) do
    %{transcript_revisions: revisions, transcript_directives: directives} = socket.assigns
    ids = Enum.flat_map(revisions ++ directives, &List.wrap(Map.get(&1, :message_id)))
    %{scope: scope, transcript_thread: thread_id} = socket.assigns

    socket
    |> assign(:transcript_messages, messages(scope, thread_id, Enum.uniq(ids)))
    |> assign(:transcript_sends, sends(scope, thread_id))
  end

  # Every row of every send that had a mention. The send is
  # drawn from these rows, once, so a part nothing else recorded -- one handed
  # back -- is still on the page after a reload.
  defp sends(_scope, thread_id) when not is_binary(thread_id), do: []

  defp sends(scope, thread_id) do
    query = [filter: [send_id: [is_nil: false]]]

    case Lagrange.Engine.list_messages_for_thread(thread_id, scope: scope, query: query) do
      {:ok, rows} -> rows
      {:error, _refused} -> []
    end
  end

  # The sentence still being read, until a row of its own draws it.
  defp pending(nil, _rows), do: []

  defp pending(sending, rows) do
    if copies(rows, sending.text) > sending.copies, do: [], else: [sending]
  end

  defp read_rows(assigns),
    do: (assigns[:transcript_sends] || []) ++ (assigns[:transcript_revisions] || [])

  defp copies(rows, text) do
    Enum.count(rows, &((Map.get(&1, :body) || Map.get(&1, :instruction)) == text))
  end

  # One send as `Presenter` draws it: each line once, with every row that
  # carries it, in the order the send reached them.
  defp send_groups(rows, names) do
    rows
    |> Enum.group_by(& &1.send_id)
    |> Enum.map(fn {send_id, group} ->
      group = Enum.sort_by(group, & &1.inserted_at, DateTime)

      texts =
        for row <- group,
            {index, text} <- Enum.zip(row.lines || [], String.split(row.body, "\n")),
            into: %{},
            do: {index, text}

      %{
        kind: :send,
        id: send_id,
        inserted_at: hd(group).inserted_at,
        explicit?: Enum.any?(group, & &1.explicit?),
        lines:
          for {index, text} <- Enum.sort(texts) do
            %{
              "text" => text,
              "addressees" =>
                for row <- group, index in (row.lines || []) do
                  addressee = Host.configured().addressee_of(row)

                  %{
                    "addressee" => Host.configured().encode(addressee),
                    "fate" => to_string(row.fate),
                    "words" => Host.configured().label(addressee, names)
                  }
                end
            }
          end
      }
    end)
  end

  defp messages(_scope, _thread_id, []), do: %{}

  defp messages(scope, thread_id, ids) do
    query = [
      filter: [id: [in: ids]],
      select: [:id, :fate, :explicit?, :interpretation, :gate_id, :send_id, :options]
    ]

    case Lagrange.Engine.list_messages_for_thread(thread_id, scope: scope, query: query) do
      {:ok, messages} ->
        messages |> with_gate_kinds(scope) |> Attachments.mark(scope) |> Map.new(&{&1.id, &1})

      {:error, _refused} ->
        %{}
    end
  end

  # The kind of the question each note was sent to, in one read of those gates.
  # ⚠️ Not `load: [gate: ...]`: a loaded relationship drops the scope, and the
  # gate's policy answers `nil` silently (`Lagrange.Engine.Conversation.gates/1`).
  defp with_gate_kinds(messages, scope) do
    kinds =
      case Enum.flat_map(messages, &List.wrap(&1.gate_id)) do
        [] ->
          %{}

        ids ->
          query = [filter: [id: [in: Enum.uniq(ids)]], select: [:id, :kind]]

          case Lagrange.Engine.list_gates(scope: scope, query: query) do
            {:ok, gates} -> Map.new(gates, &{&1.id, &1.kind})
            {:error, _refused} -> %{}
          end
      end

    Enum.map(messages, &Ash.Resource.put_metadata(&1, :gate_kind, Map.get(kinds, &1.gate_id)))
  end

  # Each row carries its message's drawing as metadata: `:untouched` for what a
  # revision left alone, and `:message` for the fate, the person's own choice
  # of addressee, and the words for where it went.
  defp with_messages(rows, messages, names, live? \\ false) do
    Enum.map(rows, fn row ->
      case Map.get(messages, Map.get(row, :message_id)) do
        nil ->
          row

        message ->
          row
          |> Ash.Resource.put_metadata(:untouched, (message.interpretation || %{})["untouched"])
          |> Ash.Resource.put_metadata(:message, %{
            fate: message.fate,
            explicit?: message.explicit?,
            send_id: message.send_id,
            addressee: addressee(row, message, names),
            progress: progress(message),
            answer: answer(message),
            offer?: live? and offered?(message),
            attachments: Attachments.of(message.options)
          })
      end
    end)
  end

  # The host's words for each steer's role, which the presenter draws.
  defp with_words(directives) do
    host = Host.configured()

    Enum.map(directives, fn
      %{role: role, __metadata__: _} = row ->
        word =
          case Lagrange.Engine.Role.match(role) do
            {:ok, value} -> host.label({:role, nil, value}, %{})
            :error -> to_string(role)
          end

        Ash.Resource.put_metadata(row, :words, %{
          role: word,
          answered_here: host.answered_here(role),
          send_anyway: host.send_anyway(role)
        })

      row ->
        row
    end)
  end

  defp progress(message) do
    case get_in(message.interpretation || %{}, ["progress"]) do
      facts when is_map(facts) -> facts
      _unanswered -> nil
    end
  end

  defp answer(message) do
    case progress(message) do
      nil -> nil
      facts -> Host.configured().answer(facts)
    end
  end

  defp offered?(%{fate: :answered} = message), do: progress(message)["sent_on"] != true
  defp offered?(_message), do: false

  # the host's `label/2` words, so the transcript and the chip name a place the
  # same way. A revision went to its design; a steer to its role, and a note an
  # open question took says what the role reads it with.
  defp addressee(%{variant_id: variant_id}, _message, names),
    do: Host.configured().label({:design, variant_id}, names)

  defp addressee(%{role: role}, message, _names),
    do: Host.configured().label({:role, nil, role}, %{}) <> read_with(message)

  defp read_with(message) do
    case Ash.Resource.get_metadata(message, :gate_kind) do
      :briefing_answers -> ", with the brief"
      _other_or_none -> ""
    end
  end

  defp thread_history(socket, thread_id, opts) do
    open = socket.assigns[:open_conversation]
    read_history(socket.assigns.scope, open && open.thread, thread_id, opts)
  end

  defp read_history(scope, thread, thread_id, opts) do
    case AgentRuns.thread_history(
           thread_id,
           [scope: scope, thread: thread, lineage: true] ++ opts
         ) do
      {:ok, runs} -> {:ok, Attachments.of_runs(runs, scope, thread_id)}
      {:error, _reason} -> :none
    end
  end

  @doc """
  Puts the files a sentence carried on the person's turn, so they show on the
  keystroke that sent it.
  """
  @spec attach(Phoenix.LiveView.Socket.t(), [map()]) :: Phoenix.LiveView.Socket.t()
  def attach(socket, []), do: socket

  def attach(socket, attachments) do
    case socket.assigns.transcript_prompt do
      %{} = prompt ->
        prompt(socket, Map.put(prompt, "attachments", attachments))

      text when is_binary(text) ->
        prompt(socket, %{"text" => text, "attachments" => attachments})

      nil ->
        socket
    end
  end

  defp unsubscribe(socket), do: RunFeed.unfollow(socket)

  @doc """
  The text the conversation's runs carry for `path`, the latest write winning,
  or `nil` when they carry none.

  The one reader outside this module is the product's `Live.StudioLive`, answering
  the control `reachable/2` drew. It reads the SAME events that decided the
  name was a control -- the earlier runs' and the latest run's -- which is what
  stops the two from disagreeing: a control drawn from one rule and opened by
  another is a control that can be taken and answer nothing.
  """
  @spec recorded_file(Phoenix.LiveView.Socket.t(), String.t()) :: String.t() | nil
  def recorded_file(socket, path) when is_binary(path) do
    earlier = Enum.flat_map(socket.assigns[:transcript_history] || [], & &1.events)

    (earlier ++ Feed.to_list(socket.assigns.transcript_feed))
    |> Presenter.recorded_files()
    |> Map.get(path)
    |> archived_file(socket, path)
  end

  # A compacted run's write, read from its archive (`agents/FR-431`). A
  # missing archive leaves the control answering nothing, and is logged.
  defp archived_file({:archived, run_id}, socket, path) do
    with {:ok, [%{events: events}]} <-
           thread_history(socket, socket.assigns.transcript_thread,
             only: [run_id],
             archived: true
           ),
         contents when is_binary(contents) <- Map.get(Presenter.recorded_files(events), path) do
      contents
    else
      unread ->
        Logger.warning("run #{run_id} archive did not open #{path}: #{inspect(unread)}")
        nil
    end
  end

  defp archived_file(contents, _socket, _path), do: contents

  # The one place the drawn feed is brought level with the assigns it folds.
  # Called from every path that changes them -- `track/2`, `retrack/1`,
  # `prompt/2`, `note/4` and an arriving event -- so the live path and the
  # reload path share one fold, which is the property the render-time fold used
  # to give for free.
  #
  # `grown` is `{events_before, delivered}`
  # when the only thing that changed is that events arrived. The tail path is
  # taken only when every other input is the SAME term the held fold was made
  # from: a prompt, a note, a revision, a steer, a message, a design's
  # name or an earlier run changing is a person's action, and folds whole.
  defp sync_turns(socket, grown \\ nil) do
    key = fold_key(socket)
    held = socket.assigns[:transcript_fold]

    case {held, grown} do
      {%{key: ^key, feed: held_feed} = held, {before, delivered}} ->
        if same_feed?(held_feed, before) and not ends?(held, delivered),
          do: sync_tail(socket, held, key, delivered),
          else: sync_whole(socket, held, key)

      _changed ->
        sync_whole(socket, held, key)
    end
  end

  # The held fold was made from exactly the feed the delivery was pushed onto.
  # Compared by count and newest `seq` rather than by value: matching the
  # previous event list by value walked the whole run on every event.
  defp same_feed?(held, before),
    do: Feed.count(held) == Feed.count(before) and Feed.last_seq(held) == Feed.last_seq(before)

  defp ends?(held, delivered), do: not held.ended? and Presenter.ended?(delivered)

  # What the fold is made from besides the events, compared by `===` above.
  # The addressee snapshot is part of it because `with_messages/3` draws the
  # design names it holds (the host's `design_names/1`).
  defp fold_key(socket) do
    assigns = socket.assigns

    {assigns.transcript_notes, assigns.transcript_prompt, assigns[:transcript_revisions] || [],
     assigns[:transcript_directives] || [], assigns[:transcript_messages] || %{},
     assigns[:transcript_history] || [], assigns[:composer_addressee_snapshot],
     assigns[:transcript_sends] || [], assigns[:transcript_sending]}
  end

  defp sync_whole(socket, held, key) do
    {notes, prompt, revisions, directives, messages, history, _snapshot, sends, sending} = key
    names = Host.configured().design_names(socket)
    feed = socket.assigns.transcript_feed
    events = Feed.to_list(feed)

    fold =
      Presenter.fold(
        events,
        notes,
        prompt,
        with_messages(revisions, messages, names),
        directives
        |> with_words()
        |> with_messages(messages, names, not Presenter.ended?(events))
        |> Kernel.++(send_groups(sends, names))
        |> Kernel.++(pending(sending, sends ++ revisions)),
        history,
        held && held.fold,
        socket.assigns[:panes]
      )

    turns = Presenter.held(fold)
    drawn = socket.assigns.transcript_drawn

    socket
    |> derived(nil, %{
      key: key,
      feed: feed,
      fold: fold,
      plan: Plan.fold(events, Plan.new()),
      waiting: Presenter.waiting_lines(events),
      ended?: Presenter.ended?(events)
    })
    |> assign(:transcript_drawn, Map.new(turns))
    |> draw(turns, drawn)
  end

  # Only the rows the delivery refolded are compared, drawn and pruned: the
  # turns above them, and the rows above the cut in the first turn it
  # refolded, are the ones the last fold drew, unchanged.
  defp sync_tail(socket, held, key, delivered) do
    fold = Presenter.fold_tail(held.fold, delivered)
    {dropped, refolded} = Presenter.held_refolded(fold)
    {changes, _gone} = Presenter.changed_rows(fold)
    drawn = socket.assigns.transcript_drawn

    socket
    |> derived(delivered, %{
      key: key,
      feed: socket.assigns.transcript_feed,
      fold: fold,
      plan: Plan.fold(delivered, held.plan),
      waiting: Presenter.waiting_lines(delivered, held.waiting),
      ended?: Presenter.ended?(delivered, held.ended?)
    })
    |> assign(
      :transcript_drawn,
      drawn |> Map.drop(Enum.map(dropped, &elem(&1, 0))) |> Map.merge(Map.new(refolded))
    )
    |> draw_tail(fold, {dropped, refolded, changes}, drawn)
  end

  # The assigns read off the fold, on either path: `delivered` is the tail's
  # events, `nil` for a whole fold.
  defp derived(socket, delivered, held) do
    %{fold: fold} = held

    run_id =
      case socket.assigns[:run_feed_subscription] do
        %{run_id: id} -> id
        _none -> nil
      end

    socket
    |> assign(:transcript_fold, held)
    |> assign(
      :transcript_empty?,
      Presenter.turn_count(fold) == 0 and is_nil(socket.assigns[:transcript_reading])
    )
    |> assign(:transcript_run_id, run_id)
    # ⚠️ The `:terminal` event is the authority, not the Stop press: flipping
    # back early would offer a second start on a thread the run still holds.
    # `held.ended?` is a flag set on absorb, not a feed scan.
    |> assign(:transcript_running?, run_id != nil and not held.ended?)
    |> assign(:transcript_plan, Plan.read(held.plan))
    |> assign(:transcript_waiting, held.waiting)
    |> follow(run_id, delivered)
  end

  defp follow(socket, run_id, delivered), do: Host.configured().follow(socket, run_id, delivered)

  # `draw/3` for a tail: `rebuilt?/2`'s two questions asked of the refolded
  # turns alone, since every turn above them is drawn and stays.
  defp draw_tail(socket, fold, {dropped, refolded, changes}, drawn) do
    ids = MapSet.new(refolded, &elem(&1, 0))

    rebuilt =
      Enum.any?(dropped, &(not MapSet.member?(ids, elem(&1, 0)))) or
        refolded
        |> Enum.map(&Map.has_key?(drawn, elem(&1, 0)))
        |> Enum.drop_while(&(&1 == true))
        |> Enum.any?()

    if rebuilt do
      redraw(socket, Presenter.held(fold), drawn)
    else
      held = Map.new(refolded)
      Enum.reduce(changes, socket, &insert_change(&2, &1, held))
    end
  end

  # ⚠️ A stream keeps one insert per item until it renders, the later
  # winning; a second draw of a turn in one callback would drop the first's
  # changes, so such a turn is drawn whole, carrying every change since.
  defp insert_change(socket, change, held) do
    item =
      if change.reset? or not pending?(socket, change.dom_id) do
        Map.put(change.turn, :body, body(change, socket.assigns[:panes]))
      else
        whole({change.dom_id, Map.fetch!(held, change.dom_id)}, socket.assigns[:panes])
      end

    Phoenix.LiveView.stream_insert(socket, :transcript_turns, item)
  end

  defp pending?(socket, dom_id) do
    case socket.assigns[:streams] do
      %{transcript_turns: %Phoenix.LiveView.LiveStream{inserts: inserts}} ->
        Enum.any?(inserts, &(elem(&1, 0) == dom_id))

      _none ->
        false
    end
  end

  # A held turn as a stream item drawing all of its rows afresh.
  defp whole({_dom_id, turn}, panes) do
    body = body(%{rows: Presenter.turn_rows(turn), gone: [], reset?: true}, panes)
    turn |> Presenter.header() |> Map.put(:body, body)
  end

  defp body(change, panes) do
    %{module: TurnBody, rows: change.rows, gone: change.gone, reset?: change.reset?, panes: panes}
  end

  # ⚠️ Only changed turns are re-inserted, and that comparison is the
  # memoization: an unchanged turn's prose never goes back through `MDEx`. A
  # changed turn has its rows updated in place.
  defp draw(socket, turns, drawn) do
    if rebuilt?(turns, drawn) do
      redraw(socket, turns, drawn)
    else
      held = Map.new(turns)

      turns
      |> Enum.flat_map(&Presenter.redrawn_turn(&1, drawn))
      |> Enum.reduce(socket, &insert_change(&2, &1, held))
    end
  end

  # ⚠️ A reset keeps, rows and all, each turn the client holds under a dom id
  # the reset sends again, so such a turn sends only the rows that differ
  # from the ones drawn. A turn already sent in this callback has not reached
  # the client yet and is drawn whole.
  defp redraw(socket, turns, drawn) do
    panes = socket.assigns[:panes]

    items =
      Enum.map(turns, fn {dom_id, turn} = pair ->
        with true <- Map.has_key?(drawn, dom_id) and not pending?(socket, dom_id),
             [change] <- Presenter.redrawn_turn(pair, drawn) do
          Map.put(change.turn, :body, body(change, panes))
        else
          [] ->
            Map.put(
              Presenter.header(turn),
              :body,
              body(%{rows: [], gone: [], reset?: false}, panes)
            )

          false ->
            whole(pair, panes)
        end
      end)

    Phoenix.LiveView.stream(socket, :transcript_turns, items, reset: true)
  end

  # A drawn turn that is now gone means the feed was REBUILT rather than
  # appended to (`track/2` and `retrack/1` empty the events, and a note's stamp
  # can move a turn); inserting would leave the previous conversation's turns
  # under this one's title.
  #
  # A new turn sitting ABOVE one already drawn is a rebuild too, since
  # `stream_insert/3` only appends: `studio/FR-218` brings an ended build's
  # prompt back as a history turn above the new one.
  defp rebuilt?(turns, drawn) do
    ids = MapSet.new(turns, &elem(&1, 0))

    Enum.any?(Map.keys(drawn), &(not MapSet.member?(ids, &1))) or
      turns
      |> Enum.map(&Map.has_key?(drawn, elem(&1, 0)))
      |> Enum.drop_while(&(&1 == true))
      |> Enum.any?()
  end
end
