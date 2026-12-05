defmodule KitTest do
  @moduledoc "The small product the kit's examples test: its readers are the kit's own."
  use Boundary, top_level?: true, check: [in: false, out: false]

  @doc "The greeting the product is configured with."
  def greeting, do: LagrangeTestKit.Config.get_env(:lagrange_test_kit, :greeting)

  @doc "The region the OS environment names."
  def region, do: LagrangeTestKit.Env.get("KIT_REGION", "none")

  @doc "Now, frozen when the test froze it."
  def now, do: LagrangeTestKit.Clock.current() || DateTime.utc_now()

  @doc "The mailer port."
  def mailer, do: LagrangeTestKit.Ports.impl(:mailer) || KitTest.Mailer.Smtp

  @doc "Sends the digest at most once a day and reports it."
  def send_digest(last_sent) do
    now = now()

    if is_nil(last_sent) or DateTime.diff(now, last_sent, :hour) >= 24 do
      :ok = mailer().deliver(%{subject: "digest", at: now})
      :telemetry.execute([:kit_test, :digest, :sent], %{count: 1}, %{at: now})
      {:sent, now}
    else
      {:skipped, last_sent}
    end
  end
end

defmodule KitTest.Repo do
  use AshPostgres.Repo, otp_app: :lagrange_test_kit, warn_on_missing_ash_functions?: false

  def installed_extensions, do: []
  def min_pg_version, do: %Version{major: 16, minor: 0, patch: 0}
end

defmodule KitTest.Subscriber do
  @moduledoc false
  use Ecto.Schema

  schema "kit_subscribers" do
    field(:email, :string)
  end
end

defmodule KitTest.Mailer do
  @moduledoc false
  @callback deliver(map()) :: :ok
end

defmodule KitTest.Mailer.Smtp do
  @moduledoc false
  @behaviour KitTest.Mailer
  @impl true
  def deliver(_message), do: raise("no SMTP in a test")
end

defmodule KitTest.Notes do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Note)
    resource(KitTest.Label)
  end
end

defmodule KitTest.Label do
  @moduledoc false
  use Ash.Resource, domain: KitTest.Notes, data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  actions do
    defaults([:read])
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, allow_nil?: false, public?: true)
  end

  identities do
    identity(:unique_name, [:name], pre_check_with: KitTest.Notes)
  end
end

defmodule KitTest.Note do
  @moduledoc false
  use Ash.Resource, domain: KitTest.Notes, data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  actions do
    defaults([:read])

    create :create do
      accept([:title, :pinned])

      change(fn changeset, _context ->
        Process.put({KitTest.Note, :creates}, Process.get({KitTest.Note, :creates}, 0) + 1)
        changeset
      end)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false, public?: true)
    attribute(:pinned, :boolean, allow_nil?: false, public?: true)
    attribute(:body, :string, public?: true)
  end
end

defmodule KitTest.HelloController do
  use Phoenix.Controller, formats: [:json]

  def show(conn, _params),
    do: json(conn, %{greeting: KitTest.greeting(), region: KitTest.region()})
end

defmodule KitTest.Router do
  use Phoenix.Router

  get("/hello", KitTest.HelloController, :show)
end

defmodule KitTest.Endpoint do
  use Phoenix.Endpoint, otp_app: :lagrange_test_kit

  plug(KitTest.Router)
end

defmodule KitTest.ObanJobs do
  @moduledoc false
  use Ecto.Migration

  def up, do: Oban.Migration.up()
  def down, do: Oban.Migration.down(version: 1)
end

defmodule KitTest.Jotting do
  @moduledoc false
  use Ash.Resource, domain: KitTest.Jottings, data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:body, :string, public?: true)
  end

  actions do
    defaults([:read, create: [:body]])
  end
end

defmodule KitTest.Jottings do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource KitTest.Jotting do
      define(:write_note, action: :create, args: [:body])
      define(:write_draft, action: :create, args: [:body])
      define(:list_notes, action: :read)
    end
  end
end

defmodule KitTest.Memo do
  @moduledoc false
  # Uses only `KitTest.Unkitted`, which no kit covers (`testing/FR-1641`);
  # `domain: nil`, so both `KitTest.Desk` and `KitTest.Memos` list it.
  use Ash.Resource,
    domain: nil,
    data_layer: Ash.DataLayer.Ets,
    extensions: [KitTest.Unkitted],
    validate_domain_inclusion?: false

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:text, :string, public?: true)
  end

  actions do
    defaults([:read])
  end
end

defmodule KitTest.Desk do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Entry)
    resource(KitTest.Memo)
  end
end

defmodule KitTest.Memos do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Memo)
  end
end
