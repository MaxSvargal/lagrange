## D1: fill the record in the shared change

The payload builder sits in `Lagrange.Resource.Effects`, shared by every
resource with effects, so the fix loads missing attributes there once
instead of an `ensure_selected` on each action whose payload reads a field.
