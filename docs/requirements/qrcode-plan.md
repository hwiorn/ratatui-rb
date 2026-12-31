# RB38 QRCode plan
Allium: `docs/requirements/qrcode.allium`

Use rqrcode (pure Ruby, maintained encoder) rather than implementing QR encoding. A lazy require limits dependency activation to QRCode construction. rqrcode becomes a declared runtime dependency; no image export API needed. Single terminal cell per module; a four-module quiet zone is mandatory. Width is not scaled independently of height: caller must supply a sufficiently large area. Document terminal cell aspect-ratio limitation.

TDD: missing class tests for reference encoder matrix, copied output, quiet zone, insufficient area atomicity, offset clipping and Frame rendering. Then encoder integration, signatures, packaging and full gem suite.
