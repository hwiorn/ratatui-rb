# Extension native size report

Measured on the existing neb-cloud Linux x86_64 instance with Ruby 3.1.2,
release profile, using newly built source gems installed in a fresh temporary
GEM_HOME. These are initial binding surfaces, not full upstream ports.

| Installed extension | Installed .so bytes | Copy after strip, bytes |
|---|---:|---:|
| ratatui-rb 0.6.0 including Cell diff metadata | 3,974,664 | 3,193,088 |
| ratatui-image 0.1.0 (PNG/JPEG Kitty/Sixel encode + packet bridge) | 1,724,504 | 1,381,016 |
| ratatui-tachyonfx 0.1.0 (foreground FadeTo) | 759,136 | 570,000 |

The stripped optional native extensions add 1,951,016 bytes in this build.
Together with this core artifact, their stripped .so files total 5,144,104
bytes. This excludes Ruby source, gem metadata, shared-library dependencies,
build caches, and debug symbols. It is not a prediction for additional effects,
codecs or platforms. Pure Ruby extension gems add no native .so file, but do
add installed Ruby source/dependencies (including rqrcode).

Procedure: build source gems; install core and optional native gems with
`CARGO_BUILD_JOBS=1 gem install --local --ignore-dependencies --install-dir`
in an isolated temporary directory; run installed-gem Frame metadata and
fade smoke tests from /tmp; stat installed libraries; copy each .so to another
temporary file; strip the copy; stat again. No installed artifact was stripped
in place. Installation logs: /tmp/render-core-install.log and RubyGems
extension gem_make.out under the temporary GEM_HOME recorded in
/tmp/ratatui-render-install-path.

## Current acceptance evidence

- Core: 611 examples, 0 failures, 2 pending (root-only inaccessible-file cases).
- Core type checks: script/check-types, 11 examples, 0 failures, TYPES OK.
- Spinner 9, textarea 43, tui-widgets 67, interact 47, tachyonfx 5,
  image 9 examples, each with zero failures at last invocation.
- RBS validation and strict gem builds have passed for all six extension gems.
- Source installation and real core Frame metadata integration passed outside
  the source checkout; no Rust pointers cross between shared objects.

## Remaining acceptance gaps

- No physical Kitty/Sixel terminal visual acceptance; TestBackend cannot prove
  pixel placement, font metrics, or terminal lifecycle behavior.
- Image decoding/encoding currently holds the GVL. Resource limits are present,
  but worst-case latency and concurrent application responsiveness are not yet
  measured. Large work should not be treated as nonblocking.
- API subsets: one tachyonfx effect; static image geometry; original minimal
  widgets/controls rather than full upstream API parity.
- Formal board reviews remain pending; no release or publication is authorized.
