defmodule Lagrange.Hosting.SandboxImageTest do
  @moduledoc """
  Which image a sandbox runs, and where that name comes from.

  ## The defect this exists against is silent

  An environment's `template_name` defaults to the name of its stack, and
  `ExSandbox.Mechanism.Docker` reads `template_ref` as an image. So an
  unconfigured `:elixir` environment asks the daemon for `elixir` -- a real
  image maintained by somebody else, which pulls, launches, and runs a
  toolchain nobody here chose. Nothing fails; the sandbox simply is not the one
  the platform builds.
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  # guards: unstated -- a deployment's configured stack image wins over the environment's own

  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  alias Lagrange.Hosting.Provision

  defmodule RecordingMechanism do
    @moduledoc false
    @behaviour ExSandbox.Mechanism

    def start_link, do: Agent.start_link(fn -> nil end, name: __MODULE__)
    def last_sandbox, do: Agent.get(__MODULE__, & &1)

    @impl true
    def required_capabilities, do: []

    @impl true
    def provision(sandbox) do
      Agent.update(__MODULE__, fn _ -> sandbox end)
      {:ok, %{sandbox | mechanism_ref: "mech-" <> sandbox.id}}
    end

    @impl true
    def start(sandbox), do: {:ok, sandbox}
    @impl true
    def stop(sandbox), do: {:ok, sandbox}
    @impl true
    def destroy(_sandbox), do: :ok
    @impl true
    def status(_sandbox), do: {:ok, :provisioned}
    @impl true
    def list_running, do: {:ok, []}
    @impl true
    def usage(_sandbox), do: {:ok, %{}}

    @impl true
    def execute(_sandbox, {_cmd, _args}, _opts \\ []),
      do: {:error, {:could_not_run, :not_supported}}
  end

  setup do
    with_config(:lagrange_hosting, sandbox_mechanisms: %{recording: RecordingMechanism})
    start_supervised!(%{id: RecordingMechanism, start: {RecordingMechanism, :start_link, []}})
    :ok
  end

  defp environment(overrides \\ %{}) do
    Map.merge(
      %{
        id: Ash.UUID.generate(),
        project_id: Ash.UUID.generate(),
        owner_ref: "owner-#{System.unique_integer([:positive])}",
        target_stack: :recording,
        template_name: "recording",
        cpu_limit: 500,
        memory_limit_mb: 128,
        disk_quota_mb: 256
      },
      overrides
    )
  end

  # ⚠️ The configured value here is deliberately not a real image name.
  # These tests are about the plumbing -- which of configuration and the
  # environment's own `template_name` wins -- and nothing in them reaches
  # Docker. Using the platform's actual sandbox tag read as if it pinned
  # one, and left a `git grep` for that tag returning hits that look like
  # pins and are not.
  describe "template_ref/1" do
    @tag subject: "Lagrange.Hosting.Provision/configured-stack-names-deployment-s-image"
    test "a configured stack names the deployment's image" do
      with_config(:lagrange_hosting,
        sandbox_images: %{
          recording: "registry.example/stack-image:under-test"
        }
      )

      assert Provision.template_ref(environment()) == "registry.example/stack-image:under-test"
    end

    @tag subject: "Lagrange.Hosting.Provision/unconfigured-stack-falls-back-environment-s-own"
    test "an unconfigured stack falls back to the environment's own template name" do
      with_config(:lagrange_hosting,
        sandbox_images: %{
          other: "registry.example/stack-image:under-test"
        }
      )

      assert Provision.template_ref(environment(%{template_name: "conformance-template"})) ==
               "conformance-template"
    end

    @tag subject:
           "Lagrange.Hosting.Provision/configuration-wins-over-template-name-including-person"
    test "configuration wins over a template name, including one a person typed" do
      with_config(:lagrange_hosting,
        sandbox_images: %{
          recording: "registry.example/stack-image:under-test"
        }
      )

      # The name a person gave the environment is theirs; which image runs it is
      # the deployment's. Reading the typed value as an image would let a person
      # launch any image this daemon can pull.
      assert Provision.template_ref(environment(%{template_name: "ubuntu:latest"})) ==
               "registry.example/stack-image:under-test"
    end
  end

  describe "what the sandbox is provisioned with" do
    @tag subject: "Lagrange.Hosting.Provision/record-mechanism-both-receive-configured-image"
    test "the record and the mechanism both receive the configured image" do
      with_config(:lagrange_hosting,
        sandbox_images: %{
          recording: "registry.example/stack-image:under-test"
        }
      )

      assert {:ok, record} = Provision.run(environment())

      assert record.template_ref == "registry.example/stack-image:under-test"

      assert RecordingMechanism.last_sandbox().template_ref ==
               "registry.example/stack-image:under-test"
    end
  end
end
