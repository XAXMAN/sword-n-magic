extends Node
## GameData — автозагрузка. Все данные игры: персонажи и их способности,
## локации, враги, боссы, улучшения.

const BASE_SPEED := 150.0
const ARENA_SIZE := 3600.0
const RUN_TIME := 600.0
## Босс появляется на 5-й минуте: забег заканчивается победой после боя с боссом.
const BOSS_TIME := 300.0
## Длительность реплики домена Сукуны (vo_sukuna_domain.mp3) — атака идёт весь звук.
const SUKUNA_DOMAIN_TIME := 11.62

var selected_class := "warrior"
var selected_location := ""      # "" -> случайная при старте забега

# ---------------------------------------------------------------- палитра
const C_RED := Color("#ff4a5a")
const C_BLUE := Color("#4a8aff")
const C_PURPLE := Color("#c06aff")
const C_CYAN := Color("#8ae0ff")
const C_VIOLET := Color("#c8a8ff")
const C_PINK := Color("#ff9ec0")
const C_GOLD := Color("#ffd24a")
const C_ORANGE := Color("#ffb04a")
const C_GREEN := Color("#8affb0")
const C_TEAL := Color("#6ae8d8")
const C_SILVER := Color("#dfe6f0")
const C_DARK := Color("#1c1c2a")
const C_MAGENTA := Color("#ff6ab0")
const C_CRIMSON := Color("#ff2a55")

# Фоны меню (assets/menu/*.png) — листаются слайдшоу в главном меню.
const MENU_BACKGROUNDS := ["menu_girl", "menu_boss", "menu_domain", "menu_stands"]

# ---------------------------------------------------------------- персонажи
# basic  — обычная авто-атака (не считается способностью)
# dash   — рывок на Q (type: dash | teleport)
# abilities — 5 способностей на клавиши 1..5
var characters := {
	"warrior": {
		"name": "Воин", "sprite": "warrior", "speed": 1.0, "hp": 140, "universe": "Sword n Magic",
		"desc": "Закалённый боец с большим мечом. Дальность удара заметно увеличена — руби с размаха.",
		"basic": {"name": "Удар мечом", "kind": "melee", "dmg": 30, "cd": 0.62, "range": 104,
			"arc": 118, "color": C_GOLD, "knock": 45, "sfx": "sfx_slash"},
		"dash": {"name": "Рывок", "type": "dash", "dist": 205, "cd": 2.4, "color": C_CYAN, "sfx": "sfx_dash"},
		"abilities": [
			{"name": "Вихрь клинков", "desc": "Круговой удар вокруг себя.", "cd": 4.0, "icon": "icon_whirl",
				"kind": "zone", "radius": 96, "duration": 0.55, "tick": 0.12, "dmg": 24, "follow": true,
				"ring": true, "color": Color("#cfd8ff"), "knock": 30, "sfx": "sfx_slash"},
			{"name": "Ударная волна", "desc": "Пробивающая волна вперёд.", "cd": 5.0, "icon": "icon_wave",
				"kind": "wave", "dmg": 36, "speed": 430, "life": 0.8, "width": 30, "pierce": 99,
				"color": C_CYAN, "knock": 70, "sfx": "sfx_beam"},
			{"name": "Метательные топоры", "desc": "Два топора-бумеранга.", "cd": 4.5, "icon": "icon_axe",
				"kind": "orb", "dmg": 28, "speed": 340, "life": 1.25, "pierce": 3, "count": 2, "spread": 0.5,
				"sprite": "dagger", "tint": C_GOLD, "scale": 1.5, "spin": 12.0, "boomerang": true,
				"sfx": "sfx_shoot"},
			{"name": "Боевой клич", "desc": "6 сек: +35% урона и +25% скорости.", "cd": 16.0, "icon": "icon_roar",
				"kind": "buff", "duration": 6.0, "dmg_mult": 1.35, "speed_mult": 1.25, "color": C_GOLD,
				"sfx": "sfx_cast"},
			{"name": "Раскол земли", "desc": "Сотрясает землю: урон и оглушение.", "cd": 10.0, "icon": "icon_quake",
				"kind": "nova", "radius": 160, "dmg": 48, "knock": 90, "stun": 0.8, "color": C_ORANGE,
				"sfx": "sfx_explosion"},
		],
	},
	"archer": {
		"name": "Лучник", "sprite": "archer", "speed": 1.12, "hp": 106, "universe": "Sword n Magic",
		"desc": "Лёгкий стрелок в накидке. Обычная атака — выстрел из лука.",
		"basic": {"name": "Выстрел из лука", "kind": "ranged", "dmg": 22, "cd": 0.45, "range": 430,
			"speed": 700, "sprite": "arrow", "scale": 1.0, "color": C_GREEN, "sfx": "sfx_shoot"},
		"dash": {"name": "Кувырок", "type": "dash", "dist": 240, "cd": 2.0, "color": C_GREEN, "sfx": "sfx_dash"},
		"abilities": [
			{"name": "Дождь стрел", "desc": "Град стрел по скоплению врагов.", "cd": 6.0, "icon": "icon_rain",
				"kind": "zone", "at": "cluster", "radius": 115, "duration": 1.4, "tick": 0.2, "dmg": 20,
				"color": C_GREEN, "sfx": "sfx_shoot"},
			{"name": "Залп", "desc": "Веер из пяти стрел.", "cd": 4.5, "icon": "icon_volley",
				"kind": "orb", "dmg": 16, "speed": 640, "life": 0.8, "pierce": 0, "count": 5, "spread": 0.55,
				"sprite": "arrow", "scale": 1.0, "tint": C_GREEN, "sfx": "sfx_shoot"},
			{"name": "Пронзающий болт", "desc": "Быстрый болт, пробивающий всех.", "cd": 5.0, "icon": "icon_pierce",
				"kind": "orb", "dmg": 52, "speed": 900, "life": 0.9, "pierce": 99, "sprite": "arrow",
				"tint": C_TEAL, "scale": 1.5, "sfx": "sfx_shoot"},
			{"name": "Взрывная стрела", "desc": "Стрела с огненным взрывом.", "cd": 6.5, "icon": "icon_bomb",
				"kind": "orb", "dmg": 36, "speed": 520, "life": 1.2, "aoe": 95, "sprite": "fireball",
				"scale": 0.7, "sfx": "sfx_fireball"},
			{"name": "Ледяная стрела", "desc": "Замораживает цель.", "cd": 4.0, "icon": "icon_ice",
				"kind": "orb", "dmg": 28, "speed": 620, "life": 1.1, "sprite": "ice_shard", "scale": 1.1,
				"slow": 0.75, "slow_time": 2.2, "sfx": "sfx_shoot"},
		],
	},
	"mage": {
		"name": "Маг", "sprite": "mage", "speed": 0.95, "hp": 104, "universe": "Sword n Magic",
		"desc": "Повелевает стихиями. Обычная атака — магический снаряд.",
		"basic": {"name": "Магический снаряд", "kind": "magic", "dmg": 26, "cd": 0.7, "range": 400,
			"speed": 520, "sprite": "magic_orb", "scale": 0.75, "aoe": 34, "color": C_CYAN, "sfx": "sfx_magic"},
		"dash": {"name": "Мерцание", "type": "teleport", "dist": 250, "cd": 3.0, "color": C_PURPLE, "sfx": "sfx_teleport"},
		"abilities": [
			{"name": "Огненный шар", "desc": "Взрывной шар огня.", "cd": 3.5, "icon": "icon_fire",
				"kind": "orb", "dmg": 42, "speed": 460, "life": 1.3, "aoe": 85, "sprite": "fireball",
				"scale": 0.8, "sfx": "sfx_fireball"},
			{"name": "Водяная стена", "desc": "Стена воды перед вами, замедляет врагов.", "cd": 8.0, "icon": "icon_water",
				"kind": "zone", "at": "forward", "offset": 110, "shape": "rect", "size": Vector2(230, 70),
				"duration": 2.6, "tick": 0.3, "dmg": 16, "slow": 0.5, "color": C_BLUE, "sfx": "sfx_cast"},
			{"name": "Ветряной резак", "desc": "Быстрый режущий снаряд.", "cd": 2.5, "icon": "icon_wind",
				"kind": "orb", "dmg": 30, "speed": 760, "life": 0.8, "pierce": 2, "sprite": "arrow",
				"tint": C_GREEN, "scale": 1.2, "sfx": "sfx_shoot"},
			{"name": "Землетрясение", "desc": "Удар по земле вокруг вас.", "cd": 9.0, "icon": "icon_earth",
				"kind": "nova", "radius": 175, "dmg": 40, "knock": 60, "slow": 0.5, "slow_time": 1.6,
				"color": C_ORANGE, "sfx": "sfx_explosion"},
			{"name": "Ледяная нова", "desc": "Кольцо льда, замораживающее врагов.", "cd": 11.0, "icon": "icon_frost",
				"kind": "nova", "radius": 165, "dmg": 30, "freeze": 1.8, "color": C_CYAN, "sfx": "sfx_cast"},
		],
	},
	"gojo": {
		"name": "Годжо Сатору", "sprite": "gojo", "speed": 1.05, "hp": 120, "universe": "Магическая битва",
		"desc": "Сильнейший маг. Повязка на глазах, бесконечность за спиной.",
		"basic": {"name": "Удар проклятой энергией", "kind": "melee", "dmg": 32, "cd": 0.55, "range": 84,
			"arc": 104, "color": C_CYAN, "knock": 40, "sfx": "sfx_slash"},
		"dash": {"name": "Телепортация", "type": "teleport", "dist": 265, "cd": 2.2, "color": C_CYAN, "sfx": "sfx_teleport"},
		"abilities": [
			{"name": "Красный", "desc": "Взрывная отталкивающая сила.", "cd": 4.0, "icon": "icon_red",
				"kind": "orb", "dmg": 62, "speed": 620, "life": 1.1, "aoe": 125, "knock": 150,
				"sprite": "magic_orb", "tint": C_RED, "scale": 1.0, "sfx": "sfx_explosion"},
			{"name": "Синий", "desc": "Вихрь притягивает и ранит врагов.", "cd": 7.0, "icon": "icon_blue",
				"kind": "zone", "at": "nearest", "offset": 150, "radius": 155, "duration": 1.8, "tick": 0.22,
				"dmg": 18, "pull": 260, "color": C_BLUE, "sfx": "sfx_cast"},
			{"name": "Фиолетовый", "desc": "Огромная фиолетовая сфера летит, пронзая всё на пути.", "cd": 12.0,
				"icon": "icon_purple", "kind": "orb", "dmg": 130, "speed": 540, "life": 1.7, "pierce": 99,
				"sprite": "purple_orb", "scale": 2.4, "tint": C_VIOLET, "knock": 110, "sfx": "sfx_beam"},
			{"name": "Бесконечность", "desc": "5 сек Годжо неуязвим, а враги не могут к нему приблизиться.", "cd": 16.0,
				"icon": "icon_infinity", "kind": "shield", "duration": 5.0, "repel": 190, "dmg_reduce": 1.0,
				"invuln": true, "color": C_CYAN, "sfx": "sfx_infinity"},
			{"name": "Расширение территории: Бескрайняя пустота", "desc": "Вся зона покрывается бесконечностью: враги оглушены и получают урон.",
				"cd": 22.0, "icon": "icon_void", "kind": "zone", "radius": 270, "duration": 3.5, "tick": 0.5,
				"dmg": 22, "stun": 1.0, "void_img": true, "color": C_VIOLET, "sfx": "sfx_magic"},
		],
	},
	"sukuna": {
		"name": "Сукуна", "sprite": "sukuna", "speed": 1.02, "hp": 120, "universe": "Магическая битва",
		"desc": "Король проклятий. Режет всё вокруг — разрезы вместо клинков.",
		"basic": {"name": "Разрез", "kind": "melee", "dmg": 34, "cd": 0.5, "range": 92, "arc": 96,
			"color": C_MAGENTA, "knock": 35, "sfx": "sfx_slash"},
		"dash": {"name": "Рывок", "type": "dash", "dist": 215, "cd": 2.2, "color": C_RED, "sfx": "sfx_dash"},
		"abilities": [
			{"name": "Разрез по горизонтали", "desc": "Горизонтальная плоскость разреза ложится по земле — тонкая линия режет всё впереди.", "cd": 3.2, "icon": "icon_cleave_plane",
				"kind": "cleave_plane", "dmg": 62, "length": 430, "depth": 175, "knock": 50, "color": C_MAGENTA,
				"sfx": "sfx_cleave"},
			{"name": "Разрез по вертикали", "desc": "Тонкая вертикальная линия-разрез бьёт вперёд.", "cd": 3.2, "icon": "icon_cleave_v",
				"kind": "beam", "dmg": 64, "length": 420, "width": 46, "thin": true, "knock": 30, "color": C_RED,
				"sfx": "sfx_cleave"},
			{"name": "Расширение территории: Гробница зла", "desc": "Появляется храм, и вся территория вокруг режется тонкими линиями, пока звучит домен (~11 секунд).", "cd": 24.0,
				"icon": "icon_shrine", "kind": "zone", "radius": 300, "duration": SUKUNA_DOMAIN_TIME, "tick": 0.775, "dmg": 28, "voice_zone": true,
				"follow": true, "auto_slash": true, "shrine": true, "thin_cuts": true, "color": C_RED,
				"sfx": "sfx_shrine", "voice": "vo_sukuna_domain"},
			{"name": "Стена разрезов", "desc": "Стена-сетка из тонких разрезов движется вперёд.", "cd": 8.0, "icon": "icon_wall",
				"kind": "wall", "width": 300, "thickness": 130, "speed": 320, "duration": 1.8, "tick": 0.2,
				"dmg": 36, "grid": true, "color": C_MAGENTA, "sfx": "sfx_cleave"},
			{"name": "Множественные разрезы", "desc": "Восемь тонких разрезов по ближайшим врагам.", "cd": 7.0, "icon": "icon_multi",
				"kind": "multi_slash", "count": 8, "dmg": 42, "radius": 460, "thin": true, "color": C_MAGENTA,
				"sfx": "sfx_cleave"},
		],
	},
	"toji": {
		"name": "Фусигуро Тодзи", "sprite": "toji", "speed": 1.1, "hp": 125, "universe": "Магическая битва",
		"desc": "Убийца магов без проклятой энергии. Чистая физика и оружие.",
		"basic": {"name": "Удар проклятым клинком", "kind": "melee", "dmg": 36, "cd": 0.5, "range": 100,
			"arc": 100, "color": C_SILVER, "knock": 50, "sfx": "sfx_slash"},
		"dash": {"name": "Рывок", "type": "dash", "dist": 245, "cd": 1.9, "color": C_SILVER, "sfx": "sfx_dash"},
		"abilities": [
			{"name": "Сильный сплеш-удар вперёд", "desc": "Мощный удар с отбрасыванием.", "cd": 4.0, "icon": "icon_swipe",
				"kind": "melee", "dmg": 78, "range": 160, "arc": 85, "knock": 150, "color": C_SILVER,
				"sfx": "sfx_slash", "big": true},
			{"name": "Сплеш-удар по земле ногой", "desc": "Удар ногой по земле: круг и оглушение.", "cd": 6.0, "icon": "icon_stomp",
				"kind": "nova", "radius": 170, "dmg": 52, "knock": 80, "stun": 1.1, "color": C_SILVER,
				"sfx": "sfx_explosion"},
			{"name": "Множественные взмахи оружием", "desc": "Четыре быстрых взмаха подряд.", "cd": 5.5, "icon": "icon_multi",
				"kind": "melee", "dmg": 30, "range": 130, "arc": 150, "knock": 30, "repeats": 4, "repeat_delay": 0.13,
				"color": C_SILVER, "sfx": "sfx_slash"},
			{"name": "Рывок с ударами", "desc": "Рывок сквозь врагов с уроном на пути.", "cd": 7.0, "icon": "icon_dashstrike",
				"kind": "dash_strike", "dist": 320, "width": 80, "dmg": 64, "color": C_SILVER, "sfx": "sfx_dash"},
			{"name": "Подтягивание к противнику", "desc": "Крюк притягивает ближайшего врага и бьёт.", "cd": 5.0, "icon": "icon_chain",
				"kind": "pull_target", "dmg": 46, "range": 520, "color": C_SILVER, "sfx": "sfx_dash"},
		],
	},
	"escanor": {
		"name": "Эсканор", "sprite": "escanor", "speed": 0.98, "hp": 145, "universe": "Семь смертных грехов",
		"desc": "Левший Грех Солнца. Все атаки излучают солнечную энергию.",
		"basic": {"name": "Топор солнца", "kind": "melee", "dmg": 38, "cd": 0.62, "range": 108, "arc": 118,
			"color": C_GOLD, "knock": 55, "sfx": "sfx_slash", "sun": true},
		"dash": {"name": "Рывок солнца", "type": "dash", "dist": 225, "cd": 2.4, "color": C_GOLD, "sfx": "sfx_dash"},
		"abilities": [
			{"name": "Сильный удар топором", "desc": "Солнечная линия срывается с топора и летит через всю карту, пронзая всех на пути.", "cd": 4.5, "icon": "icon_sun_fly",
				"kind": "line", "dmg": 95, "length": 2600, "width": 46, "speed": 1500, "knock": 100, "color": C_GOLD,
				"sfx": "sfx_holy"},
			{"name": "Летящая линия вперёд", "desc": "Солнечная линия от взмаха.", "cd": 5.0, "icon": "icon_sun_line",
				"kind": "beam", "dmg": 72, "length": 580, "width": 66, "knock": 60, "color": C_GOLD,
				"sfx": "sfx_beam"},
			{"name": "Бросок солнца", "desc": "Над Эсканором вспыхивает солнце — он хватает его и швыряет в сторону прицела по дуге; при попадании солнце взрывается по области.", "cd": 7.0, "icon": "icon_sun_throw",
				"kind": "sun_throw", "dmg": 85, "radius": 150, "range": 420, "spawn_time": 0.35, "flight_time": 0.8,
				"arc": 110, "knock": 90, "sprite": "sun", "scale": 1.3, "color": C_GOLD, "sfx": "sfx_fireball"},
			{"name": "Выпад огненной рукой", "desc": "Рывок с огненным ударом.", "cd": 8.0, "icon": "icon_sun_punch",
				"kind": "dash_strike", "dist": 270, "width": 95, "dmg": 78, "color": C_ORANGE, "sfx": "sfx_fireball"},
			{"name": "Благословение Солнца", "desc": "Сила растёт тем больше, чем ближе игровое время к полудню. Тело Эсканора наливается силой и растёт.",
				"cd": 20.0, "icon": "icon_sun_buff", "kind": "buff", "duration": 9.0, "dmg_mult": 1.25,
				"speed_mult": 1.2, "hp_bonus": 25, "time_scaled": true, "grow_body": true, "color": C_GOLD,
				"sfx": "sfx_cast", "voice": "vo_escanor_bless"},
		],
	},
	"netero": {
		"name": "Айзек Нетеро", "sprite": "netero", "speed": 1.0, "hp": 116, "universe": "Hunter x Hunter",
		"desc": "Председатель Охотничьей Ассоциации. Бьёт статуей Гуаньинь — сотня типов удара.",
		"basic": {"name": "Удар посохом", "kind": "melee", "dmg": 30, "cd": 0.55, "range": 96, "arc": 102,
			"color": C_GOLD, "knock": 40, "sfx": "sfx_slash"},
		"dash": {"name": "Телепорт", "type": "teleport", "dist": 235, "cd": 2.3, "color": C_GOLD, "sfx": "sfx_teleport"},
		"abilities": [
			{"name": "Кик ногой", "desc": "Золотая статуя является и бьёт ногой вперёд.", "cd": 3.5, "icon": "icon_kick",
				"kind": "melee", "dmg": 74, "range": 175, "arc": 75, "knock": 110, "color": C_GOLD,
				"sfx": "sfx_slash", "big": true, "statue": true},
			{"name": "Выпад рукой статуи", "desc": "Статуя вытягивает ладонь и пробивает линию врагов.", "cd": 6.0, "icon": "icon_hand",
				"kind": "beam", "dmg": 88, "length": 470, "width": 96, "knock": 130, "color": C_GOLD,
				"sfx": "sfx_beam", "statue": true},
			{"name": "Удар сверху вниз", "desc": "Статуя обрушивает руку на врагов.", "cd": 7.0, "icon": "icon_slam",
				"kind": "zone", "at": "cluster", "radius": 155, "duration": 0.6, "tick": 0.3, "dmg": 98,
				"stun": 0.9, "color": C_GOLD, "sfx": "sfx_explosion", "statue": true},
			{"name": "Множественные удары статуи", "desc": "Статуя осыпает врагов градом ударов вокруг вас.", "cd": 9.0, "icon": "icon_multi_hand",
				"kind": "zone", "radius": 225, "duration": 1.7, "tick": 0.14, "dmg": 26, "follow": true,
				"ring": true, "color": C_GOLD, "sfx": "sfx_slash", "statue": true},
			{"name": "Взрыв персонажа (Нулевая рука)", "desc": "Огромный взрыв, но 5 сек нельзя использовать способности.",
				"cd": 25.0, "icon": "icon_zero", "kind": "nova", "radius": 310, "dmg": 210, "knock": 220,
				"color": C_GOLD, "sfx": "sfx_explosion", "self_silence": 5.0},
		],
	},
	"sung": {
		"name": "Сон Джин Ву", "sprite": "sung", "speed": 1.05, "hp": 125, "universe": "Solo Leveling",
		"desc": "Монарх Теней. Повелевает армией мёртвых.",
		"basic": {"name": "Удар кинжалом", "kind": "melee", "dmg": 30, "cd": 0.42, "range": 90, "arc": 96,
			"color": C_VIOLET, "knock": 30, "sfx": "sfx_slash"},
		"dash": {"name": "Теневой шаг", "type": "teleport", "dist": 255, "cd": 2.0, "color": C_VIOLET, "sfx": "sfx_teleport"},
		"abilities": [
			{"name": "Призыв теней", "desc": "2 тени убитых мобов на 7 сек. Урон порезан в 7 раз. КД 15 сек после исчезновения.",
				"cd": 22.0, "icon": "icon_shadow", "kind": "summon", "summon": "shadow", "count": 2,
				"duration": 7.0, "dmg_mult": 0.14, "color": C_VIOLET, "sfx": "sfx_summon"},
			{"name": "Теневой обмен", "desc": "Мгновенный рывок за спину врага с ударом.", "cd": 6.0, "icon": "icon_exchange",
				"kind": "teleport_strike", "dmg": 58, "radius": 95, "color": C_VIOLET, "sfx": "sfx_teleport"},
			{"name": "Телекинез: бросок врагов", "desc": "Поднимает и швыряет врагов вокруг.", "cd": 9.0, "icon": "icon_tele",
				"kind": "nova", "radius": 210, "dmg": 62, "knock": 190, "lift": true, "color": C_VIOLET,
				"sfx": "sfx_cast"},
			{"name": "Призыв чёрного муравья (Бер)", "desc": "Бер сражается на вашей стороне 14 сек.", "cd": 22.0,
				"icon": "icon_ant", "kind": "summon", "summon": "ber", "count": 1, "duration": 14.0,
				"dmg_mult": 1.6, "color": C_VIOLET, "sfx": "sfx_summon"},
			{"name": "Призыв Рыцаря Игриса", "desc": "Игрис сражается на вашей стороне 14 сек.", "cd": 26.0,
				"icon": "icon_igris", "kind": "summon", "summon": "igris", "count": 1, "duration": 14.0,
				"dmg_mult": 2.1, "color": Color("#e0a0ff"), "sfx": "sfx_summon"},
		],
	},
	"aizen": {
		"name": "Айзен Соске", "sprite": "aizen", "speed": 1.02, "hp": 115, "universe": "Bleach",
		"desc": "Бывший капитан 5-го отряда. Идеальный гипноз и высшие хадо.",
		"basic": {"name": "Удар мечом", "kind": "melee", "dmg": 33, "cd": 0.5, "range": 100, "arc": 104,
			"color": C_VIOLET, "knock": 40, "sfx": "sfx_slash"},
		"dash": {"name": "Шунпо", "type": "teleport", "dist": 255, "cd": 1.9, "color": C_VIOLET, "sfx": "sfx_teleport"},
		"abilities": [
			{"name": "Хадо 90: Чёрный гроб", "desc": "Чёрный гроб накрывает врагов и сковывает их.", "cd": 8.0, "icon": "icon_kuro",
				"kind": "zone", "at": "nearest", "offset": 60, "radius": 120, "duration": 1.6, "tick": 0.5,
				"dmg": 58, "stun": 1.0, "color": C_DARK, "sfx": "sfx_cast"},
			{"name": "Хадо 99: Драконы", "desc": "Три дракона преследуют врагов.", "cd": 9.0, "icon": "icon_dragon",
				"kind": "orb", "dmg": 46, "speed": 420, "life": 2.2, "pierce": 2, "count": 3, "spread": 0.4,
				"sprite": "shadow_bolt", "scale": 0.85, "homing": 2.2, "color": C_CYAN, "sfx": "sfx_cast"},
			{"name": "Гипноз: Кёка Суйгецу", "desc": "Полный гипноз: враги замирают и слабеют.", "cd": 14.0, "icon": "icon_hypno",
				"kind": "nova", "radius": 320, "dmg": 24, "stun": 2.6, "slow": 0.8, "slow_time": 4.0,
				"color": C_VIOLET, "sfx": "sfx_cast"},
			{"name": "Клон", "desc": "Иллюзорный клон сражается 8 секунд.", "cd": 18.0, "icon": "icon_clone",
				"kind": "clone", "duration": 8.0, "color": C_VIOLET, "sfx": "sfx_summon"},
			{"name": "Банкай: Замок с ловушками", "desc": "Над ареной вырастает жёлтый замок: ловушки бьют и сковывают врагов 8 секунд.", "cd": 22.0,
				"icon": "icon_trap", "kind": "zone", "radius": 230, "duration": 8.0, "tick": 0.6, "dmg": 30,
				"stun": 0.6, "castle": true, "color": C_TEAL, "sfx": "sfx_shrine", "voice": "vo_aizen_bankai"},
		],
	},
	"kyoraku": {
		"name": "Кьёраку Шунсуй", "sprite": "kyoraku", "speed": 1.0, "hp": 118, "universe": "Bleach",
		"desc": "Капитан 8-го отряда. Банкай «Карамацу Синдзю» — четыре акта смерти.",
		"bankai": true,
		"basic": {"name": "Удар мечом", "kind": "melee", "dmg": 34, "cd": 0.5, "range": 100, "arc": 108,
			"color": C_PINK, "knock": 40, "sfx": "sfx_slash"},
		"dash": {"name": "Шаг", "type": "teleport", "dist": 235, "cd": 2.0, "color": C_PINK, "sfx": "sfx_teleport"},
		"abilities": [
			{"name": "Активация банкая", "desc": "Открывает акты 2-5, они применяются строго по очереди.", "cd": 4.0,
				"icon": "icon_bankai", "kind": "bankai", "color": C_PINK, "sfx": "sfx_cast",
				"voice": "vo_kyoraku_bankai"},
			{"name": "Первый акт", "desc": "Урон, нанесённый врагами, возвращается им.", "cd": 3.0, "icon": "icon_act1",
				"kind": "reflect", "duration": 8.0, "color": Color("#a0d8ff"), "sfx": "sfx_cast"},
			{"name": "Второй акт", "desc": "Раз в секунду пять врагов погибают.", "cd": 3.0, "icon": "icon_act2",
				"kind": "exec_stream", "duration": 5.0, "per_sec": 5, "color": C_VIOLET, "sfx": "sfx_cast"},
			{"name": "Третий акт", "desc": "Вода покрывает карту, враги теряют здоровье.", "cd": 3.0, "icon": "icon_act3",
				"kind": "global_dot", "duration": 12.0, "dps": 24, "slow": 0.3, "color": Color("#8ad8ff"), "sfx": "sfx_cast"},
			{"name": "Четвёртый акт", "desc": "Все враги на карте мгновенно погибают.", "cd": 3.0, "icon": "icon_act4",
				"kind": "exec_all", "color": C_VIOLET, "sfx": "sfx_explosion"},
		],
	},
	"dio": {
		"name": "Дио Брандо", "sprite": "dio", "speed": 1.05, "hp": 120, "universe": "JoJo's Bizarre Adventure",
		"desc": "Вампир, повелевающий временем. Призови стенд «Мир» (кнопка 5) — без него остальные способности не работают.",
		"basic": {"name": "Удар кулаком", "kind": "melee", "dmg": 32, "cd": 0.5, "range": 96, "arc": 100,
			"color": C_GOLD, "knock": 40, "sfx": "sfx_punch"},
		"dash": {"name": "Рывок вампира", "type": "dash", "dist": 235, "cd": 2.0, "color": C_GOLD, "sfx": "sfx_dash"},
		"abilities": [
			{"name": "Остановка времени", "desc": "Время замирает на 3 сек: враги и их снаряды застывают, а Дио живёт в остановленном мире.",
				"cd": 14.0, "icon": "icon_timestop", "kind": "time_stop", "duration": 3.0, "needs_stand": true,
				"color": C_GOLD, "sfx": "sfx_timestop", "voice": "vo_dio_timestop"},
			{"name": "Остановка времени: ножи", "desc": "Время стоит 3 сек, Дио мечет ножи в врагов — после возобновления все ножи вонзаются в цели.",
				"cd": 16.0, "icon": "icon_knives", "kind": "time_stop_knives", "duration": 3.0, "count": 14,
				"dmg": 46, "needs_stand": true, "color": C_GOLD, "sfx": "sfx_timestop"},
			{"name": "Асфальтоукладчик", "desc": "РОАД РОЛЛЕРО ДА! Паровой каток падает с неба и расплющивает врагов.",
				"cd": 12.0, "icon": "icon_roller", "kind": "steamroller", "dmg": 150, "radius": 185, "needs_stand": true,
				"color": C_GOLD, "sfx": "sfx_roadroller"},
			{"name": "МУДА МУДА МУДА!", "desc": "Стенд осыпает врагов перед собой градом сокрушительных ударов.", "cd": 6.0,
				"icon": "icon_muda", "kind": "punch_barrage", "dmg": 16, "radius": 170, "duration": 1.35, "tick": 0.075,
				"needs_stand": true, "color": C_GOLD, "sfx": "sfx_muda", "voice": "vo_dio_muda"},
			{"name": "Стенд: Мир", "desc": "Призывает стенд «Мир» рядом с собой на 18 сек. Без стенда способности 1–4 недоступны.",
				"cd": 20.0, "icon": "icon_stand_world", "kind": "summon_stand", "stand": "stand_world",
				"duration": 18.0, "color": C_GOLD, "sfx": "sfx_stand"},
		],
	},
	"diavolo": {
		"name": "Диаволо", "sprite": "diavolo", "speed": 1.03, "hp": 118, "universe": "JoJo's Bizarre Adventure",
		"desc": "Босс мафии с двумя душами. Стенд «Кинг Кримсон» стирает время. Сначала призови стенд (кнопка 5).",
		"basic": {"name": "Удар кулаком", "kind": "melee", "dmg": 34, "cd": 0.5, "range": 98, "arc": 102,
			"color": C_CRIMSON, "knock": 42, "sfx": "sfx_punch"},
		"dash": {"name": "Стирание шага", "type": "teleport", "dist": 250, "cd": 2.0, "color": C_CRIMSON,
			"sfx": "sfx_teleport"},
		"abilities": [
			{"name": "Перемотка времени", "desc": "«Кинг Кримсон» стирает 10 секунд: враги успевают подойти и получить удары, время уходит вперёд.",
				"cd": 18.0, "icon": "icon_timeskip", "kind": "time_skip", "seconds": 10.0, "needs_stand": true,
				"color": C_CRIMSON, "sfx": "sfx_timeskip", "voice": "vo_diavolo_skip"},
			{"name": "Неуязвимость", "desc": "5 секунд Диаволо не получает урона.", "cd": 16.0, "icon": "icon_invuln",
				"kind": "invuln", "duration": 5.0, "needs_stand": true, "color": C_CRIMSON, "sfx": "sfx_infinity"},
			{"name": "Замедление времени", "desc": "Враги двигаются вчетверо медленнее 8 секунд. Вокруг — космос с маленькой платформой, но Диаволо движется как обычно.", "cd": 14.0, "icon": "icon_slow",
				"kind": "global_slow", "duration": 8.0, "slow": 0.25, "needs_stand": true, "color": C_CRIMSON,
				"cosmic": true, "sfx": "sfx_timeskip", "voice": "vo_diavolo_slow"},
			{"name": "Смена личности: Доппио", "desc": "Диаволо становится Доппио: 5 секунд враги не атакуют.", "cd": 16.0,
				"icon": "icon_doppio", "kind": "doppio", "duration": 5.0, "needs_stand": true, "color": C_VIOLET,
				"sfx": "sfx_cast", "voice": "vo_diavolo_doppio"},
			{"name": "Стенд: Кинг Кримсон", "desc": "Призывает стенд «Кинг Кримсон» рядом с собой на 18 сек. Без стенда способности 1–4 недоступны.",
				"cd": 20.0, "icon": "icon_stand_crimson", "kind": "summon_stand", "stand": "stand_crimson",
				"duration": 18.0, "color": C_CRIMSON, "sfx": "sfx_stand", "voice": "vo_diavolo_stand"},
		],
	},
}

# ---------------------------------------------------------------- локации
var locations := {
	"forest": {
		"name": "Обычный лес", "ground": Color("#22382a"), "ground2": Color("#2f4d38"),
		"props": ["pine", "tree", "bush", "mushroom", "rock_forest"], "prop_count": 230,
		"enemies": ["rat", "bandit", "boar", "crow", "wasp"],
		"flying": ["crow", "wasp"], "shooter": "bandit",
		"boss": "bear_boss", "world_tree": false, "poster_mode": false,
		"music": "phonk_forest", "boss_music": "phonk_boss_forest",
		"ambient": Color("#0e1a12"),
	},
	"elven": {
		"name": "Эльфийский лес", "ground": Color("#1b3a35"), "ground2": Color("#27564c"),
		"props": ["tree_elven", "bush_elven", "mushroom_glow", "flower"], "prop_count": 230,
		"enemies": ["dark_elf", "treant", "hound", "wraith", "wisp"],
		"flying": ["wraith", "wisp"], "shooter": "dark_elf",
		"boss": "elf_king", "world_tree": true, "poster_mode": false,
		"music": "phonk_elven", "boss_music": "phonk_boss_elven",
		"ambient": Color("#0a1a18"),
	},
	"mountain": {
		"name": "Горы", "ground": Color("#525a68"), "ground2": Color("#6b7484"),
		"props": ["boulder", "rock_snow", "pine_snow", "dead_tree", "ice_crystal", "snow_patch"],
		"prop_count": 240,
		"enemies": ["golem", "snow_wolf", "ice_shaman", "bat", "wyvern"],
		"flying": ["bat", "wyvern"], "shooter": "ice_shaman",
		"boss": "dragon", "world_tree": false, "poster_mode": false,
		"music": "phonk_mountain", "boss_music": "phonk_boss_mountain",
		"ambient": Color("#1a1d24"),
	},
	"otaku": {
		"name": "Комната Отаку", "ground": Color("#3a3044"), "ground2": Color("#4c3f5a"),
		"props": ["poster_girl_1", "poster_girl_2", "poster_girl_3", "poster_girl_4",
			"poster_girl_5", "poster_girl_6", "poster_game_1", "poster_game_2",
			"poster_game_3", "poster_game_4", "poster_game_5", "shelf", "tv", "pc_desk",
			"sofa", "figures"],
		"prop_count": 300,
		"enemies": ["succubus", "witch", "neko", "gyaru", "maid"],
		"flying": ["succubus", "witch"], "shooter": "succubus",
		"boss": "otaku_boss", "world_tree": false, "poster_mode": true,
		"music": "phonk_otaku", "boss_music": "phonk_boss_otaku",
		"ambient": Color("#1a1420"),
	},
}

# ---------------------------------------------------------------- враги
var enemies := {
	# --- Обычный лес
	"rat": {"name": "Лесная крыса", "sprite": "rat", "hp": 24, "speed": 88, "dmg": 8, "xp": 1,
		"scale": 0.62, "flying": false, "behavior": "chase"},
	"bandit": {"name": "Разбойник", "sprite": "bandit", "hp": 44, "speed": 74, "dmg": 11, "xp": 3,
		"scale": 0.6, "flying": false, "behavior": "chase",
		"shooter": {"cd": 2.2, "sprite": "dagger", "speed": 340, "dmg": 10, "range": 430, "scale": 0.7}},
	"boar": {"name": "Дикий кабан", "sprite": "boar", "hp": 62, "speed": 96, "dmg": 15, "xp": 3,
		"scale": 0.66, "flying": false, "behavior": "charge"},
	"crow": {"name": "Ворон", "sprite": "crow", "hp": 26, "speed": 104, "dmg": 9, "xp": 2,
		"scale": 0.58, "flying": true, "behavior": "chase"},
	"wasp": {"name": "Лесная оса", "sprite": "wasp", "hp": 32, "speed": 110, "dmg": 10, "xp": 2,
		"scale": 0.56, "flying": true, "behavior": "chase"},

	# --- Эльфийский лес
	"dark_elf": {"name": "Тёмный эльф", "sprite": "dark_elf", "hp": 54, "speed": 76, "dmg": 12, "xp": 3,
		"scale": 0.6, "flying": false, "behavior": "chase",
		"shooter": {"cd": 2.0, "sprite": "shadow_bolt", "speed": 310, "dmg": 12, "range": 470, "scale": 0.5,
			"tint": Color("#b06aff")}},
	"treant": {"name": "Осквернённый энт", "sprite": "treant", "hp": 150, "speed": 36, "dmg": 20, "xp": 6,
		"scale": 0.78, "flying": false, "behavior": "chase"},
	"hound": {"name": "Гончая тьмы", "sprite": "hound", "hp": 48, "speed": 102, "dmg": 13, "xp": 3,
		"scale": 0.64, "flying": false, "behavior": "charge"},
	"wraith": {"name": "Лесной призрак", "sprite": "wraith", "hp": 38, "speed": 98, "dmg": 11, "xp": 3,
		"scale": 0.62, "flying": true, "behavior": "chase", "alpha": 0.92},
	"wisp": {"name": "Блуждающий огонёк", "sprite": "wisp", "hp": 24, "speed": 108, "dmg": 8, "xp": 2,
		"scale": 0.6, "flying": true, "behavior": "chase"},

	# --- Горы
	"golem": {"name": "Скальный голем", "sprite": "golem", "hp": 175, "speed": 46, "dmg": 22, "xp": 7,
		"scale": 0.8, "flying": false, "behavior": "chase"},
	"snow_wolf": {"name": "Снежный волк", "sprite": "snow_wolf", "hp": 62, "speed": 100, "dmg": 14, "xp": 4,
		"scale": 0.66, "flying": false, "behavior": "charge"},
	"ice_shaman": {"name": "Ледяной шаман", "sprite": "ice_shaman", "hp": 60, "speed": 70, "dmg": 12, "xp": 4,
		"scale": 0.6, "flying": false, "behavior": "chase",
		"shooter": {"cd": 1.9, "sprite": "ice_shard", "speed": 390, "dmg": 13, "range": 490, "scale": 0.8}},
	"bat": {"name": "Летучая мышь", "sprite": "bat", "hp": 26, "speed": 108, "dmg": 9, "xp": 2,
		"scale": 0.56, "flying": true, "behavior": "chase"},
	"wyvern": {"name": "Виверна", "sprite": "wyvern", "hp": 95, "speed": 78, "dmg": 16, "xp": 6,
		"scale": 0.7, "flying": true, "behavior": "chase"},

	# --- Комната отаку
	"succubus": {"name": "Суккуб", "sprite": "succubus", "hp": 62, "speed": 78, "dmg": 12, "xp": 4,
		"scale": 0.6, "flying": true, "behavior": "chase",
		"shooter": {"cd": 1.8, "sprite": "heart", "speed": 300, "dmg": 12, "range": 450, "scale": 0.6}},
	"witch": {"name": "Ведьмочка на метле", "sprite": "witch", "hp": 58, "speed": 96, "dmg": 13, "xp": 4,
		"scale": 0.6, "flying": true, "behavior": "chase"},
	"neko": {"name": "Нэко-тян", "sprite": "neko", "hp": 46, "speed": 102, "dmg": 12, "xp": 3,
		"scale": 0.6, "flying": false, "behavior": "charge"},
	"gyaru": {"name": "Гяру с битой", "sprite": "gyaru", "hp": 74, "speed": 86, "dmg": 16, "xp": 4,
		"scale": 0.64, "flying": false, "behavior": "chase"},
	"maid": {"name": "Мейдочка с ножом", "sprite": "maid", "hp": 52, "speed": 106, "dmg": 12, "xp": 3,
		"scale": 0.58, "flying": false, "behavior": "charge"},
}

# ---------------------------------------------------------------- боссы
var bosses := {
	"bear_boss": {"name": "Огромный Чёрный Медведь", "sprite": "bear_boss", "hp": 2350, "speed": 64,
		"dmg": 26, "xp": 60, "scale": 0.92, "flying": false, "behavior": "chase",
		"patterns": ["charge", "slam", "roar"],
		"lines": ["Р-Р-РАААР!", "Хрусть..."]},
	"elf_king": {"name": "Осквернённый Король Эльфов", "sprite": "elf_king", "hp": 2200, "speed": 60,
		"dmg": 22, "xp": 60, "scale": 0.9, "flying": false, "behavior": "chase",
		"patterns": ["volley", "teleport", "summon"],
		"lines": ["Лес поглотит тебя!", "Тьма древних корней!"]},
	"dragon": {"name": "Дракон", "sprite": "dragon", "hp": 2750, "speed": 68, "dmg": 28, "xp": 80,
		"scale": 0.95, "flying": true, "behavior": "chase",
		"patterns": ["breath", "fireball", "dive"],
		"lines": ["РРРАААХ!", "Пепел и лёд!"]},
	"otaku_boss": {"name": "Лысеющий Отаку", "sprite": "otaku_boss", "hp": 2000, "speed": 72, "dmg": 20,
		"xp": 60, "scale": 0.86, "flying": false, "behavior": "chase",
		"patterns": ["throw_figures", "scream", "charge"],
		"lines": ["Где мои аниме фигурки?!", "Верните моих аниме-тянок!", "Ты трогал мои фигурки?!"]},
}

# ---------------------------------------------------------------- улучшения
# rarity: common | rare | epic | legendary — влияет на шанс выпадения карточки
const RARITY_NAMES := {"common": "Обычная", "rare": "Редкая", "epic": "Эпическая", "legendary": "Легендарная"}
const RARITY_COLORS := {
	"common": Color(0.78, 0.82, 0.9), "rare": Color(0.45, 0.78, 1.0),
	"epic": Color(0.78, 0.5, 1.0), "legendary": Color(1.0, 0.72, 0.25),
}
const RARITY_WEIGHTS := {"common": 100.0, "rare": 46.0, "epic": 20.0, "legendary": 6.5}

var upgrades := {
	# ---------------- Обычные (те, что были + «Сборщик»)
	"power": {"name": "Урон", "stat": "dmg", "value": 0.15, "max": 5, "icon": "icon_sword",
		"rarity": "common", "desc": "+15% ко всему урону."},
	"haste": {"name": "Скорость атаки", "stat": "atk", "value": 0.12, "max": 5, "icon": "icon_whirl",
		"rarity": "common", "desc": "+12% к скорости обычной атаки."},
	"swift": {"name": "Скорость передвижения", "stat": "move", "value": 0.10, "max": 5, "icon": "icon_dash",
		"rarity": "common", "desc": "+10% к скорости передвижения."},
	"vitality": {"name": "Живучесть", "stat": "hp", "value": 25, "max": 5, "icon": "icon_infinity",
		"rarity": "common", "desc": "+25 к макс. здоровью и лечение на 25."},
	"magnet": {"name": "Радиус подбора", "stat": "magnet", "value": 0.30, "max": 5, "icon": "icon_orb",
		"rarity": "common", "desc": "+30% к радиусу притяжения опыта."},
	"regen": {"name": "Регенерация", "stat": "regen", "value": 0.6, "max": 3, "icon": "icon_water",
		"rarity": "common", "desc": "+0.6 здоровья в секунду."},
	"wisdom": {"name": "Мудрость", "stat": "cooldown", "value": 0.08, "max": 5, "icon": "icon_void",
		"rarity": "common", "desc": "-8% к перезарядке способностей."},
	"agility": {"name": "Ловкость", "stat": "dash", "value": 0.15, "max": 3, "icon": "icon_tele",
		"rarity": "common", "desc": "-15% к перезарядке рывка."},
	"reach": {"name": "Размах", "stat": "area", "value": 0.10, "max": 5, "icon": "icon_kick",
		"rarity": "common", "desc": "+10% к радиусу и длине способностей."},
	"collector": {"name": "Сборщик", "stat": "xp", "value": 0.15, "max": 3, "icon": "icon_xp",
		"rarity": "common", "desc": "+15% к получаемому опыту."},
	# ---------------- Редкие
	"crit": {"name": "Критический удар", "stat": "crit", "value": 0.05, "max": 5, "icon": "icon_crit",
		"rarity": "rare", "desc": "+5% к шансу критического удара (урон x3)."},
	"vampirism": {"name": "Вампиризм", "stat": "lifesteal", "value": 0.03, "max": 3, "icon": "icon_vamp",
		"rarity": "rare", "desc": "3% от нанесённого урона восстанавливают здоровье."},
	"hit_slow": {"name": "Замедление", "stat": "hit_slow", "value": 0.15, "max": 2, "icon": "icon_slowhit",
		"rarity": "rare", "desc": "Попадания замедляют врагов на 15% на 1 сек."},
	"poison": {"name": "Ядовитость", "stat": "poison", "value": 0.05, "max": 3, "icon": "icon_poison",
		"rarity": "rare", "desc": "Атаки накладывают яд (урон 5% от базового в секунду, 3 сек)."},
	"burn": {"name": "Поджог", "stat": "burn", "value": 0.08, "max": 3, "icon": "icon_burn",
		"rarity": "rare", "desc": "Атаки поджигают врагов (урон 8% от базового в секунду, 2 сек)."},
	"chain": {"name": "Цепная реакция", "stat": "chain", "value": 0.15, "max": 3, "icon": "icon_chain",
		"rarity": "rare", "desc": "При убийстве врага есть 15% шанс взрыва (урон по области)."},
	"hit_shield": {"name": "Щит", "stat": "hit_shield", "value": 1.0, "max": 2, "icon": "icon_shield_up",
		"rarity": "rare", "desc": "Раз в 10 сек поглощает один удар (2 ур. — раз в 7 сек)."},
	# ---------------- Эпические
	"double": {"name": "Двойной удар", "stat": "double", "value": 0.15, "max": 2, "icon": "icon_double",
		"rarity": "epic", "desc": "15% шанс нанести удар дважды."},
	"bloodthirst": {"name": "Жажда крови", "stat": "bloodthirst", "value": 0.10, "max": 2, "icon": "icon_bloodthirst",
		"rarity": "epic", "desc": "+10% к урону, если здоровье ниже 50%."},
	"rage": {"name": "Ярость", "stat": "rage", "value": 0.15, "max": 2, "icon": "icon_rage",
		"rarity": "epic", "desc": "+15% к скорости атаки, если здоровье ниже 30%."},
	"magnet_field": {"name": "Магнитное поле", "stat": "magnet_field", "value": 150.0, "max": 2,
		"icon": "icon_magnet_field", "rarity": "epic",
		"desc": "Притягивает все сферы опыта в радиусе 150 пикселей."},
	"blood_feast": {"name": "Кровавый пир", "stat": "blood_feast", "value": 0.01, "max": 3, "icon": "icon_feast",
		"rarity": "epic", "desc": "Убийства восстанавливают 1% здоровья."},
	# ---------------- Легендарные
	"immortal": {"name": "Бессмертие", "stat": "immortal", "value": 1.0, "max": 2, "icon": "icon_immortal",
		"rarity": "legendary",
		"desc": "Раз в 60 сек при смертельном уроне здоровье остаётся на 1 ед. (2 ур. — раз в 40 сек)."},
	"meteor": {"name": "Метеоритный дождь", "stat": "meteor", "value": 1.0, "max": 3, "icon": "icon_meteor",
		"rarity": "legendary", "desc": "Раз в 8 сек падает метеор в случайного врага (урон по области)."},
	"rewind": {"name": "Время назад", "stat": "rewind", "value": 1.0, "max": 2, "icon": "icon_rewind",
		"rarity": "legendary", "desc": "Раз в 45 сек откатывает здоровье к значению 5 секунд назад."},
}

func random_location() -> String:
	return locations.keys()[randi() % locations.size()]

func sprite_path(sprite_name: String) -> String:
	return "res://assets/sprites/%s.png" % sprite_name

func prop_path(prop_name: String) -> String:
	return "res://assets/props/%s.png" % prop_name

func fx_path(fx_name: String) -> String:
	return "res://assets/fx/%s.png" % fx_name

func icon_path(icon_name: String) -> String:
	return "res://assets/icons/%s.png" % icon_name


## Один кадр спрайта-полосы для интерфейса (карточки, заставка, детали).
## Герои — 8 кадров (кадр 4 = стойка), мобы/боссы/призывы — 4 кадра.
func frame_tex(sprite_name: String, frames: int = 8, frame: int = 4) -> Texture2D:
	var path := sprite_path(sprite_name)
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path)
	if frames <= 1:
		return tex
	var at := AtlasTexture.new()
	at.atlas = tex
	var fw := int(tex.get_width() / frames)
	at.region = Rect2(int(fw * clampi(frame, 0, frames - 1)), 0, fw, tex.get_height())
	return at
