# RB41 tachyonfx initial native slice
Allium: `docs/requirements/tachyonfx-bridge.allium`

Expose an initial FadeTo effect, not the whole tachyonfx effect catalog. Native stateless processing takes text rows, per-cell foreground RGB, destination RGB, duration and elapsed ms, recreates an effect at the requested elapsed time and returns RGB triples. Ruby adaptation snapshots symbols/styles and patches only RGB foreground through public set_cell. No native TypedData pointer sharing.

Independent gem-local Cargo workspace permits source installation without the monorepo root or core Rust build artifacts. Exact dependency resolution is gem-local; it is not an ABI mechanism. No changes to core Cargo.lock are required for this value bridge.

TDD: missing-native load error first, then final-color, initial-color, invalid dimensions/timing and real Frame application. Compile with a single cargo job on the neb instance; package/RBS/type checks follow. Installed binary size must be measured after building, not inferred from probes.

Review follow-up: preserve Reset/indexed/unsupported named foreground cells; process supported colors only and keep original coordinates. A frozen palette preserves the existing named subset, whose conventional RGB values are not queries of terminal theme colors. TDD a mixed unstyled/light_red/indexed/RGB Frame, then full native gem tests.

Verified on neb Linux x86_64 at 32793b0: core613/0/2pending, extensions196/0, RBS, types11/0 and strict packages; separate GEM_HOME installs of all seven source gems and native Frame/fade smoke passed. Logs `/tmp/ratatui-final-32793b0.log`, `/tmp/ratatui-source-32793b0.log`. Palette follow-up84d5810: tachyonfx6/0, RBS and strict package passed. Measured initial installed tachyonfx `.so`759136 bytes, stripped copy570000 bytes; details/caveats in `extension-gems-size-report.md`, not a full upstream estimate.
