# lagrange_platform

A dependency-only compatibility package: it depends on `lagrange_kernel`,
`lagrange_billing`, `lagrange_storage` and `lagrange_resource`, so a product
that names `lagrange_platform` keeps compiling. Name those packages instead;
`mix lagrange.upgrade` makes that edit (`platform/FR-125`). The package goes
once no product names it (`expire-compat-packages-in-one-change`).
