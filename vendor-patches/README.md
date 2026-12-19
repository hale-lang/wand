# vendor-patches

Patches wand carries over its pinned dependencies until they land upstream.
`hale fetch` clones each dependency into `vendor/<name>/` at the pinned
revision; after it, every `<dep>-<what>.patch` here is applied to
`vendor/<dep>`:

```sh
for p in vendor-patches/*.patch; do git -C "vendor/$(basename "$p" | cut -d- -f1)" apply "$PWD/$p"; done
```

CI does the same. When a patch is merged upstream, bump the revision in
`hale.toml` and delete the patch.

None is carried now. The last, a vault slot for the Postgres driver's
password, landed in pond as `546ea2c`.
