# Local patch

- Source: `https://valkey.io/valkey-helm` chart `valkey` 1.1.1 (`appVersion` 9.2.2, upstream `valkey-io/valkey-helm`)
- Tracking issue: #648
- Add the standard `extraResources` key: `templates/extra-resources.yaml`, the value in `values.yaml`, and the schema property in `values.schema.json`. Nothing else differs from upstream.
