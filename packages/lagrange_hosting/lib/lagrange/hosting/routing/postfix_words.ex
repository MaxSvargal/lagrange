defmodule Lagrange.Hosting.Routing.PostfixWords do
  @moduledoc """
  The curated postfix vocabulary the label walk draws on.

  When a project's slug is already held, the walk tries `<slug>-<word>` for
  words from this list, in an order seeded by the project id. The list is the
  difference between a second project named `Dashboard` being addressed at
  `dashboard-harbor` instead of `dashboard-4f2a9c1e`.

  Hand-curated here, not vendored: external lists lack a redistribution
  licence and carry brands or surnames, and every word here reaches a
  customer's public hostname.

  Every entry is: a valid DNS label for a `:derived` hostname (so not in the
  reserved set); not six hexadecimal characters, so appending it can never
  produce a label `Lagrange.Hosting.Routing.Label` would refuse; unique within the list;
  and a plain adjective or concrete noun, no brand or person's name.

  The list is alphabetical so a human can audit it; the walk permutes it per
  project, so the order otherwise carries no meaning.
  """

  @adjectives ~w(
    amber azure brisk bright calm candid cheery clever cobalt cosmic
    crimson crisp curious daring deft dusty eager easy electric emerald
    fancy fearless fleet fluent fond frosty gallant gentle gilded glad
    gleaming golden graceful grand happy hardy hazel honest humble indigo
    ivory jade jolly joyful keen kind lively lucid lucky lunar
    mellow merry mighty mild misty modest nimble noble olive opal
    patient plucky polar prime proud quick quiet radiant rapid ruby
    rustic sage sapphire scarlet serene sharp shiny silent silver simple
    sleek smooth snowy solar sonic spry stellar sterling sturdy sunny
    swift teal tidy topaz tranquil trusty twilight valiant velvet vivid
    warm wild winter wise witty zesty
  )

  @nouns ~w(
    anchor aspen atlas badger beacon birch bridge brook cabin canyon
    cascade castle cedar cobble comet compass cottage cove cypress delta
    dune ember falcon fjord forge garden glacier grove harbor heron
    hollow island juniper kettle ladder lagoon lantern lighthouse maple marble
    market meadow mill mosaic nest orbit orchard otter pebble pier
    pillar pocket prairie prism quarry quill reef ribbon ridge river
    sail satchel savanna shelter signal spindle station summit thicket tundra
    tunnel valley vault wagon wharf willow window yard zenith
  )

  @words Enum.sort(@adjectives ++ @nouns)

  @doc """
  Every postfix word, alphabetically.
  """
  @spec words() :: [String.t()]
  def words, do: @words

  @doc """
  How many words the list holds.

  Read by the walk's bound rather than computed there, so adding words can't
  silently widen the number of round-trips an unlucky allocation makes.
  """
  @spec count() :: pos_integer()
  def count, do: length(@words)
end
