# lagrange_canvas usage rules

A design document with a person's canvas edits applied, without a DOM.

- Apply edits with `LagrangeCanvas.Fold`: in `seq` order, a reversal cancels
  the rows it names, and the last `kind: :document` edit becomes the new
  base.
- Check what an edit may say with `LagrangeCanvas.Vocabulary.check/2` and
  reduce a recorded value with `LagrangeCanvas.Vocabulary.reduce/2` before
  folding it.
- `LagrangeCanvas.Fold.ClassExpression` gives the Tailwind class for a style
  edit, or `:inline` when no class expresses it exactly.
- Elements are found by the identity the frame stamped, counted in tokenizer
  order by `LagrangeCanvas.Fold.Scanner`. Never address an element by a CSS
  selector or a position you computed elsewhere.
- The vocabulary and the identity count have a second half in the in-frame
  editor and the inspector. Change both sides together.
- The library reads no application environment and keeps no state.
