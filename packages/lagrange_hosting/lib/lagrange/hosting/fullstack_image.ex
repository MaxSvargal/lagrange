defmodule Lagrange.Hosting.FullstackImage do
  @moduledoc """
  The container image a Docker-backed sandbox runs when the deployment names none,
  and the port its application listens on.

  Without these facts, dev registers `ExSandbox.Mechanism.Docker` from
  `AXONN_SANDBOX_MECHANISMS=docker` against empty `:sandbox_service_ports` and
  `:sandbox_images`, so every sandbox runs the image `docker` under
  `--network none` and never has an address.

  ## The tag is the bake inputs

  ⚠️ The tag is a correctness mechanism, not a naming convention: it is derived
  from every file the image is built from, so a stale image is unnameable. An
  edit changes the tag, the tag is absent, and a build follows.

  A hand-written tag has to be moved by whoever edits the image, and nothing
  makes them; a stale image then keeps its tag and fails silently.

  ⚠️ Every input file counts, not just the Dockerfile: the bake `COPY`s
  `docker/sandbox-prewarm/` in. Anything a future `COPY` adds belongs on
  `@bake_inputs`.

  ## Where the recipe lives

  The recipe is the product's: its files are read under
  `config :lagrange_hosting, Lagrange.Hosting.FullstackImage, root:`, by default
  the project whose `deps/` this package is compiled into.

  ## Where the recipe is absent

  The digest is taken at compile time. The production release is compiled on the
  host from a full checkout (`packages/lagrange_host/priv/bin/release.sh build`), so the files are there. A
  compile without them still succeeds -- a missing input digests as empty -- and
  names a tag nothing can build, so a Docker sandbox on such a node fails to start
  naming the missing image rather than the node failing to compile.
  `Lagrange.Hosting.FullstackImage.Builder` checks the Dockerfile at runtime and does
  nothing without it. Production registers `beam`, which reads neither.
  """

  @root Path.expand(
          Application.compile_env(:lagrange_hosting, [__MODULE__, :root]) ||
            Path.dirname(Mix.Project.deps_path())
        )
  @dockerfile "docker/Dockerfile.sandbox-fullstack"
  @service_port 4000

  @bake_inputs [
                 @dockerfile,
                 "docker/sandbox-prewarm/mix.exs",
                 "docker/sandbox-prewarm/mix.lock"
               ]
               |> Enum.map(&Path.join(@root, &1))

  # Without `@external_resource` this module would hold whatever the files said
  # when it last compiled.
  for input <- @bake_inputs do
    @external_resource input
  end

  # A missing input digests as empty rather than failing the compile; see
  # "Where the recipe is absent" above.
  @bake_digest @bake_inputs
               |> Enum.map_join(fn input ->
                 case File.read(input) do
                   {:ok, contents} -> contents
                   {:error, _} -> ""
                 end
               end)
               |> then(&:crypto.hash(:sha256, &1))
               |> Base.encode16(case: :lower)
               |> binary_part(0, 12)

  @doc "The digest-tagged image, under the product's name."
  @spec image() :: String.t()
  def image, do: "#{Lagrange.Config.product_slug()}-sandbox-fullstack:#{@bake_digest}"

  @doc "The port the application inside the image listens on."
  @spec service_port() :: pos_integer()
  def service_port, do: @service_port

  @doc "The digest of every file the image is built from, which the tag carries."
  @spec bake_digest() :: String.t()
  def bake_digest, do: @bake_digest

  @doc "The files the image tag digests, absolute, in the order they are hashed."
  @spec bake_inputs() :: [Path.t()]
  def bake_inputs, do: @bake_inputs

  @doc "The Dockerfile, relative to `root/0`."
  @spec dockerfile() :: String.t()
  def dockerfile, do: @dockerfile

  @doc "The source tree the image is built from, as it was at compile time."
  @spec root() :: Path.t()
  def root, do: @root

  @doc """
  Whether the recipe is on disk now. `false` in a release, whose runtime tree has
  no `docker/` directory.
  """
  @spec dockerfile?() :: boolean()
  def dockerfile?, do: File.regular?(Path.join(@root, @dockerfile))

  @doc """
  Builds the image unless it is already present: `:present`, `:built`, or
  `{:error, reason}`. Never raises.

  The presence check is a `docker image inspect`, about 0.1s against a build
  that is minutes. ⚠️ Skipping is only safe because the tag carries the
  digest of the inputs. `rebuild: true` in this module's configuration forces
  a build, for a *context* change the digest cannot see.

  `run` defaults to `System.cmd/3`; tests pass a recorder so the decision is
  graded without a daemon. `before_build` runs once a build has been decided on,
  which is where a caller logs that minutes are about to pass.
  """
  @spec ensure_built(
          (String.t(), [String.t()], keyword() -> {String.t(), integer()}),
          (-> any())
        ) :: :present | :built | {:error, term()}
  def ensure_built(run \\ &System.cmd/3, before_build \\ fn -> :ok end) do
    if image_present?(run) and not rebuild_forced?() do
      :present
    else
      before_build.()
      build(run)
    end
  rescue
    error -> {:error, {:could_not_run_docker, Exception.message(error)}}
  end

  @doc "`ensure_built/1`, raising on a failed build. What a test `setup_all` wants."
  @spec build_image!((String.t(), [String.t()], keyword() -> {String.t(), integer()})) :: :ok
  def build_image!(run \\ &System.cmd/3) do
    case ensure_built(run) do
      {:error, {:build_failed, output}} ->
        raise """
        could not build #{image()} from #{@dockerfile}.

        The image was absent, so a build was required -- the tag carries the
        Dockerfile's digest, so this means the file changed (or was never built
        here) rather than that a cache was missed.

        #{output}
        """

      {:error, reason} ->
        raise "could not build #{inspect(image())} from #{@dockerfile}: #{inspect(reason)}"

      _present_or_built ->
        :ok
    end
  end

  defp rebuild_forced?,
    do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:rebuild] == true

  defp image_present?(run) do
    match?({_, 0}, run.("docker", ["image", "inspect", image()], stderr_to_stdout: true))
  end

  defp build(run) do
    case run.("docker", ["build", "-f", @dockerfile, "-t", image(), "."],
           cd: @root,
           stderr_to_stdout: true
         ) do
      {_output, 0} ->
        LagrangeBrowser.ImagePrune.superseded(image(), run)
        :built

      {output, _status} ->
        {:error, {:build_failed, output}}
    end
  end
end
