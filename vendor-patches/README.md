# vendor-patches

Patches wand carries over its pinned dependencies until they land upstream.
`hale fetch` clones each dependency into `vendor/<name>/` at the pinned
revision; after it, apply every patch here:

```sh
git -C vendor/pond apply ../../vendor-patches/pond-pq-vault.patch
```

CI does the same. When a patch is merged upstream, bump the revision in
`hale.toml` and delete the patch.

- `pond-pq-vault.patch`: the Postgres connection takes `vault`, the name of
  a `std::secret` vault entry holding the password, and reveals it into the
  SCRAM exchange in the one statement that uses it, so a password is never
  a value the program holds. The hale toolchain's own copy of the driver
  has the same. Pull request to open against `hale-lang/pond`.
