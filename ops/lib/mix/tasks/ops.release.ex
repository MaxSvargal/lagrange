defmodule Mix.Tasks.Ops.Release do
  @shortdoc "Releases packages to the private Hex registry"

  @moduledoc """
  Releases packages to the platform's signed Hex registry (`platform/FR-066`):

      mix ops.release --registry private --to MIRROR --name REPO \\
        --private-key KEY.pem PACKAGE_DIR...

  `MIRROR` is a local copy of the host's registry directory. Pull it first
  and push it after, so the immutability check sees every released version:

      rsync -a HOST:/var/lib/axonn-registry/public/ MIRROR/
      rsync -a --rsync-path="sudo rsync" MIRROR/ HOST:/var/lib/axonn-registry/public/

  A product adds the registry with the read key and the public key the
  release writes to `MIRROR/public_key`:

      mix hex.repo add REPO https://HOST/hex --public-key public_key --auth-key READ_KEY
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, dirs} =
      OptionParser.parse!(argv,
        strict: [registry: :string, to: :string, name: :string, private_key: :string]
      )

    if opts[:registry] != "private",
      do: Mix.raise("only --registry private is implemented")

    if dirs == [], do: Mix.raise("name at least one package directory")

    written =
      Ops.PrivateRegistry.release!(dirs, Keyword.fetch!(opts, :to),
        name: Keyword.fetch!(opts, :name),
        private_key: Keyword.fetch!(opts, :private_key)
      )

    Enum.each(written, &Mix.shell().info("released #{Path.rootname(&1)}"))
  end
end
