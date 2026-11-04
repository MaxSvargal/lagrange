## 1. Storage images

- [x] 1.1 Write the image's fstab line with no fsck pass before the mount; verify `deployment/FR-006/S3`; oracle: `test/storage_image_fstab_test.exs` in `lagrange_host` rewrites an old `0 2` line once and a second run changes nothing.

## 2. Slices

- [x] 2.1 Drop `Delegate=` from the product and sandbox slice templates; verify `deployment/FR-006/S3`; oracle: `test/product_slices_test.exs` in `lagrange_host` finds no `Delegate` setting in either rendered slice.
