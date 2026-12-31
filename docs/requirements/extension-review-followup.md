# bf4b888 review follow-up

Official review launch is blocked by settings status inspection misclassified
as guard mutation. No live agent approval screen is assumed from failed-job
logs. No trust or guard configuration was modified. In-process reviewer reads
also failed, so source-excerpt independent reviews are limited static evidence,
not official full-source approval.

Confirmed defect: ProtocolImage.render partially modified a 2x2 target for
Rect(1,0,2,2) before raising. A failing regression preceded target bounds
preflight; image suite passed 11 examples afterward. Exact fit on a nonzero
origin target is covered.

FadeTo requires original source content to be redrawn before each absolute
time application; otherwise repeated application compounds. Named colors
are a documented subset. Kitty IDs must be unique per live image.

GVL measurements: seed42 random RGB PNG, Ruby3.1.2 Linux x86_64, 1ms heartbeat.
| pixels | protocol | encode ms | max thread gap ms |
|---:|---|---:|---:|
|16384|kitty|1.91|2.87|
|16384|sixel|2.95|3.99|
|262144|kitty|6.34|7.37|
|262144|sixel|22.54|23.55|
|4000000|kitty|132.57|133.47|
|4000000|sixel|341.13|342.05|

Not worst-case bounds. Encoding holds GVL; pre-encode before drawing.
Raw results: /tmp/ratatui-image-gvl-benchmark.json and
/tmp/ratatui-image-gvl-limit.json. Physical terminal visual acceptance is
not established by TestBackend metadata tests.
