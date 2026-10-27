# LagrangeCanvas

A design document with a person's canvas edits applied, without a DOM:

- `LagrangeCanvas.Fold`: applies edits to an HTML document in `seq` order.
  Reversals cancel the rows they name, and the last `kind: :document` edit
  becomes the new base. It finds each element by the identity the frame
  stamped on it, counted in tokenizer order.
- `LagrangeCanvas.Fold.Scanner`: walks the source the way the frame's tokenizer
  does, and marks each counted start tag.
- `LagrangeCanvas.Fold.ClassExpression`: the Tailwind class that expresses a
  style edit exactly, or `:inline` when no class does.
- `LagrangeCanvas.Vocabulary`: what an edit may say. It checks a property and
  its value (`check/2`) and reduces a recorded value to what the fold
  accepts (`reduce/2`).

The edits are written by `packages/canvas-editor`, the in-frame editor: the
fold reads the operations it records (move, remove, duplicate, content,
insert, reverse), addressed by the identities the frame stamped. The
inspector's `properties.js` and `stack.js` in `apps/axonn_web` hold the
other half of the vocabulary and of the identity count. A change on either
side has to be made on both.

The library reads no application environment and keeps no state.

## License

MIT. See `LICENSE`.
