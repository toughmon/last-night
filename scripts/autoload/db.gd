extends Node
## Every tunable number and every line of game text lives here.

const MAP_SCALE := 2.0
const MAP_SIZE := Vector2(2048, 1152) * MAP_SCALE
const BOSS_TIME := 150.0
const AWAKEN_AT := 0.4

const MAX_WEAPONS := 5
const MAX_PASSIVES := 5
const WEAPON_MAX := 6      ## level reachable by plain level-ups
const WEAPON_EVOLVED := 7  ## needs WEAPON_MAX + the paired passive
const PASSIVE_MAX := 5

const PLAYER := {hp = 100.0, speed = 215.0, pickup = 95.0, invuln = 0.55, radius = 20.0}

## The hero's own blow with the mace. Always there, not an item: it takes no
## slot and grows with the level instead. `arc` is half the angle it covers.
const MELEE := {name = "철퇴 휘두르기", icon = "icons/mace_1", dmg = 18.0, dmg_up = 2.4, cd = 1.05, reach = 125.0, reach_up = 1.4, reach_max = 170.0, arc = 1.45, knock = 160.0}

# --------------------------------------------------------------------- weapons
# Arrays are indexed by level - 1; the 7th entry is the final evolution.
# close: works around the hero. Cards offer as many close as distant weapons.
const WEAPONS := {
	fireball = {
		names = ["화염구", "쌍둥이 화염구", "지옥불 해골"], pair = "whetstone",
		desc = "가까운 적에게 화염구를 던져 터뜨린다.",
		ups = ["", "피해 증가", "폭발 범위 증가", "화염구를 하나 더 던진다", "피해 증가", "더 빠르게 던진다", "불타는 해골이 터지며 땅까지 태운다"],
		dmg = [17, 21, 25, 26, 32, 37, 64], cd = [1.05, 1.0, 0.98, 1.0, 0.92, 0.8, 0.85],
		count = [1, 1, 1, 2, 2, 2, 2], area = [66, 68, 80, 82, 86, 94, 135],
	},
	chain = {
		names = ["연쇄 번개", "갈래 번개", "폭풍의 심판"], pair = "magnet",
		desc = "번개가 적에게서 적으로 튀어 나간다.",
		ups = ["", "피해 증가", "한 번 더 튄다", "두 갈래로 뻗는다", "피해 증가", "더 자주, 더 멀리 튄다", "폭풍이 적을 꿰뚫고 마비시킨다"],
		dmg = [15, 20, 25, 26, 34, 41, 58], cd = [1.6, 1.55, 1.5, 1.5, 1.4, 1.2, 1.05],
		count = [1, 1, 1, 2, 2, 2, 3], jumps = [3, 3, 4, 4, 5, 6, 9], area = [170, 175, 180, 185, 190, 215, 250],
	},
	frost = {
		names = ["서리 파편", "서리 폭풍", "영원한 겨울"], pair = "hourglass",
		desc = "얼음 파편을 흩뿌려 꿰뚫고 느리게 한다.",
		ups = ["", "피해 증가", "파편 +1", "파편 +1, 관통 +1", "피해 증가", "파편 +1, 더 자주", "사방으로 얼음이 터지며 적을 얼린다"],
		dmg = [12, 16, 19, 22, 28, 34, 48], cd = [1.4, 1.35, 1.3, 1.25, 1.15, 1.0, 1.15],
		count = [2, 2, 3, 4, 4, 5, 14], pierce = [2, 2, 2, 3, 3, 4, 99],
	},
	meteor = {
		names = ["유성", "쌍둥이 유성", "별의 종말"], pair = "monocle",
		desc = "적이 몰린 곳에 유성을 떨어뜨린다.",
		ups = ["", "피해 증가", "떨어진 자리가 불탄다", "유성이 하나 더 떨어진다", "피해 증가", "더 자주 떨어진다", "별들이 쏟아져 전장을 불태운다"],
		dmg = [28, 37, 47, 52, 66, 82, 118], cd = [3.3, 3.2, 3.1, 3.1, 2.9, 2.5, 2.2],
		count = [1, 1, 1, 2, 2, 2, 5], area = [92, 96, 106, 110, 116, 126, 145], time = [0.0, 0.0, 1.7, 1.8, 2.0, 2.3, 2.8],
	},
	crow = {
		names = ["까마귀", "까마귀 떼", "왕관 쓴 밤의 군주"], pair = "monocle",
		desc = "까마귀가 날아가 적을 쪼아댄다.",
		ups = ["", "피해 증가", "까마귀 +1", "까마귀 +1, 관통", "더 자주 날아오른다", "까마귀 +1, 관통 증가", "모든 적을 꿰뚫는 밤의 군주"],
		dmg = [20, 27, 25, 23, 26, 28, 37], cd = [1.3, 1.25, 1.25, 1.25, 1.15, 1.1, 1.0],
		count = [1, 1, 2, 3, 3, 4, 5], pierce = [1, 1, 1, 2, 2, 3, 99],
	},
	lantern = {
		names = ["성스러운 랜턴", "날개 랜턴", "성당 랜턴"], pair = "heart", close = true,
		desc = "주위의 적을 성스러운 빛으로 태운다.",
		ups = ["", "범위 증가", "피해 증가", "더 넓고 빠르게 태운다", "피해 증가", "범위·속도 증가", "새벽빛이 적을 느리게 만든다"],
		dmg = [11, 13, 16, 18, 21, 24, 34], cd = [0.5, 0.5, 0.5, 0.44, 0.44, 0.38, 0.33],
		area = [112, 122, 130, 144, 152, 166, 225],
	},
	blood = {
		names = ["피의 병", "피의 성배", "새장 속 심장"], pair = "fangs",
		desc = "피의 병을 던져 터뜨리고 체력을 훔친다.",
		ups = ["", "피해 증가", "폭발 범위 증가", "병을 하나 더 던진다", "피해 증가", "더 자주 던진다", "심장이 고동치며 주위의 피를 빨아들인다"],
		dmg = [14, 19, 25, 31, 40, 50, 102], cd = [2.2, 2.1, 2.0, 1.95, 1.8, 1.55, 1.2],
		count = [1, 1, 1, 2, 2, 2, 1], area = [72, 76, 88, 95, 102, 112, 235], leech = [0.3, 0.3, 0.35, 0.4, 0.45, 0.5, 0.7],
	},
	whip = {
		names = ["가시 채찍", "장미 가시 채찍", "가시 왕관 채찍"], pair = "thorns", close = true,
		desc = "가까운 적 쪽으로 길게 후려친다.",
		ups = ["", "피해 증가", "사거리 증가", "앞뒤를 함께 후려친다", "피해 증가", "더 빠르고 길어진다", "크게 한 바퀴 휘둘러 둘레를 모두 후려친다"],
		dmg = [16, 20, 25, 30, 37, 45, 66], cd = [1.55, 1.5, 1.45, 1.4, 1.3, 1.15, 1.05],
		area = [205, 215, 240, 250, 262, 290, 285], count = [1, 1, 1, 2, 2, 2, 1],
	},
	scythe = {
		names = ["초승달 낫", "쌍 초승달 낫", "일식의 낫"], pair = "hourglass",
		desc = "던진 낫이 적을 베고 되돌아온다.",
		ups = ["", "피해 증가", "크기 증가", "낫을 하나 더 던진다", "피해 증가", "더 자주, 더 크게", "일식의 낫이 맴돌며 모든 것을 벤다"],
		dmg = [8, 11, 15, 19, 26, 32, 46], cd = [2.3, 2.2, 2.15, 2.1, 1.95, 1.75, 1.7],
		count = [1, 1, 1, 2, 2, 2, 3], area = [44, 46, 54, 56, 60, 68, 92],
	},
	crossbow = {
		names = ["은빛 석궁", "삼연장 석궁", "성당 발리스타"], pair = "clover",
		desc = "가장 가까운 적에게 은화살을 쏜다.",
		ups = ["", "관통 +1", "피해 증가", "화살을 세 발씩 쏜다", "관통 +1", "더 빠르게 쏜다", "전장을 꿰뚫는 거대한 화살"],
		dmg = [24, 28, 35, 26, 30, 34, 110], cd = [0.85, 0.82, 0.8, 0.9, 0.85, 0.75, 0.8],
		count = [1, 1, 1, 3, 3, 3, 1], pierce = [1, 2, 2, 2, 3, 3, 99],
	},
	holywater = {
		names = ["성수 병", "쌍 성수 향로", "황금 성수 분수"], pair = "scroll",
		desc = "성수를 뿌려 적이 밟으면 타오르게 한다.",
		ups = ["", "피해 증가", "성수 +1", "더 넓게 퍼진다", "성수 +1", "더 자주 뿌린다", "성수가 넘쳐 전장을 적신다"],
		dmg = [5, 7, 8, 11, 14, 17, 19], cd = [3.2, 3.1, 3.0, 2.85, 2.7, 2.4, 2.1],
		count = [1, 1, 2, 2, 3, 3, 4], area = [66, 70, 74, 88, 92, 98, 132], time = [2.4, 2.4, 2.6, 2.8, 3.0, 3.2, 3.8],
	},
	spear = {
		names = ["뼈 창", "쌍 뼈 창", "용 척추 랜스"], pair = "boots",
		desc = "앞쪽의 적을 향해 던져 모두 꿰뚫는다.",
		ups = ["", "피해 증가", "더 자주 던진다", "앞뒤로 던진다", "피해 증가", "더 자주 던진다", "용의 척추가 길을 연다"],
		dmg = [16, 21, 27, 34, 44, 54, 135], cd = [1.7, 1.65, 1.5, 1.5, 1.4, 1.2, 1.35],
		count = [1, 1, 1, 2, 2, 2, 1], area = [26, 26, 28, 30, 32, 34, 70],
	},
	rune = {
		names = ["번개 룬석", "폭풍 룬 무리", "천둥 왕관 룬"], pair = "magnet",
		desc = "무작위 적에게 벼락을 떨어뜨린다.",
		ups = ["", "피해 증가", "벼락 +1", "벼락 +1", "피해 증가", "벼락 +1, 더 자주", "천둥 왕관이 폭풍을 부른다"],
		dmg = [15, 20, 26, 32, 42, 52, 57], cd = [1.9, 1.85, 1.75, 1.7, 1.55, 1.35, 1.1],
		count = [1, 1, 2, 3, 3, 4, 6], area = [48, 48, 52, 56, 60, 64, 98],
	},
	shield = {
		names = ["해골 방패", "쌍 회전 방패", "뿔 해골 방패"], pair = "armor", close = true,
		desc = "방패가 주위를 돌며 적과 탄을 막는다.",
		ups = ["", "방패 +1", "피해 증가", "방패 +1", "피해 증가", "방패 +1", "뿔 방패가 적을 들이받는다"],
		dmg = [22, 25, 31, 34, 41, 47, 72], cd = [0.45, 0.45, 0.45, 0.42, 0.42, 0.4, 0.35],
		count = [2, 3, 3, 4, 4, 5, 6], area = [98, 102, 106, 114, 118, 124, 152],
	},
	bell = {
		names = ["작은 묘지 종", "쌍 청동 종", "날개 달린 성당 종"], pair = "purse", close = true,
		desc = "종소리의 파동이 적을 밀어낸다.",
		ups = ["", "피해 증가", "종소리에 적이 멈칫한다", "파동이 두 번 퍼진다", "피해 증가", "더 넓고 자주 울린다", "대성당의 종이 밤을 뒤흔든다"],
		dmg = [10, 13, 16, 19, 25, 32, 54], cd = [3.3, 3.2, 3.1, 3.0, 2.85, 2.5, 2.3],
		area = [180, 190, 205, 220, 235, 265, 345], count = [1, 1, 1, 2, 2, 2, 3], stun = [0.0, 0.0, 0.3, 0.35, 0.45, 0.55, 0.9],
	},
}

const PASSIVES := {
	boots = {name = "날개 부츠", desc = "이동 속도 +8%", stat = "speed", per = 0.08},
	armor = {name = "금 간 갑옷", desc = "받는 피해 -7%", stat = "armor", per = 0.07},
	magnet = {name = "자석", desc = "획득 범위 +30%", stat = "pickup", per = 0.30},
	hourglass = {name = "모래시계", desc = "무기 재사용 시간 -6%", stat = "haste", per = 0.06},
	whetstone = {name = "숫돌", desc = "무기 피해 +12%", stat = "might", per = 0.12},
	clover = {name = "클로버 브로치", desc = "행운 +20%, 아이템이 더 자주 나온다", stat = "luck", per = 0.20},
	purse = {name = "돈주머니", desc = "영혼석과 금화 획득 +20%", stat = "greed", per = 0.20},
	heart = {name = "철 심장 펜던트", desc = "최대 체력 +18%", stat = "vigor", per = 0.18},
	fangs = {name = "흡혈 송곳니", desc = "적 처치 시 3% 확률로 체력 회복", stat = "leech", per = 0.03},
	monocle = {name = "올빼미 눈 모노클", desc = "치명타 확률 +7%", stat = "crit", per = 0.07},
	scroll = {name = "두루마리", desc = "경험치 획득 +9%", stat = "growth", per = 0.09},
	thorns = {name = "가시 방패", desc = "부딪힌 적에게 피해를 되돌려준다", stat = "thorns", per = 12.0},
}

# --------------------------------------------------------------------- pickups
const PICKUPS := {
	chest_wood = {name = "나무 상자", scale = 0.50},
	chest_iron = {name = "철 상자", scale = 0.52},
	chest_legend = {name = "전설의 검은 상자", scale = 0.56},
	gem_small = {name = "경험의 조각", scale = 0.40},
	gem_large = {name = "경험의 결정", scale = 0.25},
	coins = {name = "금화 더미", scale = 0.38},
	chicken = {name = "구운 치킨", scale = 0.40},
	potion = {name = "회복 포션", scale = 0.42},
	magnet = {name = "자석 오브", scale = 0.42},
	bomb = {name = "폭탄", scale = 0.42},
	watch = {name = "회중시계", scale = 0.42},
	rosary = {name = "로자리오 십자가", scale = 0.42},
	crystal_toad = {name = "호박 수정", scale = 0.42},
	crystal_hyena = {name = "자수정", scale = 0.42},
	crystal_weasel = {name = "비취 수정", scale = 0.42},
}
## Random field drops: [id, weight]
const DROPS := [["coins", 40], ["potion", 22], ["chicken", 9], ["magnet", 9], ["bomb", 8], ["watch", 7], ["rosary", 5]]

# --------------------------------------------------------------------- enemies
# ai: chase | lunge | float | shoot | flock | stalk (and flee, for LUCKY_KINDS) ; on death: split | burst
const ENEMIES := {
	shadow_imp = {ch = 1, hp = 11, speed = 92, dmg = 7, r = 24, xp = 1, s = 0.34, ai = "lunge", fly = true},
	grave_serpent = {ch = 1, hp = 17, speed = 74, dmg = 8, r = 26, xp = 1, s = 0.36, ai = "chase"},
	spear_wraith = {ch = 1, hp = 15, speed = 108, dmg = 9, r = 24, xp = 1, s = 0.37, ai = "float", fly = true},
	skeleton_knight = {ch = 1, hp = 34, speed = 66, dmg = 11, r = 27, xp = 2, s = 0.41, ai = "chase"},
	plague_cultist = {ch = 1, hp = 28, speed = 62, dmg = 9, r = 25, xp = 2, s = 0.42, ai = "shoot", shot = "poison"},
	stone_gargoyle = {ch = 1, hp = 58, speed = 58, dmg = 15, r = 33, xp = 3, s = 0.46, ai = "lunge", heavy = true},

	ash_wraith = {ch = 2, hp = 15, speed = 100, dmg = 9, r = 25, xp = 1, s = 0.35, ai = "float", fly = true},
	ash_wolf = {ch = 2, hp = 16, speed = 132, dmg = 9, r = 26, xp = 1, s = 0.38, ai = "lunge"},
	scorched_crow = {ch = 2, hp = 9, speed = 170, dmg = 7, r = 22, xp = 1, s = 0.30, ai = "flock", fly = true},
	ember_imp = {ch = 2, hp = 20, speed = 104, dmg = 9, r = 24, xp = 2, s = 0.40, ai = "chase", death = "burst"},
	burnt_treant = {ch = 2, hp = 46, speed = 58, dmg = 14, r = 34, xp = 3, s = 0.42, ai = "chase", heavy = true},
	charcoal_golem = {ch = 2, hp = 70, speed = 52, dmg = 17, r = 38, xp = 4, s = 0.46, ai = "lunge", heavy = true},

	drowned_sailor = {ch = 3, hp = 20, speed = 78, dmg = 11, r = 26, xp = 1, s = 0.38, ai = "chase"},
	water_slime = {ch = 3, hp = 30, speed = 62, dmg = 9, r = 32, xp = 2, s = 0.34, ai = "chase", death = "split"},
	candle_ghost = {ch = 3, hp = 22, speed = 84, dmg = 11, r = 24, xp = 2, s = 0.38, ai = "shoot", shot = "flame", fly = true},
	blue_eel = {ch = 3, hp = 17, speed = 140, dmg = 10, r = 25, xp = 1, s = 0.36, ai = "float"},
	tomb_crab = {ch = 3, hp = 64, speed = 60, dmg = 15, r = 36, xp = 4, s = 0.42, ai = "chase", heavy = true, armor = 0.25},
	violet_angler = {ch = 3, hp = 48, speed = 92, dmg = 17, r = 34, xp = 3, s = 0.42, ai = "lunge", heavy = true},

	rose_knight = {ch = 4, hp = 30, speed = 80, dmg = 13, r = 27, xp = 2, s = 0.42, ai = "chase"},
	thorn_wolf = {ch = 4, hp = 20, speed = 142, dmg = 12, r = 27, xp = 1, s = 0.38, ai = "lunge"},
	golden_moth = {ch = 4, hp = 17, speed = 110, dmg = 10, r = 26, xp = 2, s = 0.34, ai = "shoot", shot = "dust", fly = true},
	weeping_angel = {ch = 4, hp = 42, speed = 175, dmg = 18, r = 28, xp = 3, s = 0.44, ai = "stalk"},
	vine_serpent = {ch = 4, hp = 26, speed = 88, dmg = 12, r = 28, xp = 1, s = 0.37, ai = "float"},
	hedge_golem = {ch = 4, hp = 78, speed = 54, dmg = 19, r = 38, xp = 4, s = 0.48, ai = "chase", heavy = true},

	snow_wolf = {ch = 5, hp = 22, speed = 150, dmg = 14, r = 28, xp = 1, s = 0.38, ai = "lunge"},
	frozen_crow = {ch = 5, hp = 14, speed = 182, dmg = 11, r = 23, xp = 1, s = 0.30, ai = "flock", fly = true},
	frost_knight = {ch = 5, hp = 36, speed = 80, dmg = 16, r = 28, xp = 2, s = 0.43, ai = "chase"},
	dawn_wraith = {ch = 5, hp = 26, speed = 96, dmg = 14, r = 26, xp = 2, s = 0.39, ai = "shoot", shot = "dawn", fly = true},
	frost_gargoyle = {ch = 5, hp = 56, speed = 78, dmg = 19, r = 34, xp = 3, s = 0.43, ai = "lunge", heavy = true, fly = true},
	bell_golem = {ch = 5, hp = 92, speed = 52, dmg = 23, r = 38, xp = 5, s = 0.48, ai = "chase", heavy = true},
}

## A rare find: a lucky monster that never strikes. It shows itself, runs from the
## hero in spurts, sheds a coin for every `shed` of its health and is gone after
## `stay` seconds. At most one comes per chapter, of a random kind, at a random
## moment between `from` and `to`. Luck raises the chance: chance * (1 + luck).
const LUCKY := {
	chance = 0.10, from = 30.0, to = 115.0, stay = 12.0, greet = 0.9, leave = 0.9,
	coins = 20, gems = 6, shed = 0.125, legend = 0.10,
}
## Poses, effects and the crystal they leave are named after them: sprites/lucky.
## `disc` and `ring`: height of the floor circle's middle within its picture.
const LUCKY_KINDS := {
	toad = {name = "행운 두꺼비", call = "달아나기 전에 잡아라", hp = 72, speed = 180, dmg = 0, r = 30, s = 0.45, ai = "flee", heavy = true,
		run = 1.3, rest = 0.9, disc = 0.77, ring = 0.65, trail = 34.0},
	hyena = {name = "무덤 하이에나", call = "땅을 파고 숨기 전에 잡아라", hp = 68, speed = 198, dmg = 0, r = 34, s = 0.60, ai = "flee", heavy = true,
		run = 1.1, rest = 1.0, disc = 0.5, ring = 0.64, trail = 40.0},
	weasel = {name = "교활한 족제비", call = "금화를 챙겨 달아나기 전에 잡아라", hp = 62, speed = 190, dmg = 0, r = 30, s = 0.55, ai = "flee", heavy = true,
		run = 1.5, rest = 0.8, disc = 0.68, ring = 0.64, trail = 34.0},
}

const AFFIXES := {
	swift = {name = "신속"}, armored = {name = "중갑"}, split = {name = "분열"}, vampiric = {name = "흡혈"},
	explosive = {name = "폭발"}, poison = {name = "독"}, frost = {name = "냉기"}, lightning = {name = "번개"},
	summoner = {name = "소환"}, reflect = {name = "반사"}, giant = {name = "거대화"}, regen = {name = "재생"},
}

# ------------------------------------------------------- mini-bosses and bosses
# moves: names understood by scripts/game/boss_brain.gd
# looks: -1 for those whose pictures face left
## The horde may have so many shots in the air at once, and fewer while a boss
## fights: the bosses' own blows need the room.
const SHOTS := {horde = 9, boss = 3}

const MINIBOSSES := {
	seraph = {name = "스테인드글라스 세라핌", hp = 400, speed = 84, dmg = 16, r = 50, s = 0.46, fly = true,
		element = "storm", moves = ["beams", "dive"], poses = {beams = "seraph_shards", dive = "seraph_dive"}},
	crow_queen = {name = "까마귀 여왕", hp = 950, speed = 78, dmg = 17, r = 54, s = 0.48, looks = -1,
		element = "storm", moves = ["murder", "spiral"], poses = {}},
	grave_keeper = {name = "묘지 수호자", hp = 1050, speed = 66, dmg = 19, r = 50, s = 0.48, looks = -1,
		element = "water", moves = ["sweep", "hands"], poses = {sweep = "grave_keeper_swing", hands = "grave_keeper_hands"}},
	archbishop = {name = "역병 대주교", hp = 1050, speed = 62, dmg = 18, r = 48, s = 0.48, looks = -1,
		element = "poison", moves = ["plague", "cross"], poses = {}},
	jailer = {name = "녹슨 사슬 간수", hp = 1150, speed = 70, dmg = 22, r = 54, s = 0.48,
		element = "storm", moves = ["triple", "slam"], poses = {}},
	bell_golem = {name = "청동 종 골렘", hp = 1250, speed = 58, dmg = 22, r = 56, s = 0.50,
		element = "ice", moves = ["slam", "toll"], poses = {slam = "bell_golem_slam", toll = "bell_golem_ring"}},
}

const BOSSES := {
	1: {name = "타락한 성당 기사", hp = 1150, speed = 84, dmg = 20, r = 60, s = 0.52, s_act = 0.52,
		element = "storm", moves = ["slam", "chain", "charge"], awake = ["slam", "storm", "chain", "cross", "summon"], minion = "shadow_imp"},
	2: {name = "잿빛 거목 왕", hp = 2050, speed = 60, dmg = 23, r = 66, s = 0.52, s_act = 0.52,
		element = "flame", moves = ["triple", "breath", "slam"], awake = ["triple", "breath", "meteors", "slam", "summon"], minion = "ember_imp"},
	3: {name = "익사한 주교", hp = 2150, speed = 72, dmg = 25, r = 58, s = 0.52, s_act = 0.52,
		element = "water", moves = ["wave", "toll", "hands"], awake = ["wave", "serpents", "conduct", "hands"], minion = "blue_eel"},
	4: {name = "진홍 장미 여왕 기사", hp = 2450, speed = 98, dmg = 27, r = 54, s = 0.50, s_act = 0.52,
		element = "thorn", moves = ["charge", "thorns", "sweep"], awake = ["charge", "thorns", "bloom", "checker"], minion = "thorn_wolf"},
	5: {name = "얼어붙은 종 왕", hp = 3000, speed = 76, dmg = 30, r = 62, s = 0.54, s_act = 0.54,
		element = "ice", moves = ["slam", "toll", "icecross"], awake = ["slam", "toll", "checker", "icefall", "summon"], minion = "frozen_crow"},
}

# -------------------------------------------------------------------- chapters
# hp / dmg multiply every enemy. order: enemies in unlock order.
const CHAPTERS := {
	1: {name = "성당 안뜰", place = "제1장", hp = 0.95, dmg = 0.55, alive = [16, 80], rate = [1.7, 5.5],
		order = ["shadow_imp", "grave_serpent", "spear_wraith", "skeleton_knight", "plague_cultist", "stone_gargoyle"],
		mini = [[75.0, "seraph"]], elites = [40.0, 100.0, 130.0], tint = Color(0.80, 0.80, 0.84), lift = 0.34, weather = "ember",
		vignette = Color(0.05, 0.02, 0.08, 0.55), props = ["tombstone", "pillar", "coffin", "candelabra", "angel", "bones"],
		decals = ["blood_pool", "glass", "summon_circle", "leaves", "blood_streak"], shade = 0.5},
	2: {name = "잿빛 숲", place = "제2장", hp = 2.4, dmg = 0.85, alive = [34, 115], rate = [3.0, 7.5],
		order = ["ash_wolf", "ash_wraith", "scorched_crow", "ember_imp", "burnt_treant", "charcoal_golem"],
		mini = [[75.0, "crow_queen"]], elites = [30.0, 60.0, 100.0, 130.0], tint = Color(0.94, 0.94, 0.95), lift = 0.10, weather = "ash",
		vignette = Color(0.22, 0.22, 0.24, 0.45), props = ["dead_tree", "tombstone", "cart", "bones", "dead_tree", "fence"],
		decals = ["ash", "scorch", "cracks", "feathers"], shade = 0.38},
	3: {name = "침수 지하묘지", place = "제3장", hp = 5.4, dmg = 1.05, alive = [45, 135], rate = [4.0, 9.0],
		order = ["drowned_sailor", "blue_eel", "water_slime", "candle_ghost", "violet_angler", "tomb_crab"],
		mini = [[75.0, "grave_keeper"]], elites = [25.0, 50.0, 95.0, 125.0], tint = Color(0.82, 0.84, 0.84), lift = 0.30, weather = "mist",
		vignette = Color(0.0, 0.07, 0.08, 0.6), props = ["pillar", "coffin", "well", "tombstone", "angel", "pillar"],
		decals = ["puddle", "moss", "puddle", "bones"], shade = 0.5},
	4: {name = "피의 장미 정원", place = "제4장", hp = 10.5, dmg = 1.25, alive = [55, 155], rate = [5.0, 10.5],
		order = ["rose_knight", "thorn_wolf", "vine_serpent", "golden_moth", "weeping_angel", "hedge_golem"],
		mini = [[75.0, "archbishop"]], elites = [20.0, 45.0, 70.0, 100.0, 130.0], tint = Color(0.95, 0.94, 0.94), lift = 0.16, weather = "petal",
		vignette = Color(0.12, 0.03, 0.02, 0.5), props = ["roses", "angel", "roses", "pillar", "well", "roses"],
		decals = ["leaves", "blood_streak", "moss", "blood_pool"], shade = 0.42},
	5: {name = "얼어붙은 종탑 묘지", place = "최종장", hp = 17.0, dmg = 1.4, alive = [65, 175], rate = [6.0, 12.0],
		order = ["snow_wolf", "frost_knight", "frozen_crow", "dawn_wraith", "frost_gargoyle", "bell_golem"],
		mini = [[50.0, "jailer"], [105.0, "bell_golem"]], elites = [15.0, 35.0, 75.0, 90.0, 125.0, 140.0], tint = Color(0.95, 0.95, 0.96), weather = "snow",
		vignette = Color(0.07, 0.09, 0.2, 0.45), props = ["bell_shrine", "tombstone", "candelabra", "dead_tree", "fence", "angel"],
		decals = ["cracks", "feathers", "bones"], shade = 0.4},
}
const LAST_CHAPTER := 5
## Seconds into the chapter at which each entry of `order` unlocks.
const UNLOCK := [0.0, 8.0, 28.0, 52.0, 80.0, 108.0]

# ----------------------------------------------------------------------- skins
const SKINS := {
	default = {name = "퇴마 기사", title = "최후의 밤을 걷는 자", rarity = "기본", trail = Color(0.86, 0.22, 0.17), crow = "", crow_tint = Color(0.75, 0.72, 0.85)},
	silver = {name = "백은 성기사", title = "꺼지지 않는 서약", rarity = "일반", trail = Color(1.0, 0.78, 0.35), crow = "silver", crow_tint = Color(1.6, 1.5, 1.35)},
	ash = {name = "잿빛 숲 사냥꾼", title = "재 속에서 돌아온 자", rarity = "일반", trail = Color(0.96, 0.47, 0.18), crow = "ash", crow_tint = Color(1.3, 0.95, 0.75)},
	flooded = {name = "침수 묘지 기사", title = "물 밑의 맹세", rarity = "일반", trail = Color(0.36, 0.74, 0.76), crow = "flooded", crow_tint = Color(0.65, 1.2, 1.25)},
	rose = {name = "장미 정원 기사", title = "가시를 품은 순례자", rarity = "일반", trail = Color(0.82, 0.25, 0.28), crow = "rose", crow_tint = Color(0.85, 1.1, 0.8)},
	frost = {name = "얼음 종탑 기사", title = "새벽을 기다리는 자", rarity = "일반", trail = Color(0.62, 0.83, 0.96), crow = "frost", crow_tint = Color(1.3, 1.6, 1.9)},
	raven = {name = "보라 까마귀 군주", title = "밤의 깃을 두른 자", rarity = "일반", trail = Color(0.56, 0.38, 0.86), crow = "raven", crow_tint = Color(1.1, 0.85, 1.5)},
	eclipse = {name = "일식 군주", title = "해를 삼킨 마지막 왕", rarity = "전설", trail = Color(0.93, 0.72, 0.33), crow = "eclipse", crow_tint = Color(1, 1, 1)},
}
const SKIN_ORDER := ["default", "silver", "ash", "flooded", "rose", "frost", "raven", "eclipse"]
const COMMON_SKINS := ["silver", "ash", "flooded", "rose", "frost", "raven"]

# ----------------------------------------------------------------------- gacha
const GACHA := {
	start_stones = 3000, cost_one = 300, cost_ten = 2700,
	legend = 0.05, skin = 0.35, stone = 0.60, pity = 20,
	dupe_skin = 100, dupe_legend = 1000, stone_min = 50, stone_max = 200,
}
const LEVEL_HEAL := 0.08     ## share of max health restored by each level-up
const REWARD := {kill = 1, death = 100, clear = 500}     ## soul stones

# ------------------------------------------------------- gold, permanent upgrades
## Gold lies on the floor and has to be picked up. `coin` is the worth of one
## coin per chapter; the others say how many coins something is worth.
const GOLD := {
	chance = 0.04, coin = [5, 6, 7, 8, 10],
	pile = 6, elite = 3, miniboss = 7, boss = 16, card = 5,
	chest_wood = 2, chest_iron = 5, chest_legend = 10,
}
## Bought between runs and kept forever. Works like a passive: `per` is added to
## `stat` for every level. A level costs base * UPGRADE_GROWTH ^ (levels owned).
const UPGRADES := {
	might = {name = "공격력", icon = "icons/whetstone", stat = "might", per = 0.04, max = 10, base = 100},
	vigor = {name = "최대 체력", icon = "icons/heart", stat = "vigor", per = 0.05, max = 10, base = 80},
	armor = {name = "방어력", icon = "icons/armor", stat = "armor", per = 0.02, max = 8, base = 120, sign = -1, label = "받는 피해 "},
	regen = {name = "체력 재생", icon = "pickups/potion", stat = "regen", per = 0.15, max = 5, base = 200, label = "초당 ", format = "%.2f"},
	haste = {name = "공격 속도", icon = "icons/hourglass", stat = "haste", per = 0.02, max = 6, base = 200, sign = -1, label = "재사용 시간 "},
	crit = {name = "치명타 확률", icon = "icons/monocle", stat = "crit", per = 0.015, max = 6, base = 150},
	speed = {name = "이동 속도", icon = "icons/boots", stat = "speed", per = 0.02, max = 6, base = 100},
	pickup = {name = "획득 범위", icon = "icons/magnet", stat = "pickup", per = 0.10, max = 5, base = 60},
	growth = {name = "경험치 획득", icon = "icons/scroll", stat = "growth", per = 0.03, max = 8, base = 120},
	luck = {name = "행운", icon = "icons/clover", stat = "luck", per = 0.08, max = 5, base = 80},
	gold = {name = "금화 획득", icon = "icons/purse", stat = "gold", per = 0.08, max = 8, base = 100},
	revive = {name = "부활", icon = "pickups/rosary", stat = "revive", per = 1.0, max = 1, base = 5000, label = "쓰러지면 한 번 되살아난다"},
}
const UPGRADE_GROWTH := 1.5


func upgrade_cost(id: String, level: int) -> int:
	return roundi(UPGRADES[id].base * pow(UPGRADE_GROWTH, level) / 10.0) * 10


## What `level` levels give, e.g. "+12%". The screen puts `label` in front.
func upgrade_text(id: String, level: int) -> String:
	var u: Dictionary = UPGRADES[id]
	var amount: float = u.per * level
	var mark := "" if level == 0 else ("-" if u.get("sign", 1) < 0 else "+")
	if u.has("format"):
		return mark + u.format % amount
	return mark + String.num(amount * 100.0, 1).trim_suffix(".0") + "%"


func xp_needed(level: int) -> int:
	return int(4 + (level - 1) * 4 + pow(maxf(level - 6, 0), 1.75) * 2.1)


static func stage_of(level: int) -> int:
	return 3 if level >= WEAPON_EVOLVED else (2 if level >= 4 else 1)


func weapon_name(id: String, level: int) -> String:
	return WEAPONS[id].names[stage_of(level) - 1]


func weapon_icon(id: String, level: int) -> Texture2D:
	return Art.tex("icons/%s_%d" % [id, stage_of(level)])


func passive_icon(id: String) -> Texture2D:
	return Art.tex("icons/" + id)


## Weapons that need this passive for their final form; some passives serve two.
func partners_of(passive: String) -> Array:
	return WEAPONS.keys().filter(func(id: String) -> bool: return WEAPONS[id].pair == passive)
