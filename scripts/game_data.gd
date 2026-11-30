extends Node

const BUILDINGS: Dictionary = {
	"conyard": {
		"id": "conyard",
		"name_th": "ฐานแม่ (ConYard)",
		"category": "special",
		"cost": 0,
		"build_time": 1.0,
		"hp": 1500,
		"size": Vector2i(3, 3),
		"power": 50,
		"sight": 8,
		"armor": "building",
		"requires": [],
		"desc": "ศูนย์บัญชาการหลัก ใช้ปลดล็อกการสร้างฐานทั้งหมด"
	},
	"power": {
		"id": "power",
		"name_th": "โรงไฟฟ้า",
		"category": "building",
		"cost": 600,
		"build_time": 4.0,
		"hp": 650,
		"size": Vector2i(2, 2),
		"power": 100,
		"sight": 6,
		"armor": "building",
		"requires": ["conyard"],
		"desc": "ผลิตไฟฟ้า +100 หน่วย หากไฟตกจะผลิตช้าและป้อมแสงหยุดยิง"
	},
	"refinery": {
		"id": "refinery",
		"name_th": "โรงแร่ (+รถขุดฟรี)",
		"category": "building",
		"cost": 1500,
		"build_time": 7.0,
		"hp": 950,
		"size": Vector2i(3, 3),
		"power": -30,
		"sight": 7,
		"armor": "building",
		"requires": ["conyard", "power"],
		"desc": "หลอมแร่เป็นเงิน แถมฟรีรถขุดแร่ 1 คันทันทีเมื่อวางเสร็จ!"
	},
	"barracks": {
		"id": "barracks",
		"name_th": "ค่ายทหาร",
		"category": "building",
		"cost": 500,
		"build_time": 4.5,
		"hp": 700,
		"size": Vector2i(2, 2),
		"power": -20,
		"sight": 6,
		"armor": "building",
		"requires": ["conyard", "power"],
		"desc": "ฝึกทหารราบปืนกลและพลจรวดต่อสู้อากาศยาน"
	},
	"war_factory": {
		"id": "war_factory",
		"name_th": "โรงงานรถถัง",
		"category": "building",
		"cost": 1800,
		"build_time": 8.0,
		"hp": 1200,
		"size": Vector2i(3, 3),
		"power": -40,
		"sight": 7,
		"armor": "building",
		"requires": ["conyard", "refinery"],
		"desc": "ผลิตรถขุดแร่ รถถังหลัก รถยิงแสง และรถฐานแม่ MCV"
	},
	"radar": {
		"id": "radar",
		"name_th": "ศูนย์เรดาร์/อากาศยาน",
		"category": "building",
		"cost": 1100,
		"build_time": 6.5,
		"hp": 800,
		"size": Vector2i(2, 2),
		"power": -50,
		"sight": 10,
		"armor": "building",
		"requires": ["conyard", "war_factory"],
		"desc": "เปิดเรดาร์เต็มรูปแบบ และปลดล็อกรถ Prism กับบอลลูน Kirov!"
	},
	"pillbox": {
		"id": "pillbox",
		"name_th": "ป้อมปืนกล",
		"category": "defense",
		"cost": 500,
		"build_time": 4.0,
		"hp": 550,
		"size": Vector2i(1, 1),
		"power": -15,
		"sight": 7,
		"armor": "building",
		"attack_range": 5.5,
		"damage": 22.0,
		"fire_rate": 0.45,
		"anti_air": false,
		"needs_power": false,
		"weapon_fx": "mgun",
		"requires": ["conyard", "barracks"],
		"desc": "บังเกอร์ปืนกล ยิงทหารและรถเบาได้แม้ไฟตก"
	},
	"prism_tower": {
		"id": "prism_tower",
		"name_th": "ป้อมเสาแสง Prism",
		"category": "defense",
		"cost": 1200,
		"build_time": 6.5,
		"hp": 700,
		"size": Vector2i(1, 1),
		"power": -60,
		"sight": 8,
		"armor": "building",
		"attack_range": 8.0,
		"damage": 115.0,
		"fire_rate": 1.65,
		"anti_air": true,
		"needs_power": true,
		"weapon_fx": "prism",
		"requires": ["conyard", "radar"],
		"desc": "ยิงลำแสงพลังทำลายสูงทั้งบกและอากาศ (ต้องมีไฟฟ้าเพียงพอ!)"
	}
}

const UNITS: Dictionary = {
	"gi": {
		"id": "gi",
		"name_th": "ทหารปืนกล (GI)",
		"category": "infantry",
		"producer": "barracks",
		"cost": 200,
		"build_time": 2.5,
		"hp": 130,
		"speed": 2.3,
		"sight": 6,
		"armor": "infantry",
		"attack_range": 4.5,
		"damage": 15.0,
		"fire_rate": 0.55,
		"flying": false,
		"anti_air": false,
		"splash": 0.0,
		"weapon_fx": "mgun",
		"requires": ["barracks"],
		"side": "allies",
		"desc": "ทหารราบฝ่ายพันธมิตร สร้างไว ป้องกันฐานช่วงต้นเกม"
	},
	"rocketeer": {
		"id": "rocketeer",
		"name_th": "พลจรวด (Anti-Air)",
		"category": "infantry",
		"producer": "barracks",
		"cost": 350,
		"build_time": 3.5,
		"hp": 145,
		"speed": 2.1,
		"sight": 7,
		"armor": "infantry",
		"attack_range": 6.2,
		"damage": 36.0,
		"fire_rate": 1.15,
		"flying": false,
		"anti_air": true,
		"splash": 0.4,
		"weapon_fx": "rocket",
		"requires": ["barracks"],
		"desc": "ยิงจรวดเจาะเกราะ โจมตีได้ทั้งรถถังและบอลลูน Kirov บนฟ้า!"
	},
	"miner": {
		"id": "miner",
		"name_th": "รถขุดแร่ (Miner)",
		"category": "vehicle",
		"producer": "war_factory",
		"cost": 1000,
		"build_time": 5.5,
		"hp": 650,
		"speed": 2.1,
		"sight": 6,
		"armor": "vehicle",
		"attack_range": 0.0,
		"damage": 0.0,
		"fire_rate": 1.0,
		"flying": false,
		"anti_air": false,
		"splash": 0.0,
		"weapon_fx": "none",
		"requires": ["war_factory", "refinery"],
		"desc": "วิ่งเก็บแร่ทอง ($450) และแร่เพชรสีม่วง ($900) อัตโนมัติ"
	},
	"tank": {
		"id": "tank",
		"name_th": "รถถังหลัก (Tank)",
		"category": "vehicle",
		"producer": "war_factory",
		"cost": 750,
		"build_time": 5.0,
		"hp": 520,
		"speed": 2.4,
		"sight": 7,
		"armor": "vehicle",
		"attack_range": 5.5,
		"damage": 58.0,
		"fire_rate": 1.25,
		"flying": false,
		"anti_air": false,
		"splash": 0.5,
		"weapon_fx": "cannon",
		"requires": ["war_factory"],
		"desc": "รถถังประจัญบาน เกราะหนา คล่องตัว เป็นกำลังหลักของกองทัพ"
	},
	"prism_tank": {
		"id": "prism_tank",
		"name_th": "รถยิงแสง (Prism)",
		"category": "vehicle",
		"producer": "war_factory",
		"cost": 1250,
		"build_time": 7.0,
		"hp": 320,
		"speed": 2.0,
		"sight": 8,
		"armor": "vehicle",
		"attack_range": 7.2,
		"damage": 95.0,
		"fire_rate": 1.9,
		"flying": false,
		"anti_air": false,
		"splash": 1.0,
		"weapon_fx": "prism",
		"requires": ["war_factory", "radar"],
		"side": "allies",
		"desc": "ยิงลำแสงระยะไกล ชิ่งกระจายความเสียหายรอบเป้าหมาย!"
	},
	"kirov": {
		"id": "kirov",
		"name_th": "บอลลูน Kirov",
		"category": "vehicle",
		"producer": "war_factory",
		"cost": 2000,
		"build_time": 10.0,
		"hp": 1400,
		"speed": 1.35,
		"sight": 8,
		"armor": "air",
		"attack_range": 2.6,
		"damage": 240.0,
		"fire_rate": 2.2,
		"flying": true,
		"anti_air": false,
		"splash": 1.8,
		"weapon_fx": "bomb",
		"requires": ["war_factory", "radar"],
		"side": "soviet",
		"desc": "เรือเหาะเกราะหนักของโซเวียต บินข้ามน้ำและกำแพง ทิ้งระเบิดถล่มฐานราบคาบ!"
	},
	"mcv": {
		"id": "mcv",
		"name_th": "รถฐานแม่ (MCV)",
		"category": "vehicle",
		"producer": "war_factory",
		"cost": 2000,
		"build_time": 9.5,
		"hp": 900,
		"speed": 1.6,
		"sight": 7,
		"armor": "vehicle",
		"attack_range": 0.0,
		"damage": 0.0,
		"fire_rate": 1.0,
		"flying": false,
		"anti_air": false,
		"splash": 0.0,
		"weapon_fx": "none",
		"requires": ["war_factory"],
		"desc": "กดปุ่ม [D] หรือดับเบิลคลิกเพื่อกางเป็นฐานแม่ (ConYard) แห่งใหม่"
	},
	"conscript": {
		"id": "conscript",
		"name_th": "ทหารเกณฑ์ (Conscript)",
		"category": "infantry",
		"producer": "barracks",
		"cost": 100,
		"build_time": 1.8,
		"hp": 110,
		"speed": 2.3,
		"sight": 6,
		"armor": "infantry",
		"attack_range": 4.0,
		"damage": 11.0,
		"fire_rate": 0.6,
		"flying": false,
		"anti_air": false,
		"splash": 0.0,
		"weapon_fx": "mgun",
		"requires": ["barracks"],
		"side": "soviet",
		"desc": "ทหารราบโซเวียตราคาถูกมาก สร้างไว ใช้จำนวนเข้าสู้"
	},
	"seal": {
		"id": "seal",
		"name_th": "หน่วยซีล (Navy SEAL)",
		"category": "infantry",
		"producer": "barracks",
		"cost": 1000,
		"build_time": 6.0,
		"hp": 220,
		"speed": 2.6,
		"sight": 7,
		"armor": "infantry",
		"attack_range": 4.8,
		"damage": 32.0,
		"fire_rate": 0.5,
		"flying": false,
		"anti_air": false,
		"splash": 0.0,
		"weapon_fx": "seal",
		"requires": ["barracks", "radar"],
		"country": "usa",
		"desc": "ยอดหน่วยรบพิเศษสหรัฐฯ กวาดทหารราบ และวางระเบิด C4 ทำลายอาคารได้รวดเร็ว"
	},
	"sniper": {
		"id": "sniper",
		"name_th": "พลซุ่มยิง (Sniper)",
		"category": "infantry",
		"producer": "barracks",
		"cost": 600,
		"build_time": 4.5,
		"hp": 120,
		"speed": 2.1,
		"sight": 10,
		"armor": "infantry",
		"attack_range": 9.5,
		"damage": 150.0,
		"fire_rate": 1.9,
		"flying": false,
		"anti_air": false,
		"splash": 0.0,
		"weapon_fx": "sniper",
		"requires": ["barracks", "radar"],
		"country": "britain",
		"desc": "มือปืนอังกฤษ ยิงไกลมาก นัดเดียวจอดทหารราบ แต่ทำอะไรรถไม่ได้"
	},
	"desolator": {
		"id": "desolator",
		"name_th": "Desolator (อาวุธรังสี)",
		"category": "infantry",
		"producer": "barracks",
		"cost": 600,
		"build_time": 5.0,
		"hp": 180,
		"speed": 1.9,
		"sight": 7,
		"armor": "infantry",
		"attack_range": 5.0,
		"damage": 40.0,
		"fire_rate": 1.0,
		"flying": false,
		"anti_air": false,
		"splash": 1.3,
		"weapon_fx": "rad",
		"requires": ["barracks", "radar"],
		"country": "iraq",
		"desc": "ทหารอิรักพ่นรังสีปรมาณู กวาดทหารราบที่จับกลุ่มกันได้ทั้งแถบ"
	},
	"tank_destroyer": {
		"id": "tank_destroyer",
		"name_th": "รถถังพิฆาต (Tank Destroyer)",
		"category": "vehicle",
		"producer": "war_factory",
		"cost": 900,
		"build_time": 6.0,
		"hp": 450,
		"speed": 2.3,
		"sight": 7,
		"armor": "vehicle",
		"attack_range": 6.0,
		"damage": 85.0,
		"fire_rate": 1.4,
		"flying": false,
		"anti_air": false,
		"splash": 0.0,
		"weapon_fx": "td",
		"requires": ["war_factory"],
		"country": "germany",
		"desc": "รถล่ารถถังของเยอรมนี ปืนใหญ่ลำกล้องยาวเจาะเกราะหนัก แต่อ่อนต่อทหารราบ"
	},
	"tesla_tank": {
		"id": "tesla_tank",
		"name_th": "รถถังเทสลา (Tesla Tank)",
		"category": "vehicle",
		"producer": "war_factory",
		"cost": 900,
		"build_time": 6.0,
		"hp": 480,
		"speed": 2.2,
		"sight": 7,
		"armor": "vehicle",
		"attack_range": 4.8,
		"damage": 70.0,
		"fire_rate": 1.3,
		"flying": false,
		"anti_air": false,
		"splash": 0.0,
		"weapon_fx": "tesla",
		"requires": ["war_factory"],
		"country": "russia",
		"desc": "รถถังรัสเซียยิงสายฟ้าไฟฟ้าแรงสูง ใช้ได้ดีทั้งกับทหารและรถถัง"
	},
	"black_eagle": {
		"id": "black_eagle",
		"name_th": "เครื่องบิน Black Eagle",
		"category": "vehicle",
		"producer": "radar",
		"cost": 1200,
		"build_time": 7.0,
		"hp": 250,
		"speed": 4.2,
		"sight": 9,
		"armor": "air",
		"attack_range": 4.2,
		"damage": 160.0,
		"fire_rate": 2.4,
		"flying": true,
		"anti_air": false,
		"splash": 0.8,
		"weapon_fx": "missile",
		"requires": ["radar"],
		"country": "korea",
		"desc": "เครื่องบินขับไล่เกาหลีใต้ บินเร็ว ยิงขีปนาวุธถล่มรถถังและฐาน"
	}
}

# Weapon effectiveness vs armor class (RA2-style "Verses" table)
const WEAPON_VS_ARMOR: Dictionary = {
	"mgun":   {"infantry": 1.0,  "vehicle": 0.3,  "air": 0.5,  "building": 0.25},
	"cannon": {"infantry": 0.45, "vehicle": 1.0,  "air": 0.0,  "building": 0.75},
	"rocket": {"infantry": 0.4,  "vehicle": 0.95, "air": 1.25, "building": 0.55},
	"prism":  {"infantry": 1.0,  "vehicle": 0.8,  "air": 0.85, "building": 1.0},
	"bomb":   {"infantry": 0.9,  "vehicle": 1.0,  "air": 0.0,  "building": 1.4},
	"seal":   {"infantry": 1.0,  "vehicle": 0.25, "air": 0.0,  "building": 3.0},
	"sniper": {"infantry": 1.0,  "vehicle": 0.05, "air": 0.0,  "building": 0.05},
	"rad":    {"infantry": 1.0,  "vehicle": 0.4,  "air": 0.0,  "building": 0.25},
	"td":     {"infantry": 0.2,  "vehicle": 1.4,  "air": 0.0,  "building": 0.5},
	"tesla":  {"infantry": 1.0,  "vehicle": 0.9,  "air": 0.0,  "building": 0.7},
	"missile": {"infantry": 0.5, "vehicle": 1.2,  "air": 0.0,  "building": 0.9}
}


static func weapon_mult(fx: String, armor: String) -> float:
	var row: Dictionary = WEAPON_VS_ARMOR.get(fx, {})
	return float(row.get(armor, 1.0))


const BUILD_ORDER_TABS: Dictionary = {
	"building": ["power", "refinery", "barracks", "war_factory", "radar"],
	"defense": ["pillbox", "prism_tower"],
	"infantry": ["gi", "conscript", "rocketeer", "sniper", "seal", "desolator"],
	"vehicle": ["miner", "tank", "tank_destroyer", "tesla_tank", "prism_tank", "kirov", "black_eagle", "mcv"]
}

# Playable nations. Each belongs to a side (Allies / Soviets) which decides the basic
# infantry and super-unit, plus one special unit only that country can train (RA2 style).
const COUNTRIES: Dictionary = {
	"usa": {
		"name_th": "สหรัฐอเมริกา", "name_en": "America", "side": "allies",
		"flag": [Color(0.70, 0.12, 0.16), Color(0.95, 0.95, 0.95), Color(0.10, 0.18, 0.45)],
		"special": "seal", "desc": "หน่วยพิเศษ: Navy SEAL ยอดนักรบที่วางระเบิดทำลายอาคารได้ไว"
	},
	"korea": {
		"name_th": "เกาหลีใต้", "name_en": "Korea", "side": "allies",
		"flag": [Color(0.95, 0.95, 0.95), Color(0.80, 0.10, 0.18), Color(0.05, 0.25, 0.62)],
		"special": "black_eagle", "desc": "หน่วยพิเศษ: เครื่องบิน Black Eagle ถล่มรถถังจากฟ้า (สร้างที่ศูนย์เรดาร์)"
	},
	"germany": {
		"name_th": "เยอรมนี", "name_en": "Germany", "side": "allies",
		"flag": [Color(0.08, 0.08, 0.08), Color(0.85, 0.08, 0.08), Color(1.0, 0.80, 0.0)],
		"special": "tank_destroyer", "desc": "หน่วยพิเศษ: รถถังพิฆาต ปืนเจาะเกราะแรงที่สุดในสนามรบ"
	},
	"britain": {
		"name_th": "สหราชอาณาจักร", "name_en": "Great Britain", "side": "allies",
		"flag": [Color(0.0, 0.14, 0.49), Color(0.95, 0.95, 0.95), Color(0.78, 0.06, 0.18)],
		"special": "sniper", "desc": "หน่วยพิเศษ: พลซุ่มยิง ยิงไกล นัดเดียวจอดทหารราบ"
	},
	"russia": {
		"name_th": "รัสเซีย", "name_en": "Russia", "side": "soviet",
		"flag": [Color(0.95, 0.95, 0.95), Color(0.0, 0.22, 0.65), Color(0.84, 0.10, 0.12)],
		"special": "tesla_tank", "desc": "หน่วยพิเศษ: รถถังเทสลา ยิงสายฟ้าไฟฟ้าแรงสูง"
	},
	"iraq": {
		"name_th": "อิรัก", "name_en": "Iraq", "side": "soviet",
		"flag": [Color(0.80, 0.07, 0.15), Color(0.95, 0.95, 0.95), Color(0.08, 0.08, 0.08)],
		"special": "desolator", "desc": "หน่วยพิเศษ: Desolator พ่นรังสีกวาดทหารราบทั้งแถบ"
	}
}

const COUNTRY_ORDER: Array = ["usa", "korea", "germany", "britain", "russia", "iraq"]


static func country_side(country: String) -> String:
	return str(COUNTRIES.get(country, COUNTRIES["usa"])["side"])


# Can a player of this country ever train/build this item? (tech requirements aside)
static func is_item_available(country: String, item_id: String) -> bool:
	var def: Dictionary = {}
	if UNITS.has(item_id):
		def = UNITS[item_id]
	elif BUILDINGS.has(item_id):
		def = BUILDINGS[item_id]
	else:
		return false
	if def.has("country") and str(def["country"]) != country:
		return false
	if def.has("side") and str(def["side"]) != country_side(country):
		return false
	return true
