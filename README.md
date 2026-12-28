# 어둠의 성당: 최후의 밤

세로 화면 다크 고딕 서바이벌 로그라이트. Godot 4.7.2 (GL Compatibility), GDScript.
기획서는 `docs/game-design.md`에 있다. 기획서와 달리 철퇴는 아이템이 아니라 주인공의 기본 근거리 공격이다.
무기 칸을 차지하지 않고 레벨이 오르면 함께 강해진다 (`db.gd`의 `MELEE`).
아이템 무기는 원거리 마법 4종(화염구·연쇄 번개·서리 파편·유성)을 더해 모두 15종이고,
레벨업 카드에는 근거리(방패·채찍·랜턴·종)와 원거리가 반반씩 나온다.

## 실행

Godot 4.7.2에서 `project.godot`을 열고 F5. 명령줄에서는 `godot --path .`

- 이동: 화면 드래그 / WASD / 방향키 / 패드
- 일시정지: ESC · P · 오른쪽 위 버튼

## 구조

| 위치 | 내용 |
| --- | --- |
| `scripts/autoload/db.gd` | **모든 수치와 문구.** 무기·유물·몬스터·보스·챕터·뽑기 확률·금화와 영구 강화. 밸런스는 여기만 고치면 된다 |
| `scripts/game/` | 전투. `game.gd`가 `tick(dt)`로 전체를 굴린다. 무기는 `arsenal.gd`, 보스 패턴은 `boss_brain.gd`, 예고 모양대로 솟는 번개·불·얼음은 `eruptions.gd` |
| `shaders/` | 셰이더. 개체마다 다른 값은 `instance uniform` 말고 `self_modulate`로 넘긴다. GL Compatibility에서는 16개까지만 안전하고, 넘으면 폰에서 그림이 깨진다 |
| `scripts/ui/` | HUD와 메뉴 화면 |
| `scripts/autoload/` | `save.gd` 저장·뽑기, `sfx.gd` 소리, `art.gd` 그림 로더 |
| `scripts/debug/` | 자동 플레이 봇, 규칙 테스트, 화면 순회 |
| `art_source/sheets/` | 원본 에셋 시트 (Godot은 무시) |
| `tools/slice_sheets.py` | 시트 → 투명 PNG + `manifest.json` |
| `tools/rig_hero.py` | 주인공 그림을 상체·허벅지·정강이·발·철퇴로 분리 → `assets/sprites/hero/rig` |
| `tools/make_spells.py` | 화염구·번개·서리·유성의 그림과 아이콘, 보스의 불길과 가시 → `assets/sprites/spells`, `icons` |
| `tools/make_whip.py` | 가시 채찍 그림을 곧게 편 띠와 장미 꽃잎 → `weapons/whip_lash`, `effects/petal_*` |
| `tools/animate_foes.py` | 몬스터·엘리트·보스·럭키 몬스터 그림을 관절로 나눠 걷기·공격·쓰러짐 프레임으로 굽는다 → `assets/sprites/foes`. 관절 좌표는 이 파일과 `giants.py`, 움직임 계산은 `foe_motion.py` |
| `tools/make_audio.py` | 효과음 46종과 BGM 7곡 합성 |

## 재화와 영구 강화

- **금화**: 적·상자·보스가 떨어뜨리고, 주워야 들어온다. 타이틀이나 결과 화면의 **능력 강화**에서 능력치 12종을 영구히 올린다.
- **영혼석**: 처치·사망·클리어 보상. 스킨 뽑기에만 쓴다.
- **럭키 몬스터**: 챕터마다 10% 확률로 행운 두꺼비·무덤 하이에나·교활한 족제비 중 하나가 나타나 12초 동안 도망 다닌다. 맞으면 금화를 흘리고, 잡으면 금화 20개와 수정(레벨 1 상승)을 남긴다. 확률과 보상은 `db.gd`의 `LUCKY`, 종류별 체력·속도는 `LUCKY_KINDS`에서 고친다. 행운이 오르면 더 자주 나온다. 달리기는 `foes/lucky`, 나머지 자세와 효과는 `sprites/lucky`의 그림을 쓴다.
- 금화 양은 `db.gd`의 `GOLD`, 강화 수치와 값은 `UPGRADES`·`UPGRADE_GROWTH`에서 고친다.
- 봇에 `--upgrades=5`를 붙이면 모든 강화를 5단계까지 산 상태로 플레이한다.

에셋을 다시 만들 때 (Python 3, numpy · scipy · opencv-python · Pillow):

```
python tools/slice_sheets.py [--only hero,boss]
python tools/rig_hero.py                       # 시트를 다시 자른 뒤에는 이 넷을 순서대로 꼭 실행
python tools/make_spells.py
python tools/make_whip.py
python tools/animate_foes.py [--only ch1/ash_wolf,boss/] [--workers 4]
python tools/make_audio.py [bgm_ch1 fx ...]
godot --headless --path . --import
```

## 테스트

디버그 실행에서만 동작한다. `--profile`은 실제 저장 파일을 건드리지 않으려고 반드시 필요하다.

```
# 규칙 테스트 (그룹: gacha, build, save, content, input, flow, hero, upgrade, foes, lucky, blows, dodge, whip)
godot --headless --path . -- --test=all --profile=C:/tmp/test.json

# 봇이 한 판을 빠르게 플레이하고 15초마다 상태를 출력
godot --headless --fixed-fps 60 --path . -- --autoplay --steps=60 --seed=1 --until=1500 --profile=C:/tmp/bot.json

# 챕터마다 40초에 럭키 몬스터를 꼭 나오게 하고, 잡았는지 출력 (--kind=toad|hyena|weasel 로 종류 고정, --shy 로 안 잡히게)
godot --headless --fixed-fps 60 --path . -- --autoplay --steps=60 --lucky=40 --until=300 --profile=C:/tmp/bot.json

# 챕터 5를 무적으로 보면서 20초마다 스크린샷 (폴더는 미리 만들어 둘 것)
godot --path . -- --autoplay --chapter=5 --god --shots=C:/tmp/shots --profile=C:/tmp/bot.json

# 주인공의 걷기·공격 동작을 프레임별로 펼친 그림 한 장
godot --path . -- --hero=C:/tmp/hero.png --skins=default,rose --show=side,front,strike,run --profile=C:/tmp/bot.json

# 적의 걷기·공격·쓰러짐을 펼친 그림 한 장 (ch1~ch5, elite, mini, boss, lucky 또는 몬스터 이름)
godot --path . --resolution 1680x1200 -- --foes=C:/tmp/foes.png --kinds=ch1 --profile=C:/tmp/bot.json

# 보스 공격을 0.12초마다 찍은 그림 (--boss=1~5 또는 중간보스 이름, --awake 로 각성 뒤, 폴더는 미리 만들어 둘 것)
godot --path . -- --blows=C:/tmp/blows --boss=2 --moves=breath,meteors --awake --profile=C:/tmp/bot.json

# 무기 하나를 레벨별로 찍은 그림
godot --path . -- --blows=C:/tmp/blows --weapon=whip --moves=1,4,7 --every=0.034 --for=0.6 --profile=C:/tmp/bot.json

# 예고를 보고 0.3초·0.45초 뒤에 움직이는 사람이 보스 공격을 얼마나 맞는지 측정
godot --headless --path . -- --dodge=1 --awake --rounds=30 --profile=C:/tmp/bot.json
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
