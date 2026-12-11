# vendor-patches

Patches wand carries over its pinned dependencies until they land upstream.
`hale fetch` clones each dependency into `vendor/<name>/` at the pinned
revision; after it, apply every patch here:

```sh
git -C vendor/pond apply ../../vendor-patches/pond-nats-ca.patch
```

CI does the same. When a patch is merged upstream, bump the revision in
`hale.toml` and delete the patch.

- `pond-nats-ca.patch`: the NATS client reads a `?ca=<pem>` query on the
  URL (as the hale toolchain writes nerves URLs), keeps it as `ca_file`,
  strips it before host and port are parsed, and verifies the TLS upgrade
  against it. Pull request to open against `hale-lang/pond`.
