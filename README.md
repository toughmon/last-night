# 어둠의 성당: 최후의 밤

세로 화면 다크 고딕 서바이벌 로그라이트. Godot 4.7.2 (GL Compatibility), GDScript.
기획서는 `docs/game-design.md`에 있다.

## 실행

Godot 4.7.2에서 `project.godot`을 열고 F5. 명령줄에서는 `godot --path .`

- 이동: 화면 드래그 / WASD / 방향키 / 패드
- 일시정지: ESC · P · 오른쪽 위 버튼

## 구조

| 위치 | 내용 |
| --- | --- |
| `scripts/autoload/db.gd` | **모든 수치와 문구.** 무기·유물·몬스터·보스·챕터·뽑기 확률. 밸런스는 여기만 고치면 된다 |
| `scripts/game/` | 전투. `game.gd`가 `tick(dt)`로 전체를 굴린다. 무기는 `arsenal.gd`, 보스 패턴은 `boss_brain.gd` |
| `scripts/ui/` | HUD와 메뉴 화면 |
| `scripts/autoload/` | `save.gd` 저장·뽑기, `sfx.gd` 소리, `art.gd` 그림 로더 |
| `scripts/debug/` | 자동 플레이 봇, 규칙 테스트, 화면 순회 |
| `art_source/sheets/` | 원본 에셋 시트 (Godot은 무시) |
| `tools/slice_sheets.py` | 시트 → 투명 PNG + `manifest.json` |
| `tools/make_audio.py` | 효과음 39종과 BGM 7곡 합성 |

에셋을 다시 만들 때 (Python 3, numpy · scipy · opencv-python · Pillow):

```
python tools/slice_sheets.py [--only hero,boss]
python tools/make_audio.py [bgm_ch1 fx ...]
godot --headless --path . --import
```

## 테스트

디버그 실행에서만 동작한다. `--profile`은 실제 저장 파일을 건드리지 않으려고 반드시 필요하다.

```
# 규칙 테스트 (그룹: gacha, build, save, content, input, flow)
godot --headless --path . -- --test=all --profile=C:/tmp/test.json

# 봇이 한 판을 빠르게 플레이하고 15초마다 상태를 출력
godot --headless --fixed-fps 60 --path . -- --autoplay --steps=60 --seed=1 --until=1500 --profile=C:/tmp/bot.json

# 챕터 5를 무적으로 보면서 20초마다 스크린샷 (폴더는 미리 만들어 둘 것)
godot --path . -- --autoplay --chapter=5 --god --shots=C:/tmp/shots --profile=C:/tmp/bot.json
```

## 내보내기

`export_presets.cfg`에 Android · Windows · Web 프리셋이 있다.

```
godot --headless --path . --export-debug Android
```

Windows와 Web은 에디터의 **편집기 → 내보내기 템플릿 관리**에서 4.7.2 템플릿을 먼저 받아야 한다.
스토어에 올리기 전에는 패키지 이름(`com.lastnight.darkcathedral`)과 릴리스 서명 키를 정해야 한다.

## 글꼴

나눔명조, 송명 — SIL Open Font License. 전문은 `assets/fonts/`에 있다.
