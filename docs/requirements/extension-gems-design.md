# extension-gems: ratatui 계열 추가 라이브러리를 Ruby 확장 gem으로 배포한다

Contract: `docs/requirements/extension-gems.allium`.

## 결정

2026-12-30 사용자 확인. 저장소는 분리하지 않고 이 repo의 모노레포로 묶는다.

| 선택 | 결�� | 이유 |
|------|------|------|
| 7개 별도 repo | 기각 | 소유 주체가 같고 core 릴리스와 lockstep이 필요하며 native CI(~50 빌드)가 N배로 늘어난다 |
| 단일 gem 병합 | 기각 | 모든 사용자가 원하지 않는 크레이트를 내려받는다. `ratatui-image`의 `chafa`/`ratatui-interact`의 `arboard`는 시스템 의존이라 분리해야 한다 |
| 이 repo 내 모노레포 (선택) | 채택 | gem별 독립 배포·의존성 격리, 공유 CI와 Cargo.lock, 확장 seam의 동시 릴리스 |

## 왜 native 확장 gem을 여러 개로 못 나누는가

Rust 타입은 `.so` 경계를 넘지 않는다. `ratatui-rb`의 `render_to_frame`(`ext/ratatui_rb/src/widgets.rs`)은 자기 `.so` 안의 타입만 인식하는 닫힌 체인이다. 그래서:

- native gem을 하나씩 만들면 각 gem이 `ratatui-core`/`magnus`/`rb-sys`를 다시 링크한다(기본 비용이 gem마다 duplication).
- 게다가 `ratatui-core`의 `Frame`은 버퍼를 공개하지 않으므로 외부 gem이 그림을 그릴 방법이 없다 → **코어에 seam이 먼저 필요하다**.

Seam은 Ruby 수준에서 낸다. `Frame#set_cell`, `Frame#set_string`, `Frame#content`가 있으면 순수 Ruby 확장 gem은 네이티브 확장 없이 동작한다.

## 분류

| 대상 crate | 버전 | 방식 | 이유 |
|-----------|------|------|------|
| ratatui-spinner | 0.4.18 | 순수 Ruby | 프레임 로직만 있음. `publish=false`라 vendored 소스 기준 |
| ratatui-textarea | 0.9.5 | 순수 Ruby | 편집 상태기계. `ratatui-core 0.1.1`/`ratatui-widgets 0.3.1`로 현재 lock과 정확히 일치 |
| tui-widgets | 0.7.12 | 순수 Ruby | 11개 위젯. `tui-scrollbar`/`tui-bar-graph`는 이미 바인딩된 core `Scrollbar`/`BarChart`와 중복이므로 제외 |
| ratatui-interact | 0.5.4 | 순수 Ruby | focus/mouse 상태기계. optional `arboard`(X11/Wayland)는 기본 off |
| tachyonfx | 0.25.3 | native | 전체 버퍼 연산이라 처리량이 핵심. `ratatui-core ^0.1.2`라 lock bump 필요 |
| ratatui-image | 13.0.0-rc.4 | native | kitty/sixel 프로토콜과 이미지 디코딩. default codec 전체가 222MB 컴파일 코드 → png/jpeg만 켠다 |
| ratatui-table | 0.2.1 | 보류 | upstream README가 "core Table의 실험적 대체"라 같은 이름 API를 늘리지 않는다 |

## 바이너리 크기 (2026-12-30 실측, Linux x86_64, release)

| 항목 | 값 |
|------|-----|
| 현재 `ratatui-rb` 확장 `.so` (debug=0) | 3.91 MB / strip 후 3.07 MB |
| CI 산출물 (debug=1, Linux 심볼 내장) | 34.98 MB (strip 후 3.07 MB) |
| macOS `.dylib` | 1.93 MB (dSYM 별도) |
| ratatui-spinner 실측 추가분 | +0.1~0.3 MB 추정 |
| ratatui-textarea 실측 추가분 | +0.29 MB |
| tachyonfx 실측 추가분 | +0.40 MB |
| tui-widgets / interact 실측 추가분 | +0.1~0.4 MB / +0.3~1 MB 추정 |
| ratatui-image (codec 축소 전) | +1~4 MB (default codec면 그보다 큼) |

순수 Ruby 확장 gem은 native 바이너리를 키우지 않는다(0 KB). native gem은 gem마다 기본 비용 3.07 MB(stripped)가 다시 들어간다.

## 구현 순서

1. `ratatui-rb` 0.6.0: seam 추가 (`Frame#set_cell`, `Frame#set_string`, `Frame#content`)
2. `gems/ratatui-spinner` — seam 검증용 최소 gem
3. `gems/ratatui-textarea`
4. `gems/ratatui-tui-widgets`
5. `gems/ratatui-interact`
6. `gems/ratatui-tachyonfx` (native)
7. `gems/ratatui-image` (native)

## Promise ledger

| Requirement | Task |
|-------------|------|
| REQ-EXT-1 frame cell write | 1 |
| REQ-EXT-2 frame string write | 1 |
| REQ-EXT-3 frame content read | 1 |
| REQ-EXT-4 extension gem package | 2 |
| REQ-EXT-5 extension license | 2 |

## Verification

`spec/frame_buffer_spec.rb`가 seam의 쓰기와 읽기를 검증한다. `gems/ratatui-spinner`은 자체 스펙에서 프레임에 그려진 기호를 확인한다. 크기 측정은 `/workspaces/vtermrs-build/probes`의 cargo 프로브로 반복한다.
