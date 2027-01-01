# extension-gems: ratatui 계열 추가 라이브러리를 Ruby 확장 gem으로 배포한다

Contract: `docs/requirements/extension-gems.allium`.
Native bridge contract: `docs/requirements/native-extension-bridge.allium`.

## 결정

2026-12-30 사용자 확인. 저장소는 분리하지 않고 이 repo의 모노레포로 묶는다.

| 선택 | 결과 | 이유 |
|------|------|------|
| 7개 별도 repo | 기각 | 소유 주체가 같고 core 릴리스와 lockstep이 필요하며 native CI(~50 빌드)가 N배로 늘어난다 |
| 단일 gem 병합 | 기각 | 모든 사용자가 원하지 않는 크레이트를 내려받는다. `ratatui-image`의 `chafa`/`ratatui-interact`의 `arboard`는 시스템 의존이라 분리해야 한다 |
| 이 repo 내 모노레포 (선택) | 채택 | gem별 독립 배포·의존성 격리, 공유 CI와 Cargo.lock, 확장 seam의 동시 릴리스 |

## 왜 native 확장 gem을 여러 개로 못 나누는가

Rust 타입은 `.so` 경계를 넘지 않는다. `ratatui-rb`의 `render_to_frame`(`ext/ratatui_rb/src/widgets.rs`)은 자기 `.so` 안에서 아는 타입만 분기하는 닫힌 체인이라, Ruby 쪽 확장 객체가 Rust 쪽 렌더링 경로를 탈 수 없다. 그래서:

- native gem을 하나씩 만들면 각 gem이 `ratatui-core`/`magnus`/`rb-sys`를 다시 링크한다.
- 그래서 **코어에 seam이 먼저 필요하다**.

Seam은 Ruby 수준에서 낸다. `Frame#set_cell`, `Frame#set_string`, `Frame#content`가 있으면 순수 Ruby 확장 gem은 네이티브 확장 없이 동작한다.

> 정정(2026-12-31): 이전 판의 "ratatui-core의 `Frame`은 버퍼를 공개하지 않는다"는 서술은 틀렸다. `ratatui-core` 0.1.1의 `Frame`은 `pub const fn buffer_mut`로 버퍼에 접근할 수 있다. seam이 필요한 이유는 버퍼 접근 부재가 아니라, **Rust 쪽 `render_to_frame`의 타입 dispatch가 닫혀 있어** Ruby 객체가 그 경로를 탈 수 없다는 점이다. seam은 그 쓰기 경로를 Ruby로 옮긴다.

## 분류

| 대상 crate | 버전 | 방식 | 상태 | 이유 |
|-----------|------|------|------|------|
| ratatui-spinner | 0.4.18 | 순수 Ruby | 구현 완료 | 프레임 로직만 있음. `publish=false`라 vendored 소스 기준 |
| ratatui-textarea | 0.9.5 | 순수 Ruby | 구현 완료 | 편집 상태기계. `ratatui-core 0.1.1`/`ratatui-widgets 0.3.1`로 현재 lock과 정확히 일치 |
| tui-widgets | 0.7.12 | 순수 Ruby | 초기 subset 8개 구현 | `tui-scrollbar`/`tui-bar-graph`는 이미 바인딩된 core `Scrollbar`/`BarChart`와 중복이므로 제외. Card/Popup/Equalizer/BoxChar/BigText/TextPrompt/ScrollView/QRCode 제공 |
| ratatui-interact | 0.5.4 | 순수 Ruby | 구현 완료(계층) | focus/mouse 상태기계. optional `arboard`(X11/Wayland)는 기본 off |
| tachyonfx | 0.25.3 | native | FadeTo 초기 subset 구현 | gem-local Cargo workspace; 값 기반 연동, core lock 변경 불필요 |
| ratatui-image | 13.0.0-rc.4 | native | PNG/JPEG Kitty/Sixel 초기 subset 구현 | core 0.6.0 메타데이터 seam 필요; gem-local workspace |
| ratatui-table | 0.2.1 | 보류 | 평가 완료 | upstream README가 "core Table의 실험적 대체"라 같은 이름 API를 늘리지 않는다 |

### ratatui-table 평가 (RB35)

upstream 저장소는 `ratatui/ratatui-table`, 설명은 "An experimental evolution of Ratatui's built-in Table widget"다.

- 0.1.0은 ratatui의 Table을 특정 커밋에서 그대로 떼어낸 기준선이고, 0.2.x부터 border·selection·marking 등 실험을 얹는다.
- upstream 스스로 "This crate is an opt-in development path for the built-in widget, not a competing Table design"라고 밝힌다. 실험이 성공하면 Ratatui가 re-export 경로를 제공할 것이고, 현재 그런 경로는 없다.
- 1.0 전이므로 minor 버전에서 breaking change가 가능하다.

결론: **포팅하지 않는다.** `ratatui-rb`는 이미 core `Table`을 바인딩하고 있고, 실험 API를 그대로 옮기면 같은 목적을 두 개의 Table로 나누게 된다. upstream이 1.0에 닿거나 실험이 core로 흡수되면 그때 core 바인딩으로 따라간다.

## 바이너리 크기 (2026-12-30 실측, Linux x86_64, release)

### core 확장 `.so` 실측

| 항목 | 값 |
|------|-----|
| `ratatui-rb` 확장 `.so` (debug=0) | 4,097,120 bytes (3.91 MiB) |
| 위 `.so` strip 후 | 3,219,936 bytes (3.07 MiB) |
| CI 산출물 (debug=1, Linux 심볼 내장) | 34,982,744 bytes |
| 위 strip 후 | 3,220,168 bytes (3.07 MiB) |

macOS 번들 1,929,504 bytes는 다른 플랫폼·다른 버전의 산출물이므로 위 표와 비교 대상이 아니다.

### 확장 gem이 늘리는 크기

| 확장 | 설치 크기 증가 | 비고 |
|------|----------------|------|
| `ratatui-spinner` | 0 bytes | 순수 Ruby. native 바이너리를 건드리지 않는다 |
| `ratatui-textarea` | 0 bytes | 순수 Ruby |
| `ratatui-tui-widgets` | 0 bytes | 순수 Ruby |
| `ratatui-interact` | 0 bytes | 순수 Ruby |
| `ratatui-tachyonfx` | 별도 `.so` 크기 | native. 아래 프로브 참고 |
| `ratatui-image` | 별도 `.so` 크기 + 코덱 | native. png/jpeg만 켠다 |

> 정정(2026-12-31): 이전 판의 "native gem은 gem마다 기본 비용 3.07 MB가 다시 들어간다"는 말은 근거가 없어 철회한다. native gem의 비용은 **그 gem이 링크한 결과물의 크기**이며, 무엇을 링크하느냐에 따라 달라진다. Cargo.lock를 공유한다는 사실만으로 두 `.so` 사이에 안정된 Rust ABI가 생기지도 않는다.

### 대표 프로브 (완전한 gem 측정이 아니다)

`/workspaces/vtermrs-build/probes`의 cargo 프로브. 각각 자기 자신만 담은 `.so`이고 strip 후 크기다.

| 프로브 | strip 후 크기 |
|--------|--------------|
| 빈 확장 | 313,224 bytes |
| textarea 렌더/편집 API | 607,768 bytes |
| tachyonfx HSL 효과 1종 | 736,536 bytes |

이 숫자는 **완전한 gem 바인딩 비용이 아니다**. 프로브는 최소 API만 노출한 자체 포함 `.so`이며, 실제 gem의 바인딩 표면과 링크 대상에 따라 크기가 달라진다. rlib 합계는 중간 산출물이라 설치 후 크기 증가의 근거로 쓸 수 없다.

> 철회: 이전에 제시한 "전체 합산 4~4.5 MB" 추정은 근거가 없어 철회한다.

## native 확장 브리지 (tachyonfx, ratatui-image)

native gem은 두 `.so` 사이에 Rust 타입을 공유할 수 없다. 따라서 브리지는 **값 기반**으로만 만든다.

- gem이 쓰는 입력: Ruby의 기본 타입(`Integer`, `Float`, `String`, `Array`, `Hash`)과 JSON 직렬화 가능한 값.
- gem이 내보내는 출력: `String`(예: kitty/sixel 바이트), `Array<Array<...>>`(셀 그리드), `Hash`.
- `TypedData`를 Ruby 객체로 넘기지 않는다. 넘기면 두 `.so`가 서로 다른 `ratatui-core` 타입을 같은 포인터로 해석하게 된다.
- 계약: `docs/requirements/native-extension-bridge.allium`.

## 구현 순서와 상태

| 순서 | 대상 | 상태 | 커밋 |
|------|------|------|------|
| 1 | `ratatui-rb` 0.6.0: seam 추가 (`Frame#set_cell`, `Frame#set_string`, `Frame#content`) | 완료 | `19b2829` |
| 2 | `gems/ratatui-spinner` — seam 검증용 최소 gem | 완료 | `2f1a34f` |
| 3 | `gems/ratatui-textarea` | 완료 | `5110b10` |
| 4 | `gems/ratatui-tui-widgets` (Card/Popup/Equalizer/BoxChar/BigText) | 완료 | `2a7e296`, `b4eec0b`, `21694d9` |
| 5 | `gems/ratatui-interact` (focus/mouse 계층) | 완료 | `85d8fbb` |
| - | 리뷰 지적 수정 (seam 별칭, 경계, 선택, 너비, 동일성) | 완료 | `597c320`, `9ddf78c`, `8a75b44` |
| 6 | `gems/ratatui-tachyonfx` (native) | 초기 FadeTo 구현, 리뷰 보완 중 | `d892582`, `84d5810` |
| 7 | `gems/ratatui-image` (native) | 초기 PNG/JPEG Kitty/Sixel 구현, 리뷰 보완 중 | `7fe6ef0`, `88640d9` |

## Promise ledger

| Requirement | Task |
|-------------|------|
| REQ-EXT-1 frame cell write | 1 |
| REQ-EXT-2 frame string write | 1 |
| REQ-EXT-3 frame content read | 1 |
| REQ-EXT-4 extension gem package | 2 |
| REQ-EXT-5 extension license | 2 |
| REQ-EXT-6 pure Ruby extension suite | 2~5 |
| REQ-EXT-7 native extension bridge | 6~7 |

## Verification

seam은 `spec/extension_seam_spec.rb`가 쓰기와 읽기를 검증한다. 각 확장 gem은 자체 스펙에서 프레임에 그려진 기호를 확인한다.

- `gems/ratatui-spinner`: 9 examples
- `gems/ratatui-textarea`: 43 examples
- `gems/ratatui-tui-widgets`: 42 examples
- `gems/ratatui-interact`: 32 examples

크기 측정은 `/workspaces/vtermrs-build/probes`의 cargo 프로브로 반복한다. 프로브 수치는 참고치이며 gem의 최종 크기 근거로 쓰지 않는다.
