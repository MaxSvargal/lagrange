defmodule Lagrange.Hosting.FullstackImage.Builder do
  @moduledoc """
  Builds `Lagrange.Hosting.FullstackImage` at boot when it is absent.

  A `:temporary` child that runs once and exits, so the build never holds the
  boot and a failed one is never restarted into a loop. It logs the start, the
  finish and any failure; it never raises.

  ## When it does nothing

  Unless some stack is registered to `ExSandbox.Mechanism.Docker` **and** leans on
  the default image (no `:sandbox_images` entry), and the Dockerfile is on disk.
  So production, which registers `beam`, and a release, which has no `docker/`
  directory, run no command at all. `config/test.exs` also turns the child off
  (`:sandbox_image_autobuild`), because the suite builds its own image where it
  needs one.

  ⚠️ A sandbox provisioned while the build runs fails at start with the daemon's
  missing-image error, recorded like any start failure; the next start succeeds.
  """

  use Task, restart: :temporary

  alias Lagrange.Hosting.FullstackImage

  require Logger

  @doc false
  def start_link(opts \\ []), do: Task.start_link(fn -> run(opts) end)

  @doc """
  Runs the decision once: `:skipped`, `:present`, `:built` or `{:error, reason}`.

  Options exist for tests: `:run` (a `System.cmd/3`), `:mechanisms` (defaults to
  `:sandbox_mechanisms`), `:dockerfile?` (defaults to the file being on disk).
  """
  @spec run(keyword()) :: :skipped | :present | :built | {:error, term()}
  def run(opts \\ []) do
    mechanisms = Keyword.get_lazy(opts, :mechanisms, &Lagrange.Hosting.Registry.mechanisms/0)
    dockerfile? = Keyword.get_lazy(opts, :dockerfile?, &FullstackImage.dockerfile?/0)

    if dockerfile? and default_image_used?(mechanisms) do
      build(Keyword.get(opts, :run, &System.cmd/3))
    else
      :skipped
    end
  end

  defp default_image_used?(mechanisms) do
    images = Lagrange.Config.get_env(:lagrange_hosting, :sandbox_images, %{})

    Enum.any?(mechanisms, fn {stack, mechanism} ->
      mechanism == ExSandbox.Mechanism.Docker and not Map.has_key?(images, stack)
    end)
  end

  defp build(run) do
    image = FullstackImage.image()

    announce = fn ->
      Logger.warning(
        "sandbox image: building #{image} from #{FullstackImage.dockerfile()} in the " <>
          "background; Docker sandboxes cannot start until it finishes"
      )
    end

    case FullstackImage.ensure_built(run, announce) do
      :present ->
        Logger.debug("sandbox image: #{image} is present")
        :present

      :built ->
        Logger.warning("sandbox image: finished building #{image}")
        :built

      {:error, reason} = error ->
        Logger.error(
          "sandbox image: could not build #{image} from #{FullstackImage.dockerfile()}; " <>
            "Docker sandboxes will fail to start until it exists: #{inspect(reason)}"
        )

        error
    end
  end
end
