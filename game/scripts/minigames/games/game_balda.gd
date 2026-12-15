extends MinigameBase

# 5x5 Balda Word Board Game with centered top board, side opponent word-lists, bottom keyboard,
# and native dictionaries for all 18 alphabetic languages (fallback to English for CJK/Indic/RTL/Thai).

const GRID_N := 5
const BOARD_ORG := Vector2(225.0, 10.0)
const CELL := 38.0

const LEFT_PANEL := Rect2(12.0, 10.0, 202.0, 190.0)
const RIGHT_PANEL := Rect2(426.0, 10.0, 202.0, 190.0)
const BTN_SUBMIT := Rect2(12.0, 236.0, 202.0, 28.0)
const BTN_CANCEL := Rect2(226.0, 236.0, 188.0, 28.0)
const BTN_PASS := Rect2(426.0, 236.0, 202.0, 28.0)

const BALDA_LANGS := {
	"uk": {
		"keys": "АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯ",
		"seeds": ["КАЗКА", "МІСТО", "СОКІЛ", "ВІТЕР", "ОЗЕРО", "ЗІРКА", "КНИГА", "СЛОВО", "СОНЦЕ", "ВЕСНА", "КВІТИ", "ЗЕМЛЯ"],
		"words": [
			"КАЗКА", "МІСТО", "СОКІЛ", "ВІТЕР", "ОЗЕРО", "ЗІРКА", "КНИГА", "СЛОВО", "КІТ", "ЛІС",
			"ДІМ", "НІЧ", "СІК", "ТІК", "МІР", "САД", "ДАР", "СИР", "РІК", "БІК", "СОН", "ТОН",
			"ДУБ", "ЗУБ", "ЖУК", "РАК", "ЛАК", "МАК", "БАК", "ПАР", "ГАЗ", "ЧАС", "ВІК", "РОТ",
			"ГОЛ", "БІЙ", "РІЙ", "ВІЛ", "ДІД", "БАЛ", "ЗАЛ", "ВАЛ", "ЛОВ", "БІГ", "ДИМ", "ЗІР",
			"ВОР", "КУБ", "ДУХ", "РУХ", "КУТ", "ШУМ", "ГОРА", "МОРЕ", "ПОЛЕ", "НЕБО", "РІКА",
			"РУКА", "НОГА", "ОКО", "ВУХО", "СЕЛО", "ДИВО", "СИЛА", "ВІРА", "ВОЛЯ", "ДОЛЯ",
			"ВЕЖА", "РАМА", "ЛУК", "МЕЧ", "ЩИТ", "ТРОН", "КЛЮЧ", "СЕЙФ", "ДАХ", "СХІД", "ЗАХІД",
			"ПОРТ", "МОСТ", "ШТОРМ", "ДОЩ", "СНІГ", "ГРОМ", "ЛІТО", "ЗИМА", "ДЕНЬ", "КАВА", "ЧАЙ",
			"ВИНО", "ХЛІБ", "СІЛЬ", "МЕД", "ГРИБ", "СЛИВА", "ВИШНЯ", "КАВУН", "БАНАН", "ГРУША",
			"ТРАСА", "КОЛО", "ШИНА", "ПЕТЛЯ", "БОЛІД", "СТАРТ", "ФІНІШ", "ІСКРА", "СЯЙВО", "ТІНЬ",
			"ЗВУК", "НОТА", "РИТМ", "ТЕМП", "АРКА", "ЗАМОК", "КАРТА", "ФІШКА", "ЛАД", "КРОК",
			"СОСНА", "ПТАХ", "СОВА", "ЛИС", "ОЛЕНЬ", "КАЧКА", "ТРАВА", "ВОДА", "ЗЕМЛЯ", "ХМАРА",
			"ЗОЛОТО", "БРОНЗА", "КАМІНЬ", "СКЕЛЯ", "ДОЛИНА", "КУБОК", "ПРАПОР", "СКАРБ", "САПФІР",
			"ВОГОНЬ", "МОРОЗ", "РАНОК", "ВЕЧІР", "ОСІНЬ", "ВЕСНА", "ДРУГ", "СЛУХ", "СВІТ", "КОТ",
			"ЛАПА", "ХВІСТ", "РОГИ", "КРИЛО", "ДЗЬОБ", "ГІЛКА", "ЛИСТ", "КОРІНЬ", "ПЛОД", "ЦВІТ",
			"МАМА", "ТАТО", "БРАТ", "СИН", "ОРАЧ", "РОСА", "ТУМАН", "ГІСТЬ", "ЦАР", "ПАН",
			"ТОРТ", "СУП", "КАША", "БОРЩ", "МЯСО", "РИБА", "ІКРА", "КОРА", "БОРТ", "ВАЗА",
			"СТОЛ", "ЛАВА", "ЛІЖКО", "ВІКНО", "ДВЕРІ", "СТІНА", "СТЕЛЯ", "ПІДВАЛ", "ГОРИЩЕ", "БІР",
			"СОНЦЕ", "КВІТИ", "ПІСНЯ", "ТАНЕЦЬ", "МУЗИКА", "ГІТАРА", "СКРИПКА", "БЕРЕГ", "ОСТРІВ",
			"ПОЇЗД", "РАКЕТА", "КОСМОС", "ПЛАНЕТА", "ОРБІТА", "МАЯК", "ПАРУС", "ЯКІР", "ШХУНА",
			"ЗБРОЯ", "ШОЛОМ", "ЛАТИ", "СТРІЛА", "КОРОНА", "КНЯЗЬ", "ВОЇН", "ПАЛАЦ", "ТЮРМА",
			"ДОБРО", "ПРАВДА", "МРІЯ", "ЩАСТЯ", "СМІХ", "РАДІСТЬ", "СПОКІЙ", "ТИША", "СВІТАН",
			"ЛИСТОК", "ЯБЛУКО", "ГРУДКА", "КРИГА", "КРІТ", "ВОВК", "ЗАЄЦЬ", "БІЛКА", "ЇЖАК", "ОРЕЛ",
			"НАС", "САН", "ВЕС", "ВЕСНИ", "НАВЕС", "ВЕСЛО"
		]
	},
	"en": {
		"keys": "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
		"seeds": ["HOUSE", "STONE", "WATER", "LIGHT", "TRAIN", "PLANT", "WORLD", "EARTH", "SMILE", "BRAIN", "RIVER", "MUSIC"],
		"words": [
			"HOUSE", "HOUSES", "MOUSE", "HORSE", "SHORE", "SHARE", "STARE", "STONE", "STONES", "TONE", "TONES",
			"BONE", "CONE", "ZONE", "NONE", "ONE", "SUN", "RUN", "FUN", "GUN", "SON", "WON", "TON", "NOT",
			"HOT", "POT", "LOT", "DOT", "GOT", "CAT", "BAT", "HAT", "MAT", "RAT", "SAT", "FAT", "CAR", "BAR",
			"JAR", "TAR", "WAR", "FAR", "STAR", "START", "CART", "PART", "DART", "ART", "ARM", "FARM", "HARM",
			"WARM", "WATER", "LATER", "MATER", "HATER", "WAIT", "WAKE", "LAKE", "MAKE", "TAKE", "CAKE", "BAKE",
			"SAKE", "LINE", "FINE", "MINE", "NINE", "PINE", "WINE", "VINE", "TIME", "LIME", "DIME", "LIGHT",
			"NIGHT", "RIGHT", "SIGHT", "MIGHT", "FIGHT", "TIGHT", "BRIGHT", "FLIGHT", "TRAIN", "BRAIN", "GRAIN",
			"RAIN", "PAIN", "MAIN", "GAIN", "CHAIN", "PLAIN", "PLANT", "PLAN", "PLAY", "CLAY", "STAY", "TRAY",
			"PRAY", "WAY", "DAY", "SAY", "MAY", "PAY", "RAY", "LAY", "BAY", "WORLD", "WORD", "WORK", "WORM",
			"WORN", "HORN", "CORN", "BORN", "TORN", "EARTH", "HEART", "HEAR", "HEAT", "BEAT", "SEAT", "MEAT",
			"NEAT", "TEAM", "BEAM", "SEAM", "STEAM", "STREAM", "DREAM", "CREAM", "SMILE", "MILE", "PILE", "TILE",
			"FILE", "WHILE", "RIVER", "LIVER", "DIVER", "EVER", "OVER", "COVER", "LOVER", "ROVER", "SILVER",
			"MUSIC", "MAGIC", "LOGIC", "BASIC", "TREE", "FREE", "THREE", "GREEN", "QUEEN", "SCREEN", "SLEEP",
			"SHEEP", "DEEP", "KEEP", "WEEP", "BOOK", "LOOK", "COOK", "HOOK", "TOOK", "GOOD", "WOOD", "FOOD",
			"MOOD", "HOOD", "COOL", "POOL", "TOOL", "FOOL", "MOON", "SOON", "NOON", "SPOON", "ROOM", "BOOM",
			"ZOOM", "WIND", "MIND", "FIND", "KIND", "BLIND", "HAND", "LAND", "SAND", "BAND", "STAND", "GOLD",
			"COLD", "HOLD", "BOLD", "FOLD", "TOLD", "SOLD", "OLD", "FIRE", "WIRE", "TIRE", "HIRE", "BIRD",
			"SHIP", "SHOP", "STOP", "DROP", "CROP", "TOP", "POP", "HOP", "MOP", "COP", "BOX", "FOX", "SIX",
			"MIX", "FIX", "WAX", "TAX", "MAX", "SKY", "FLY", "DRY", "CRY", "TRY", "FRY", "SPY", "SHY", "EYE",
			"DYE", "BYE", "ICE", "RICE", "NICE", "MICE", "DICE", "PRICE", "SLICE", "SPICE", "TWICE", "SPACE",
			"PLACE", "FACE", "RACE", "PACE", "GRACE", "TRACE", "GAME", "NAME", "SAME", "CAME", "FAME", "TAME",
			"FLAME", "FRAME", "STAGE", "PAGE", "CAGE", "RAGE", "WAGE", "AGE", "ACE", "USE", "USER", "HOSE", "ROSE", "NOSE"
		]
	},
	"ru": {
		"keys": "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ",
		"seeds": ["ГОРОД", "ВЕТЕР", "ОЗЕРО", "ЗЕМЛЯ", "КНИГА", "СЛОВО", "БЕРЕГ", "МОРОЗ", "ВЕСНА", "МЕЧТА", "ПЕСНЯ", "ТРАВА"],
		"words": [
			"ГОРОД", "ГОРОДА", "РОД", "ГОД", "ДОМ", "КОТ", "КИТ", "ЛЕС", "САД", "СОН", "НОС", "РОТ", "МИР",
			"ДАР", "СЫР", "ПАР", "ЖАР", "ШАР", "ЧАС", "ВЕК", "БОЙ", "РОЙ", "ЛУЧ", "МЕЧ", "ЩИТ", "КЛЮЧ",
			"ВЕТЕР", "ВЕТРА", "ВЕЕР", "ОЗЕРО", "ЗЕРНО", "ЗЕМЛЯ", "МОРЕ", "ПОЛЕ", "НЕБО", "РЕКА", "ГОРА",
			"ВОДА", "ОГОНЬ", "ДЫМ", "ЛЁД", "СНЕГ", "ДОЖДЬ", "ГРОМ", "ТУЧА", "ТРАВА", "ЦВЕТОК", "ЛИСТ",
			"ДУБ", "СОСНА", "БЕРЁЗА", "ВОЛК", "ЛИСА", "СОКОЛ", "ОРЁЛ", "СОВА", "РЫБА", "КНИГА", "СЛОВО",
			"СТОЛ", "СТУЛ", "ОКНО", "ДВЕРЬ", "СТЕНА", "КРЫША", "ПОЛ", "МОСТ", "ПОРТ", "ПОЕЗД", "БЕРЕГ",
			"ВОЛНА", "ОСТРОВ", "КАМЕНЬ", "СКАЛА", "ПЕСОК", "МОРОЗ", "ЗИМА", "ЛЕТО", "ОСЕНЬ", "ВЕСНА",
			"УТРО", "ДЕНЬ", "ВЕЧЕР", "НОЧЬ", "МЕЧТА", "ПЕСНЯ", "СКАЗКА", "ТАЙНА", "ЧУДО", "СИЛА", "ВОЛЯ",
			"ДУША", "ДРУГ", "БРАТ", "ОТЕЦ", "МАТЬ", "СЫН", "ГОСТЬ", "ХЛЕБ", "СОЛЬ", "МЁД", "ЧАЙ", "КОФЕ",
			"ТОРТ", "СУП", "КАША", "ЯБЛОКО", "ГРУША", "СЛИВА", "АРБУЗ", "ЗВЕЗДА", "СОЛНЦЕ", "ЛУНА",
			"РАКЕТА", "ЗВУК", "НОТА", "РИТМ", "СВЕТ", "ТЕНЬ", "ИСКРА", "ЗОЛОТО", "АЛМАЗ", "КОРОНА",
			"ТРОН", "ЗАМОК", "БАШНЯ", "ВОИН", "ЦАРЬ", "ПАРУС", "ЯКОРЬ", "СТАРТ", "ФИНИШ", "КУБОК",
			"ФЛАГ", "ШКОЛА", "УРОК", "ЗНАК", "КРУГ", "УГОЛ", "ПУТЬ", "ШАГ", "БЕГ", "СМЕХ", "ТРУД", "ИГРА",
			"СПОРТ", "ГОЛ", "МЯЧ", "ОКО", "УХО", "ЛАПА", "РАК", "МАК", "ЛАК", "БАК", "СЕТЬ", "ПЕЧЬ", "РЕЧЬ",
			"ЗЕМЛИ", "МЕЛЬ", "ЕЛЬ", "МЕЛИ", "ЗЛА", "ЗЛАЯ", "КНИГИ", "МИГ", "НИЗ", "ГАЗ", "ГАМ",
			"БЕГ", "РЕВ", "БЕРЕГА", "ЛЕГ", "МЕЧТЫ", "МЕЧИ", "ТАМ", "ТАЗ", "ТАК", "ПЕСНИ", "СНЯЛ", "БЕС"
		]
	},
	"de": {
		"keys": "ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ",
		"seeds": ["STERN", "BAUER", "BLUME", "FEUER", "WOLKE", "TRAUM", "STADT", "MUSIK", "VOGEL", "APFEL", "STEIN", "NACHT"],
		"words": [
			"STERN", "STERNE", "KERN", "FERN", "GERN", "BAUER", "MAUER", "SAUER", "DAUER", "FEUER", "TEUER",
			"NEUER", "BLUME", "TRAUM", "TRAUME", "RAUM", "BAUM", "KAUM", "SAUM", "WOLKE", "VOLK", "STADT",
			"BLATT", "GLATT", "PLATZ", "SATZ", "KATZE", "MUSIK", "VOGEL", "SEGEL", "REGEL", "IGEL",
			"ENGEL", "APFEL", "GIPFEL", "STEIN", "BEIN", "WEIN", "MEIN", "DEIN", "SEIN", "NEIN", "REIN",
			"FEIN", "KLEIN", "SCHEIN", "NACHT", "MACHT", "WACHT", "LACHT", "ACHT", "DACHT", "LICHT",
			"SICHT", "NICHT", "DICHT", "HAUS", "MAUS", "RAUS", "LAUS", "HERR", "MEER", "SEE", "TEE",
			"FEE", "REH", "WEG", "TAG", "ZUG", "FLUG", "KRUG", "BURG", "BERG", "WERK", "PARK", "MARK",
			"STARK", "KRAFT", "SAFT", "HAFT", "LUFT", "DUFT", "RUFT", "GOLD", "HOLD", "SOLD", "BALD",
			"WALD", "KALT", "ALT", "SALZ", "MALZ", "HOLZ", "STOLZ", "NAME", "DAME", "SAME", "KURS",
			"TURM", "WURM", "STURM", "FORM", "NORM", "WORT", "ORT", "SORT", "PORT", "DORT", "NORD",
			"BORD", "MOND", "HAND", "LAND", "SAND", "BAND", "WAND", "RAND", "WIND", "KIND", "RIND",
			"RING", "DING", "SING", "BÄR", "TÜR", "FÜR", "GRÜN", "KÜHL", "SCHÖN", "HÖHE", "KÖNIG",
			"LÖWE", "BÖSE", "MÄRZ", "MUT", "GUT", "HUT", "BLUT", "GLUT", "FLUT", "RAT", "TAT", "ROT",
			"WOLKEN", "LOB", "LOS", "LOH", "MUSE", "RUM", "ZUM", "BIS", "FELD", "FELS", "FELL", "APFELN"
		]
	},
	"el": {
		"keys": "ΑΒΓΔΕΖΗΘΙΚΛΜΝΞΟΠΡΣΤΥΦΧΨΩ",
		"seeds": ["ΦΩΤΙΑ", "ΑΣΤΡΟ", "ΚΗΠΟΣ", "ΗΛΙΟΣ", "ΧΙΟΝΙ", "ΒΟΥΝΟ", "ΔΑΣΟΣ", "ΦΙΛΟΣ", "ΜΟΥΣΑ", "ΛΥΚΟΣ", "ΤΡΕΝΟ", "ΝΗΣΟΣ"],
		"words": [
			"ΦΩΤΙΑ", "ΦΩΣ", "ΦΩΤΑ", "ΑΣΤΡΟ", "ΑΣΤΡΑ", "ΚΑΣΤΡΟ", "ΚΗΠΟΣ", "ΚΗΠΟ", "ΗΛΙΟΣ", "ΗΛΙΟ",
			"ΧΙΟΝΙ", "ΒΟΥΝΟ", "ΒΟΥΝΑ", "ΔΑΣΟΣ", "ΔΑΣΗ", "ΦΙΛΟΣ", "ΦΙΛΗ", "ΦΙΛΟ", "ΜΟΥΣΑ", "ΛΥΚΟΣ",
			"ΛΥΚΟ", "ΤΡΕΝΟ", "ΤΡΕΝΑ", "ΝΗΣΟΣ", "ΝΗΣΙ", "ΝΗΣΙΑ", "ΝΕΡΟ", "ΝΕΡΑ", "ΧΩΡΑ", "ΧΩΡΕΣ",
			"ΠΟΛΗ", "ΣΠΙΤΙ", "ΔΕΝΤΡΟ", "ΦΥΛΛΟ", "ΑΝΘΟΣ", "ΑΝΘΗ", "ΡΟΔΟ", "ΚΡΙΝΟΣ", "ΚΥΜΑ", "ΛΙΜΝΗ",
			"ΠΟΤΑΜΙ", "ΒΡΟΧΗ", "ΑΕΡΑΣ", "ΑΝΕΜΟΣ", "ΠΕΤΡΑ", "ΒΡΑΧΟΣ", "ΧΡΥΣΟΣ", "ΑΣΗΜΙ", "ΜΗΛΟ",
			"ΨΩΜΙ", "ΤΥΡΙ", "ΜΕΛΙ", "ΚΡΑΣΙ", "ΚΑΦΕΣ", "ΤΣΑΙ", "ΓΑΛΑ", "ΑΛΑΤΙ", "ΨΑΡΙ", "ΠΟΥΛΙ",
			"ΑΕΤΟΣ", "ΓΑΤΑ", "ΑΛΟΓΟ", "ΒΙΒΛΙΟ", "ΛΕΞΗ", "ΛΟΓΟΣ", "ΟΝΟΜΑ", "ΗΧΟΣ", "ΝΟΤΑ", "ΧΟΡΟΣ",
			"ΝΥΧΤΑ", "ΜΕΡΑ", "ΑΥΓΗ", "ΕΑΡ", "ΘΕΡΟΣ", "ΠΥΡΓΟΣ", "ΔΡΟΜΟΣ", "ΠΛΟΙΟ", "ΒΑΡΚΑ", "ΝΙΚΗ",
			"ΤΥΧΗ", "ΧΑΡΑ", "ΕΛΠΙΔΑ", "ΟΝΕΙΡΟ", "ΧΡΟΝΟΣ", "ΩΡΑ", "ΓΗ", "ΣΚΙΑ", "ΦΙΛΙ", "ΛΟΦΟΣ",
			"ΧΙΟΝΙΑ", "ΙΟΣ", "ΝΙΟΣ", "ΒΟΥΝΟΥ", "ΝΟΥΣ", "ΔΑΣΟΥΣ", "ΟΣΑ", "ΜΟΥΣΑΣ", "ΛΥΚΟΥ", "ΛΥΚΟΙ", "ΚΟΣΜΟΣ"
		]
	},
	"es": {
		"keys": "ABCDEFGHIJKLMNÑOPQRSTUVWXYZ",
		"seeds": ["MONTE", "PLATA", "VERDE", "MUNDO", "NUBES", "TIGRE", "LIBRO", "FLORA", "NOCHE", "FUEGO", "CAMPO", "BARCO"],
		"words": [
			"MONTE", "MONTES", "PONTE", "FONTE", "CONTE", "PLATA", "PLAYA", "PLAZA", "PLANO", "PLUMA",
			"VERDE", "VERDES", "SER", "VER", "MAR", "SOL", "SAL", "CAL", "MAL", "TAL", "VAL", "PAN",
			"VAN", "DAN", "HAN", "TAN", "FAN", "DOS", "LOS", "NOS", "VOS", "POR", "CON", "SIN", "SON",
			"DON", "MON", "RON", "TON", "UNO", "USO", "OSO", "ORO", "OJO", "AJO", "RIO", "TIO", "DIA",
			"VIA", "LUNA", "CUNA", "DUNA", "TUNA", "UNA", "CASA", "MASA", "TASA", "PASA", "RASA",
			"MESA", "PESA", "BESA", "COSA", "ROSA", "LOSA", "FOSA", "SOSA", "MUNDO", "FONDO", "HONDO",
			"NUBE", "NUBES", "TUBO", "SUBE", "LIBRO", "LIBRA", "FIBRA", "VIBRA", "TIGRE", "FLORA",
			"HORA", "MORA", "ZORRA", "GORRA", "TORRE", "CORRE", "TIERRA", "PERRO", "CERRO", "NOCHE",
			"COCHE", "LECHE", "FUEGO", "JUEGO", "LUEGO", "RUEGO", "CIEGO", "CAMPO", "TIEMPO", "BARCO",
			"MARCO", "ARCO", "PARCO", "SOLAR", "VOLAR", "POLAR", "COLOR", "CALOR", "VALOR", "DOLOR",
			"AMOR", "FLOR", "OLOR", "TREN", "BIEN", "CIEN", "MIEL", "PIEL", "FIEL", "CIELO", "HIELO",
			"SUELO", "VUELO", "DUELO", "AGUA", "FRESA", "PERA", "UVA", "VINO", "CAFE", "REY", "LEY",
			"HOY", "VOY", "SOY", "DOY", "LUZ", "CRUZ", "PAZ", "VOZ", "VEZ", "PEZ", "NUEZ", "DIEZ",
			"NIÑO", "NIÑA", "AÑO", "SUEÑO", "OTOÑO"
		]
	},
	"fr": {
		"keys": "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
		"seeds": ["MONDE", "TERRE", "FLEUR", "LIVRE", "TABLE", "PLAGE", "NUAGE", "TRAIN", "POMME", "ROUGE", "VERRE", "CHANT"],
		"words": [
			"MONDE", "ONDE", "RONDE", "BONDE", "SONDE", "TERRE", "VERRE", "SERRE", "GUERRE", "PIERRE",
			"FLEUR", "PLEUR", "HEURE", "PEUR", "COEUR", "SOEUR", "DOUX", "ROUX", "TOUX", "JOUR", "TOUR",
			"FOUR", "COUR", "POUR", "SOIR", "NOIR", "VOIR", "BOIRE", "POIRE", "FOIRE", "LIVRE", "VIVRE",
			"SUIVRE", "TABLE", "SABLE", "CABLE", "FABLE", "PLAGE", "IMAGE", "PAGE", "CAGE", "RAGE", "SAGE",
			"AGE", "NUAGE", "ORAGE", "TRAIN", "GRAIN", "PAIN", "MAIN", "BAIN", "VAIN", "GAIN", "LAIT",
			"FAIT", "NUIT", "FRUIT", "BRUIT", "POMME", "HOMME", "SOMME", "GOMME", "COMME", "ROUGE",
			"BOUGE", "ROUTE", "DOUTE", "GOUTE", "CHANT", "CHAMP", "TEMPS", "VENT", "CENT", "DENT",
			"LENT", "SENT", "MENT", "PONT", "MONT", "FONT", "SONT", "DONT", "BOND", "ROND", "FOND",
			"LION", "PION", "SOIN", "COIN", "LOIN", "FOIN", "MER", "FER", "VER", "AIR", "OR", "SOL",
			"VOL", "BOL", "COL", "ROI", "LOI", "MOI", "TOI", "SOI", "FEU", "JEU", "PEU", "BLEU", "DIEU",
			"LIEU", "CIEL", "MIEL", "FIEL", "RIEN", "BIEN", "TIEN", "SIEN", "LIEN", "CHIEN", "LUNE",
			"DUNE", "PRUNE", "BRUNE", "EAU", "BEAU", "PEAU", "ARBRE", "HERBE", "BOIS", "TROIS", "ROIS",
			"VOIX", "NOIX", "CHOIX", "CROIX", "PAIX", "AME", "LAME", "DAME", "FLAMME", "FEMME", "PORTE",
			"FORTE", "SORTE", "MORTE", "CHARS", "CHAR", "CHANTS", "ANS", "ANE", "TANT"
		]
	},
	"id": {
		"keys": "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
		"seeds": ["RUMAH", "HUJAN", "ANGIN", "TANAH", "BUNGA", "SINAR", "BULAN", "SUARA", "POHON", "MIMPI", "DUNIA", "SURYA"],
		"words": [
			"RUMAH", "RAMAH", "MARAH", "DARAH", "ARAH", "TANAH", "PANAH", "MANAH", "HUJAN", "JALAN",
			"MALAM", "SALAM", "ALAM", "DALAM", "ANGIN", "DINGIN", "INGIN", "BUNGA", "SINAR", "BENAR",
			"BESAR", "PASAR", "KASAR", "DASAR", "BULAN", "AWAN", "KAWAN", "LAWAN", "CAWAN", "SUARA",
			"JUARA", "MUARA", "UTARA", "BARAT", "TIMUR", "POHON", "MOHON", "MIMPI", "DUNIA", "SURYA",
			"KARYA", "RAYA", "JAYA", "KAYA", "DAYA", "SAYA", "MAYA", "GAYA", "API", "AIR", "ABU",
			"BATU", "SATU", "RATU", "KAYU", "SAYU", "LAYU", "BAYU", "LAUT", "BAUT", "PAUT", "DAUN",
			"TAHUN", "KOTA", "NOTA", "MATA", "KATA", "RATA", "TATA", "BATA", "PETA", "KITA", "CITA",
			"GITA", "PITA", "BUKU", "SUKU", "KUKU", "TIGA", "LIMA", "DUA", "EMPAT", "ENAM", "TUJUH",
			"HARI", "SARI", "MARI", "LARI", "CARI", "DARI", "JARI", "TARI", "PAGI", "LAGI", "BAGI",
			"RAGI", "KOPI", "TOPI", "RAPI", "SAPI", "BUMI", "KAMI", "SEMI", "DEWI", "JIWA", "DEWA",
			"RAJA", "MEJA", "BAJA", "MUKA", "SUKA", "DUKA", "LUKA", "BUKA", "EMAS", "KILAU", "API",
			"MAHA", "RUMAHAN", "JANA", "HUJANI", "ANGINKU", "BUNGAKU", "SINARI", "BULANAN", "SUAR", "POHONAN", "IMPI", "SURYANI",
			"HAMA", "UMAT", "YANG", "SANG", "GANG", "BANG", "GINI", "UNGU", "GAS", "BUNI", "NARI", "BINA", "HINA", "CINA",
			"ULANG", "BULU", "BULAT", "MALU", "ALAMI", "LAMAN", "LAMAR", "JALA", "JALAR", "ALAS", "ALAT", "UNIK", "UNIT",
			"NIAT", "DARI", "DARAT", "ARAH", "ARAHI", "NOL", "POS", "TON", "ION", "KOP", "ARUS", "RUSA", "SUP", "ISU", "IYA"
		]
	},
	"it": {
		"keys": "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
		"seeds": ["MONDO", "TERRA", "FIORE", "LIBRO", "NOTTE", "CUORE", "VENTO", "BARCA", "PORTA", "TORRE", "VERDE", "SOGNO"],
		"words": [
			"MONDO", "FONDO", "TONDO", "ONDA", "RONDA", "TERRA", "SERRA", "GUERRA", "PIETRA", "FIORE",
			"ORE", "MARE", "SOLE", "SALE", "VALE", "TALE", "MALE", "PALE", "VELA", "TELA", "MELA",
			"PERA", "SERA", "VERA", "CERA", "NERA", "LIBRO", "FIBRA", "NOTTE", "LOTTE", "BOTTE",
			"ROTTE", "COTTE", "FORTE", "MORTE", "SORTE", "PORTA", "CORTA", "TORTA", "CUORE", "DOLORE",
			"COLORE", "CALORE", "AMORE", "ONORE", "ODORE", "VENTO", "LENTO", "CENTO", "SENTO", "MENTO",
			"DENTE", "MENTE", "GENTE", "PONTE", "MONTE", "FONTE", "CONTE", "ACQUA", "LUNA", "DUNA",
			"UNA", "TORRE", "CORRE", "VERDE", "PERDE", "SOGNO", "LEGNO", "SEGNO", "REGNO", "DEGNO",
			"RAGNO", "BAGNO", "CASA", "COSA", "ROSA", "POSA", "MESA", "RESA", "PESA", "FESTA", "TESTA",
			"STELLA", "BELLA", "SELLA", "NEVE", "NUBE", "LUCE", "DUCE", "NOCE", "VOCE", "PACE", "FACE",
			"RETE", "SETE", "MITE", "VITE", "RISO", "VISO", "CASO", "VASO", "NASO", "PASSO", "SASSO",
			"ROSSO", "FOSSO", "OSSO", "CORSO", "ORSO", "FUOCO", "GIOCO", "POCO", "ALTO", "SALTO",
			"CALDO", "SALDO", "CIELO", "VELO", "MELO", "GELO", "ARTE", "PARTE", "CARTE", "MARTE",
			"CARTA", "BARCA", "ARCA", "MARCA", "PARCO", "ARCO", "TRENO", "PIENO", "SENO", "MENO",
			"TRE", "SEI", "DUE", "ORO", "LORO", "TORO", "FORO", "CORO", "SOGNI", "OGNI", "NOI", "DON", "OSO", "CARA", "BAR"
		]
	},
	"ms": {
		"keys": "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
		"seeds": ["RUMAH", "HUJAN", "ANGIN", "TANAH", "BUNGA", "SINAR", "BULAN", "SUARA", "MALAM", "JALAN", "DUNIA", "DARAH"],
		"words": [
			"RUMAH", "RAMAH", "MARAH", "DARAH", "ARAH", "TANAH", "PANAH", "HUJAN", "JALAN", "MALAM",
			"SALAM", "ALAM", "DALAM", "ANGIN", "INGIN", "BUNGA", "SINAR", "BENAR", "BESAR", "PASAR",
			"KASAR", "DASAR", "BULAN", "AWAN", "KAWAN", "LAWAN", "CAWAN", "SUARA", "JUARA", "UTARA",
			"BARAT", "TIMUR", "POKOK", "MIMPI", "DUNIA", "SURIA", "RAYA", "JAYA", "KAYA", "DAYA",
			"SAYA", "MAYA", "GAYA", "API", "AIR", "ABU", "BATU", "SATU", "RATU", "KAYU", "LAUT",
			"DAUN", "TAHUN", "KOTA", "NOTA", "MATA", "KATA", "RATA", "PETA", "KITA", "CITA", "BUKU",
			"SUKU", "TIGA", "LIMA", "DUA", "EMPAT", "ENAM", "TUJUH", "HARI", "SARI", "MARI", "LARI",
			"CARI", "DARI", "JARI", "TARI", "PAGI", "LAGI", "BAGI", "KOPI", "TOPI", "RAPI", "SAPI",
			"BUMI", "KAMI", "DEWI", "JIWA", "DEWA", "RAJA", "MEJA", "MUKA", "SUKA", "DUKA", "LUKA",
			"BUKA", "EMAS", "BIRU", "PUTIH", "HITAM", "HIJAU", "MERAH", "RODA", "KAPAL", "GURU", "HATI",
			"CINTA", "DAMAI", "PINTU", "LAMPU", "WARNA", "KUDA", "SINGA", "RUSA", "IKAN", "BUAH", "ROTI",
			"MAHA", "RUMAHAN", "JANA", "HUJANI", "ANGINKU", "TANAHA", "TANAHI", "BUNGAKU", "SINARI", "BULANAN",
			"HAMA", "UMAT", "YANG", "SANG", "GANG", "WANG", "BANG", "GINI", "UNGU", "GAS", "GAM", "BUNI",
			"NARI", "BINA", "HINA", "CINA", "ULANG", "BULU", "BULAT", "MALU", "ALAMI", "LAMAN", "LAMAR",
			"JALA", "JALAR", "ALAS", "ALAT", "UNIK", "UNIT", "NIAT", "DARAT", "ARAHI"
		]
	},
	"nl": {
		"keys": "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
		"seeds": ["WATER", "AARDE", "BLOEM", "LICHT", "NACHT", "VOGEL", "STEEN", "STORM", "KROON", "DROOM", "KLANK", "KLEUR"],
		"words": [
			"WATER", "LATER", "KATER", "VADER", "AARDE", "AARD", "PAARD", "WAARD", "HAARD", "BAARD",
			"BLOEM", "ROEM", "NOEM", "ZOEM", "LICHT", "DICHT", "ZICHT", "NICHT", "NACHT", "MACHT",
			"WACHT", "LACHT", "JACHT", "ZACHT", "KRACHT", "VOGEL", "KOGEL", "ZEGEL", "TEGEL", "REGEL",
			"STEEN", "BEEN", "GEEN", "HEEN", "LEEN", "MEEN", "NEEN", "TEEN", "WEEN", "KLEIN", "REIN",
			"FIJN", "MIJN", "ZIJN", "PIJN", "WIJN", "LIJN", "STORM", "VORM", "WORM", "NORM", "KROON",
			"LOON", "TOON", "ZOON", "BOON", "WOON", "DROOM", "BOOM", "ROOM", "ZOOM", "STROOM", "KLANK",
			"DANK", "BANK", "RANK", "MANK", "STANK", "KLEUR", "GEUR", "DEUR", "KEUR", "HUIS", "MUIS",
			"RUIS", "BUIS", "THUIS", "TUIN", "DUIN", "PUIN", "STAD", "PAD", "BAD", "RAD", "BLAD",
			"GLAD", "LAND", "ZAND", "HAND", "BAND", "MAND", "RAND", "WAND", "WIND", "KIND", "VIND",
			"BLIND", "GOUD", "KOUD", "OUD", "HOUT", "ZOUT", "STOUT", "ZON", "MAAN", "STER", "WOLK",
			"REGEN", "VIS", "KAT", "HOND", "BEER", "WOLF", "LEVEN", "SPEL", "BOEK", "HOEK", "KOEK",
			"ZOEK", "DOEK", "BROOD", "ROOD", "NOOD", "LOOD", "DOOD", "GROOT", "BOOT", "NOOT", "POOT",
			"VLOT", "SLOT", "KORT", "PORT", "BORD", "NOORD", "ZUID", "OOST", "WEST",
			"VOGELS", "GELD", "GELE", "ELF", "LEK"
		]
	},
	"pl": {
		"keys": "AĄBCĆDEĘFGHIJKLŁMNŃOÓPRSŚTUWYZŹŻ",
		"seeds": ["SŁOWO", "WIATR", "MORZE", "KWIAT", "NIEBO", "BURZA", "ŚWIAT", "OGIEŃ", "ZAMEK", "RZEKA", "PTAKI", "SERCE"],
		"words": [
			"SŁOWO", "SŁOWA", "GŁOWA", "ŁOWY", "NOWY", "DOM", "KOT", "PIES", "LAS", "SAD", "SEN", "NOS",
			"ROK", "BOK", "SOK", "MÓJ", "TWÓJ", "SWÓJ", "RÓJ", "MIÓD", "LÓD", "WÓZ", "NÓŻ", "RÓŻA",
			"GÓRA", "GÓRY", "CHMURA", "WIATR", "ŚWIAT", "KWIAT", "BRAT", "GRAT", "MORZE", "MOŻE",
			"ZBOŻE", "POLE", "BÓL", "SÓL", "KRÓL", "STÓŁ", "WÓŁ", "DÓŁ", "PÓŁ", "KOŁO", "ORZEŁ",
			"PTAK", "PTAKI", "TAK", "RAK", "MAK", "HAK", "ZNAK", "SMAK", "BRAK", "MRAK", "RZEKA",
			"RĘKA", "MĘKA", "ŁĄKA", "MĄKA", "BĄK", "PĄK", "KĄT", "PRĄD", "LĄD", "RZĄD", "NIEBO",
			"CHLEB", "DĄB", "ZĄB", "GRZYB", "RYBA", "ŻABA", "SOWA", "KROWA", "WILK", "LIS", "JELEŃ",
			"KOŃ", "OGIEŃ", "DZIEŃ", "CIEŃ", "PIEŃ", "KAMIEŃ", "ZAMEK", "DOMEK", "LASEK", "PASEK",
			"KOTEK", "SERCE", "SŁOŃCE", "GWIAZDA", "BURZA", "DESZCZ", "ŚNIEG", "MRÓZ", "ZIMA", "LATO",
			"WIOSNA", "JESIEŃ", "RANO", "NOC", "MOC", "KOC", "ZŁOTO", "SREBRO", "STAL", "SKAŁA",
			"DRZEWO", "LIŚĆ", "OWOC", "JABŁKO", "WODA", "PIACH", "MOST", "PORT", "STATEK", "ŻAGIEL",
			"DROGA", "MIASTO", "WIEŚ", "KRAJ", "GRA", "TANIEC", "PIEŚŃ", "MUZYKA", "NUTA", "RYTM",
			"CZAS", "WIEK", "KSIĘGA", "KARTA", "KORONA", "TRON", "MIECZ", "TARCZA", "WIEŻA",
			"NIEBA", "BOK", "BON", "BOI", "BOT", "BURZE", "BURA", "MUR", "BUK", "BUT", "AMEN", "LEK", "EKO", "MEKA", "SERY", "SERW", "SERCA"
		]
	},
	"pt": {
		"keys": "ABCDEFGHIJKLMNOPQRSTUVWXYZÇ",
		"seeds": ["TERRA", "MUNDO", "LIVRO", "NOITE", "VENTO", "FLORA", "CAMPO", "VERDE", "PRATA", "PEDRA", "SONHO", "CHUVA"],
		"words": [
			"TERRA", "SERRA", "GUERRA", "FERRO", "CERRO", "ERRO", "MUNDO", "FUNDO", "LIVRO", "LIVRE",
			"NOITE", "LEITE", "VENTO", "LENTO", "CENTO", "DENTE", "MENTE", "GENTE", "PONTE", "MONTE",
			"FONTE", "CONTE", "FLORA", "HORA", "FORA", "MORA", "AGORA", "CAMPO", "TEMPO", "VERDE",
			"PERDE", "PRATA", "PRAIA", "PRAÇA", "RAÇA", "TAÇA", "CAÇA", "FAÇA", "PEDRA", "SOL", "SAL",
			"MAR", "LAR", "PAR", "BAR", "COR", "DOR", "FLOR", "CALOR", "VALOR", "AMOR", "MOTOR", "LUA",
			"RUA", "SUA", "TUA", "NUA", "DUAS", "CASA", "MASA", "ASA", "ROSA", "PROSA", "MESA", "PESA",
			"BESA", "FOGO", "JOGO", "LOGO", "ROGO", "AGUA", "NUVEM", "CHUVA", "UVA", "LUVA", "CURVA",
			"SONHO", "LENHO", "TENHO", "VENHO", "VINHO", "LINHO", "NINHO", "PINHO", "OURO", "TOURO",
			"COURO", "BARCO", "ARCO", "MARCO", "PARCO", "PORTO", "CORPO", "FORTE", "MORTE", "SORTE",
			"NORTE", "PORTE", "PEIXE", "TIGRE", "LOBO", "URSO", "GATO", "RATO", "PATO", "MATO", "FATO",
			"LAGO", "MAGO", "PAGO", "VAGO", "FOLHA", "FRUTA", "PERA", "CHA", "CAFE", "LEI", "REI",
			"CEU", "MEU", "TEU", "SEU", "DEUS", "DIA", "VIA", "TIA", "VIDA", "RODA", "MODA", "TODA",
			"CAMPOS", "CAMA", "AMA", "AMO", "POR", "POS", "SONHOS", "SONO", "SOM", "NOS"
		]
	},
	"ro": {
		"keys": "AĂÂBCDEFGHIÎJKLMNOPQRSȘTȚUVWXYZ",
		"seeds": ["CARTE", "MUNTE", "SOARE", "VALEA", "CERUL", "MAREA", "IARNA", "COPAC", "ORAȘE", "CURTE", "ZIDUL", "NORUL"],
		"words": [
			"CARTE", "PARTE", "MARTE", "ARTE", "ARDE", "VERDE", "MUNTE", "PUNTE", "FONTE", "FRATE",
			"SPATE", "SOARE", "MARE", "MAREA", "TARE", "CARE", "SARE", "FLOARE", "VALEA", "CALEA",
			"STEA", "CER", "CERUL", "NOR", "NORUL", "VÂNT", "PĂMÂNT", "CÂMP", "RÂU", "LAC", "LACUL",
			"FOC", "JOC", "LOC", "POC", "ROC", "COPAC", "COPIL", "IARNA", "VARA", "TOAMNA", "ZI",
			"NOAPTE", "LUNĂ", "LUNA", "APĂ", "APA", "PLOAIE", "ZĂPADĂ", "GER", "VIS", "AUR", "ARGINT",
			"FIER", "PIATRĂ", "STÂNCĂ", "LEMN", "FRUNZĂ", "IARBĂ", "FLORI", "LUP", "URS", "VULPE",
			"CERB", "VULTUR", "ȘOIM", "PEȘTE", "PASĂRE", "CASĂ", "MASĂ", "ORAȘ", "ORAȘE", "SAT",
			"TURN", "CASTEL", "CURTE", "ZID", "ZIDUL", "POARTĂ", "DRUM", "POD", "PORT", "TREN",
			"BARCĂ", "OM", "PRIETEN", "TIMP", "ORĂ", "AN", "CUVÂNT", "LITERĂ", "CÂNTEC", "MUZICĂ",
			"NOTĂ", "RITM", "LUMINĂ", "UMBRĂ", "ROȘU", "GALBEN", "ALB", "NEGRU"
		]
	},
	"sw": {
		"keys": "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
		"seeds": ["KIATU", "MTOTO", "MWEZI", "MBOGA", "NDIZI", "NYAMA", "MKATE", "MWAKA", "SHULE", "AMANI", "NGOMA", "MBILI"],
		"words": [
			"KIATU", "NYOTA", "MOTO", "JOTO", "MTOTO", "WATU", "MTU", "MTI", "MITI", "MWEZI", "JUA", "MVUA",
			"MAJI", "UPEPO", "ARDHI", "ANGA", "MBINGU", "BAHARI", "ZIWA", "MTO", "MLIMA", "MSITU",
			"NDEGE", "SIMBA", "TEMBO", "TWIGA", "PUNDA", "FARASI", "MBWA", "PAKA", "SAMAKI", "NYUKI",
			"SHULE", "KITABU", "NENO", "MANENO", "SAUTI", "WIMBO", "NGOMA", "MUZIKI", "AMANI",
			"UPENDO", "FURAHA", "NURU", "GIZA", "CHUMA", "JIWE", "MAWE", "NYUMBA", "MLANGO", "MEZA",
			"KITI", "MJI", "KIJIJI", "DARAJA", "MELI", "TRENI", "GARI", "SAFARI", "DUNIA", "WAKATI",
			"SAA", "SIKU", "USIKU", "MCHANA", "MWAKA", "RAFIKI", "NDUGU", "MAMA", "BABA", "KAKA",
			"DADA", "RAIS", "MFALME", "MKATE", "CHAI", "KAHAWA", "MAZIWA", "ASALI", "CHUMVI", "TUNDA",
			"EMBE", "NDIZI", "RANGI", "BLUU", "KIJANI", "NJANO", "NYEUPE", "NYEUSI", "MOJA", "MBILI",
			"TATU", "NNE", "TANO", "SABA", "NANE", "KUMI", "KATU", "IMANI", "SAMANI", "WEZA", "WEZE",
			"MBOGA", "WOGA", "SOGA", "KULE", "YULE", "MULE", "NYAMA", "KAMA", "ZAMA", "TAMA",
			"KATA", "KATI", "PATE", "WAKE", "WAKO", "SOMA", "BOMA", "KOMA", "BILA", "PILI", "WILI",
			"MILI", "HIZI", "WIZI", "MIZI"
		]
	},
	"tl": {
		"keys": "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
		"seeds": ["BAHAY", "TUBIG", "BUHAY", "BUWAN", "DAGAT", "LAKAS", "LINIS", "AGILA", "KULAY", "SINAG", "BALAT", "DILIM"],
		"words": [
			"BAHAY", "BUHAY", "KULAY", "KAMAY", "MALAY", "PALAY", "ALAY", "SANAY", "TUNAY", "HUSAY",
			"SAKAY", "BIGAY", "LAGAY", "BAGAY", "TAGAY", "TUBIG", "IBIG", "HILIG", "TINIG", "LAMIG",
			"KINIG", "DAIG", "BUWAN", "ULAN", "DAAN", "SAAN", "LAAN", "BAON", "TAON", "ALON", "IBON",
			"DAGAT", "AGAT", "SAPAT", "TAPAT", "LAPAT", "KALAT", "SULAT", "MULAT", "BALAT", "SALAT",
			"LAKAS", "BAKAS", "WAKAS", "TAKAS", "BUKAS", "LINIS", "BILIS", "KUTIS", "AGILA", "SIGLA",
			"TALA", "BALA", "DALA", "SALA", "MALA", "LALA", "GALA", "BATA", "MATA", "KATA", "TATA",
			"PATA", "LUPA", "TUPA", "SUKA", "BUKA", "MUKA", "SINAG", "ARAW", "ILAW", "TANAW", "GALAW",
			"SAYAW", "SABAW", "PUSO", "ASO", "PUSA", "ISDA", "BATO", "PUNO", "DAHON", "BULAK",
			"HANGIN", "ULAP", "LANGIT", "GINTO", "PILAK", "BAKAL", "DILIM", "GABI", "UMAGA", "HAPON",
			"WIKA", "SALITA", "TULA", "AWIT", "LARO", "KAIN", "INOM", "KAPE", "TSAA", "ASIN", "PULA",
			"ASUL", "BERDE", "DILAW", "PUTI", "ITIM", "ISA", "APAT", "LIMA", "ANIM", "PITO", "WALO",
			"AHAS", "BAHA", "BAHO", "HAYA", "TUBO", "TUBA", "BIGO", "BUHO", "UHAW", "UWAK", "UWAY",
			"BUWAG", "ILAG", "GILAS", "BALAK", "BALAS", "LATA", "ILIM", "DILIMAN"
		]
	},
	"tr": {
		"keys": "ABCÇDEFGĞHIİJKLMNOÖPRSŞTUÜVYZ",
		"seeds": ["DENİZ", "GÜNEŞ", "BULUT", "KİTAP", "ORMAN", "ÇİÇEK", "BAHAR", "HAYAL", "ŞEHİR", "NEHİR", "ALTIN", "BARIŞ"],
		"words": [
			"DENİZ", "GENİZ", "TEMİZ", "İZ", "SİZ", "BİZ", "DİZ", "GÜNEŞ", "ATEŞ", "EŞ", "BEŞ", "BAŞ",
			"TAŞ", "KAŞ", "YAŞ", "KUŞ", "KIŞ", "DÜŞ", "GÜMÜŞ", "BARIŞ", "YARIŞ", "KARIŞ", "BULUT",
			"UMUT", "KURT", "YURT", "KİTAP", "HİTAP", "ORMAN", "HARMAN", "DUMAN", "ZAMAN", "LİMAN",
			"ÇİÇEK", "BÖCEK", "BAHAR", "BUHAR", "SEHER", "NEHİR", "ŞEHİR", "ZEHİR", "HAYAL", "MASAL",
			"KURAL", "KRAL", "ALTIN", "YAKIN", "SAKIN", "AKIN", "BAKIN", "YIL", "YOL", "KOL", "SOL",
			"BOL", "GOL", "GÖL", "ÇÖL", "YEL", "SEL", "BEL", "KEL", "TEL", "ELMA", "ARMUT", "ÜZÜM",
			"KİRAZ", "ÇİLEK", "EKMEK", "SU", "ÇAY", "KAHVE", "SÜT", "BAL", "TUZ", "ŞEKER", "KALE",
			"KULE", "KAPI", "MASA", "KÖPRÜ", "GEMİ", "TREN", "ADA", "DAĞ", "KAYA", "TOPRAK", "YAĞMUR",
			"KAR", "RÜZGAR", "GÖK", "AY", "YILDIZ", "GECE", "GÜNDÜZ", "SABAH", "AKŞAM", "YAZ",
			"DOST", "KARDEŞ", "ANNE", "BABA", "OYUN", "ŞARKI", "MÜZİK", "NOTA", "RİTİM", "SEVGİ",
			"MUTLU", "ZAFER", "ŞANS", "RENK", "MAVİ", "YEŞİL", "SARI", "BEYAZ", "SİYAH", "BİR", "İKİ",
			"ÜÇ", "DÖRT", "ANA", "ANI", "MAL", "NORM", "ORDU"
		]
	},
	"vi": {
		"keys": "AĂÂBCDĐEÊGHIKLMNOÔƠPQRSTUƯVXY",
		"seeds": ["TRĂNG", "GIANG", "PHONG", "THANH", "TRUNG", "KHÔNG", "CHUNG", "TRANG", "QUANG", "HƯƠNG", "SƯƠNG", "DƯƠNG"],
		"words": [
			"TRĂNG", "RĂNG", "NĂNG", "BĂNG", "CĂNG", "TĂNG", "XĂNG", "GIANG", "MANG", "SANG", "HANG",
			"TANG", "LANG", "ĐANG", "NANG", "VANG", "PHONG", "TRONG", "DONG", "SONG", "LONG", "RONG",
			"BONG", "MONG", "VONG", "CONG", "ĐÔNG", "SÔNG", "KHÔNG", "CHÔNG", "BÔNG", "MÔNG", "TÔNG",
			"RÔNG", "CÔNG", "LÔNG", "THANH", "XANH", "CANH", "BANH", "TRANH", "LANH", "SANH", "DANH",
			"HANH", "ANH", "EM", "CHA", "CON", "NON", "SON", "TRON", "HON", "BON", "HOA", "LOA",
			"TOA", "KHOA", "SAO", "BAO", "CAO", "DAO", "GAO", "LAO", "TAO", "MAO", "NAM", "TAM",
			"CAM", "LAM", "DAM", "HAM", "BAN", "CAN", "DAN", "LAN", "TAN", "VAN", "SAN", "ĐAN",
			"KHAN", "QUAN", "XUÂN", "QUÂN", "DÂN", "CHÂN", "SÂN", "THÂN", "GÂN", "VÂN", "TÂN", "ĐÊM",
			"BÊN", "TÊN", "TRÊN", "LÊN", "NÊN", "SÊN", "MƯA", "TRƯA", "XƯA", "ĐƯA", "CHƯA", "DƯA",
			"SƠN", "CƠM", "ĐƠN", "HƠN", "THƠ", "ĐÔ", "CÔ", "TÔ", "CHO", "KHO", "TRO", "NHO", "NHA",
			"PHA", "THA", "MAI", "TAI", "BAI", "HAI", "LAI", "NAI", "VAI", "CHAI", "PHAI", "TAY",
			"BAY", "DAY", "HAY", "MAY", "SAY", "CÂY", "MÂY", "ĐÂY", "TÂY", "VÂY", "DÂY", "GÂY",
			"LÂY", "QUANG", "TRANG", "KHANG", "CHUNG", "TRUNG", "DUNG", "KHUNG", "LUNG", "SUNG", "VUNG",
			"HƯƠNG", "SƯƠNG", "DƯƠNG", "TƯƠNG", "VƯƠNG", "ĐƯƠNG", "NƯƠNG", "THƯƠNG", "CHƯƠNG", "PHƯƠNG",
			"ĐI", "THI", "KHI", "CHI", "GHI", "NHI", "PHI", "TRI", "YÊU", "TIÊU", "SIÊU", "CHIÊU", "PHIÊU"
		]
	}
}

var _two_player: bool = false
var _turn: int = 1 # 1=Player 1, 2=Player 2
var _pass_streak: int = 0
var _cursor: Vector2i = Vector2i(2, 2)
var _kb_idx: int = 0
var _show_cursor: bool = false
var _board: Array[String] = [] # 25 chars ("" = empty)
var _used: Dictionary = {}
var _p_score: int = 0
var _ai_score: int = 0
var _p1_words: Array = []
var _p2_words: Array = []
var _placed_idx: int = -1
var _path: Array[int] = []
var _last_ai_word: String = ""
var _msg: String = ""
var _lang_code: String = "uk"
var _keys: String = ""
var _seeds: Array = []
var _dict: Array = []


func _ready() -> void:
	super._ready()
	if not ConfigManager.language_changed.is_connected(_on_lang_changed):
		ConfigManager.language_changed.connect(_on_lang_changed)


func _exit_tree() -> void:
	if ConfigManager.language_changed.is_connected(_on_lang_changed):
		ConfigManager.language_changed.disconnect(_on_lang_changed)


func _on_lang_changed() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var nxt := resolve_balda_lang(ConfigManager.get_current_language())
	if nxt != _lang_code:
		reset_game()
	else:
		queue_redraw()


static func resolve_balda_lang(code: String) -> String:
	var lc := code.strip_edges().to_lower()
	return lc if BALDA_LANGS.has(lc) else "en"


func _sync_dict_for_locale() -> void:
	_lang_code = resolve_balda_lang(ConfigManager.get_current_language())
	var spec: Dictionary = BALDA_LANGS[_lang_code]
	_keys = str(spec["keys"])
	_seeds = (spec["seeds"] as Array).duplicate()
	_dict = (spec["words"] as Array).duplicate()


func export_state() -> Dictionary:
	var out := super.export_state()
	out.erase("_keys")
	out.erase("_seeds")
	out.erase("_dict")
	return out


func _state_matches_locale(target_lang: String) -> bool:
	if _lang_code != target_lang:
		return false
	var spec: Dictionary = BALDA_LANGS[target_lang]
	var allowed_keys := str(spec["keys"])
	var words: Array = spec["words"]
	for ch: String in _board:
		if ch != "" and not allowed_keys.contains(ch):
			return false
	for item in _p1_words:
		if not words.has(str((item as Dictionary).get("w", ""))):
			return false
	for item in _p2_words:
		if not words.has(str((item as Dictionary).get("w", ""))):
			return false
	return true


func _on_state_restored() -> void:
	var target_lang := resolve_balda_lang(ConfigManager.get_current_language())
	if not _state_matches_locale(target_lang):
		reset_game()
		return
	_sync_dict_for_locale()
	if _kb_idx >= _keys.length():
		_kb_idx = 0


func get_game_title() -> String:
	return ConfigManager.t("g_balda", "Балда")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_balda", "1) Клік по сусідній порожній клітинці й літері знизу  2) Клік по літерах слова -> Enter/Здати | Backspace — відміна")


func reset_game() -> void:
	_sync_dict_for_locale()
	_board.clear()
	for _i: int in range(25):
		_board.append("")
	_used.clear()
	_p1_words.clear()
	_p2_words.clear()
	var seed_w: String = str(_seeds[randi() % _seeds.size()])
	for c: int in range(5):
		_board[2 * 5 + c] = seed_w[c]
	_used[seed_w] = true
	_p_score = 0
	_ai_score = 0
	_turn = 1
	_pass_streak = 0
	_placed_idx = -1
	_path.clear()
	_last_ai_word = ""
	_cursor = Vector2i(2, 2)
	_kb_idx = 0
	_show_cursor = false
	_msg = ConfigManager.t("mg_ba_start", "Початкове слово: %s. Оберіть клітинку!") % seed_w
	super.reset_game()
	status_changed.emit(_status_str())
	queue_redraw()


func _status_str() -> String:
	if _two_player:
		var t := ConfigManager.t("mg_balda_turn_p1", "Хід Гр.1") if _turn == 1 else ConfigManager.t("mg_balda_turn_p2", "Хід Гр.2")
		return ConfigManager.t("mg_ba_stat_2p", "%s | Г1 %d : %d Г2 | %s") % [t, _p_score, _ai_score, _msg]
	return ConfigManager.t("mg_ba_stat_1p", "Ви %d : %d Бот | %s") % [_p_score, _ai_score, _msg]


func _has_filled_neighbor(idx: int) -> bool:
	var r := idx / 5; var c := idx % 5
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var rr := r + d.y; var cc := c + d.x
		if rr >= 0 and rr < 5 and cc >= 0 and cc < 5 and _board[rr * 5 + cc] != "":
			return true
	return false


func _is_adj(a: int, b: int) -> bool:
	return abs(a / 5 - b / 5) + abs(a % 5 - b % 5) == 1


func _cur_word() -> String:
	var w := ""
	for idx: int in _path:
		w += _board[idx]
	return w


func _kb_cols() -> int:
	return maxi(1, ceili(float(_keys.length()) / 3.0))


func _kb_rect(i: int) -> Rect2:
	var cols := _kb_cols()
	var gap_x := 4.0
	var kw := minf(48.0, (616.0 - float(cols - 1) * gap_x) / float(cols))
	var row_w := float(cols) * kw + float(cols - 1) * gap_x
	var start_x := (CANVAS_SIZE.x - row_w) * 0.5
	var col := i % cols
	var row := i / cols
	return Rect2(start_x + float(col) * (kw + gap_x), 274.0 + float(row) * 39.0, kw, 34.0)


func _click_board_idx(idx: int) -> void:
	if _board[idx] == "" and _placed_idx < 0:
		if _has_filled_neighbor(idx):
			_placed_idx = idx
			_msg = ConfigManager.t("mg_ba_pick_let", "Оберіть літеру знизу!")
			AudioSfx.play_ui_click()
		else:
			AudioSfx.play_brick_bump()
			_msg = ConfigManager.t("mg_ba_adj", "Клітинка має межувати з літерою!")
		queue_redraw()
	elif _board[idx] != "":
		if _placed_idx < 0 or _board[_placed_idx] == "":
			_msg = ConfigManager.t("mg_ba_need_let", "Спочатку впишіть нову літеру!")
			queue_redraw(); return
		if idx in _path:
			if _path[_path.size() - 1] == idx:
				_path.pop_back(); AudioSfx.play_switch()
		elif _path.is_empty() or _is_adj(_path[_path.size() - 1], idx):
			_path.append(idx); AudioSfx.play_ui_click()
		queue_redraw()


func _pick_kb_letter(i: int) -> void:
	if _placed_idx < 0 or _board[_placed_idx] != "" or i < 0 or i >= _keys.length():
		return
	_board[_placed_idx] = _keys[i]
	_path.clear()
	_path.append(_placed_idx)
	_msg = ConfigManager.t("mg_ba_trace", "З'єднайте літери слова (клік) і натисніть Здати!")
	AudioSfx.play_puzzle_snap()
	queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if game_over:
		return
	if BTN_SUBMIT.has_point(pos):
		_submit_player_word(); return
	if BTN_CANCEL.has_point(pos):
		_cancel_turn(); return
	if BTN_PASS.has_point(pos):
		_cancel_turn()
		if _two_player:
			_pass_streak += 1
			if _pass_streak >= 2:
				_finish_game()
			else:
				_turn = 2 if _turn == 1 else 1
				_msg = ConfigManager.t("mg_balda_pass_next", "Пас — хід наступного гравця!")
				status_changed.emit(_status_str())
				queue_redraw()
		else:
			_msg = ConfigManager.t("mg_ba_pass_bot", "Пас — хід Бота!")
			_ai_turn()
		return

	# Check centered 5x5 board cells
	for r: int in range(5):
		for c: int in range(5):
			var rect := Rect2(BOARD_ORG + Vector2(float(c), float(r)) * CELL, Vector2(CELL, CELL))
			if rect.has_point(pos):
				_cursor = Vector2i(c, r)
				_click_board_idx(r * 5 + c)
				return

	# Check bottom on-screen keyboard
	if _placed_idx >= 0 and _board[_placed_idx] == "":
		for i: int in range(_keys.length()):
			if _kb_rect(i).has_point(pos):
				_kb_idx = i
				_pick_kb_letter(i)
				return


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_BACKSPACE:
		_cancel_turn(); return
	if phys_key == KEY_ENTER or phys_key == KEY_KP_ENTER:
		_submit_player_word(); return
	if game_over:
		return
	var active_p := 1 if (_two_player and _turn == 2) else 0
	var picking_alpha := _placed_idx >= 0 and _board[_placed_idx] == ""
	var step := get_key_move_step(phys_key, active_p, _two_player)
	if step != Vector2i.ZERO:
		_show_cursor = true
		if picking_alpha:
			var cols := _kb_cols()
			var max_rows := maxi(1, ceili(float(_keys.length()) / float(cols)))
			var col := (_kb_idx % cols + step.x + cols) % cols
			var row := clampi(_kb_idx / cols + step.y, 0, max_rows - 1)
			_kb_idx = clampi(row * cols + col, 0, _keys.length() - 1)
		else:
			_cursor = Vector2i(clampi(_cursor.x + step.x, 0, 4), clampi(_cursor.y + step.y, 0, 4))
		queue_redraw()
		return
	if is_player_action_key(phys_key, active_p, _two_player):
		_show_cursor = true
		if picking_alpha:
			_pick_kb_letter(_kb_idx)
		elif _cur_word().length() >= 3 and (_placed_idx in _path) and (_cursor.y * 5 + _cursor.x == _path[_path.size() - 1]):
			_submit_player_word()
		else:
			_click_board_idx(_cursor.y * 5 + _cursor.x)


func _cancel_turn() -> void:
	if _placed_idx >= 0:
		_board[_placed_idx] = ""
	_placed_idx = -1
	_path.clear()
	AudioSfx.play_switch()
	queue_redraw()


func _submit_player_word() -> void:
	if game_over or _placed_idx < 0 or not (_placed_idx in _path):
		AudioSfx.play_brick_bump(); return
	var w := _cur_word()
	if w.length() < 3:
		_msg = ConfigManager.t("mg_ba_min3", "Слово має бути від 3 літер!"); AudioSfx.play_brick_bump(); queue_redraw(); return
	if _used.has(w):
		_msg = ConfigManager.t("mg_ba_used", "Слово '%s' вже було!") % w; AudioSfx.play_brick_bump(); queue_redraw(); return
	if not (w in _dict):
		_msg = ConfigManager.t("mg_ba_not_found", "'%s' відсутнє у словнику гри!") % w
		AudioSfx.play_brick_bump()
		queue_redraw()
		return

	_used[w] = true
	_pass_streak = 0
	var pts := w.length() * 20
	if _two_player and _turn == 2:
		_ai_score += pts
		_p2_words.append({"w": w, "pts": pts})
		_last_ai_word = "%s (+%d)" % [w, pts]
		_msg = ConfigManager.t("mg_ba_p2_made", "Гр.2 склав: %s (+%d)") % [w, pts]
	else:
		_p_score += pts
		_p1_words.append({"w": w, "pts": pts})
		add_score(pts)
		_msg = (ConfigManager.t("mg_ba_p1_made", "Гр.1 склав: %s (+%d)") if _two_player else ConfigManager.t("mg_ba_you_made", "Ви склали: %s (+%d)")) % [w, pts]
	_placed_idx = -1
	_path.clear()
	AudioSfx.play_coin()
	if _two_player:
		if not ("" in _board):
			_finish_game()
		else:
			_turn = 2 if _turn == 1 else 1
			status_changed.emit(_status_str())
		queue_redraw()
	else:
		_ai_turn()


func _ai_turn() -> void:
	if not ("" in _board):
		_finish_game(); return
	var best_w := ""
	var best_cell := -1
	var best_ch := ""
	for cand: String in _dict:
		if _used.has(cand) or cand.length() <= best_w.length():
			continue
		var fit := _find_ai_placement(cand)
		if int(fit["cell"]) >= 0:
			best_w = cand
			best_cell = int(fit["cell"])
			best_ch = str(fit["ch"])
	if best_cell >= 0:
		_board[best_cell] = best_ch
		_used[best_w] = true
		var pts := best_w.length() * 20
		_ai_score += pts
		_p2_words.append({"w": best_w, "pts": pts})
		_last_ai_word = "%s (+%d)" % [best_w, pts]
	else:
		_last_ai_word = ConfigManager.t("mg_ba_pass_word", "Пас")
	if not ("" in _board):
		_finish_game()
	else:
		status_changed.emit(ConfigManager.t("mg_ba_bot_stat", "Ви %d : %d Бот | Бот: %s") % [_p_score, _ai_score, _last_ai_word])
	queue_redraw()


func _find_ai_placement(word: String) -> Dictionary:
	for r: int in range(5):
		for c: int in range(5):
			var idx := r * 5 + c
			var b_ch := _board[idx]
			if b_ch == word[0] or (b_ch == "" and _has_filled_neighbor(idx)):
				var res := _dfs_word(word, 0, idx, [idx], idx if b_ch == "" else -1, word[0] if b_ch == "" else "")
				if int(res["cell"]) >= 0:
					return res
	return {"cell": -1, "ch": ""}


func _dfs_word(w: String, wi: int, cur: int, vis: Array, ins_cell: int, ins_ch: String) -> Dictionary:
	if wi == w.length() - 1:
		return {"cell": ins_cell, "ch": ins_ch} if ins_cell >= 0 else {"cell": -1, "ch": ""}
	var r := cur / 5; var c := cur % 5
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var rr := r + d.y; var cc := c + d.x
		if rr < 0 or rr >= 5 or cc < 0 or cc >= 5: continue
		var ni := rr * 5 + cc
		if ni in vis: continue
		var nxt := _board[ni]
		var target := w[wi + 1]
		if nxt == target:
			var r1 := _dfs_word(w, wi + 1, ni, vis + [ni], ins_cell, ins_ch)
			if int(r1["cell"]) >= 0: return r1
		elif nxt == "" and ins_cell < 0 and _has_filled_neighbor(ni):
			var r2 := _dfs_word(w, wi + 1, ni, vis + [ni], ni, target)
			if int(r2["cell"]) >= 0: return r2
	return {"cell": -1, "ch": ""}


func _finish_game() -> void:
	game_over = true
	if _two_player:
		if _p_score > _ai_score:
			AudioSfx.play_fanfare()
			status_changed.emit(ConfigManager.t("mg_balda_p1_win", "ФІНАЛ: ПЕРЕМІГ ГРАВЕЦЬ 1 (%d : %d)! | R — ще") % [_p_score, _ai_score])
		elif _ai_score > _p_score:
			AudioSfx.play_fanfare()
			status_changed.emit(ConfigManager.t("mg_balda_p2_win", "ФІНАЛ: ПЕРЕМІГ ГРАВЕЦЬ 2 (%d : %d)! | R — ще") % [_p_score, _ai_score])
		else:
			AudioSfx.play_coin()
			status_changed.emit(ConfigManager.t("mg_balda_draw", "ФІНАЛ: НІЧИЯ %d : %d! | R — ще") % [_p_score, _ai_score])
		queue_redraw()
		return
	if _p_score >= _ai_score:
		AudioSfx.play_fanfare()
		add_score(150)
		status_changed.emit(ConfigManager.t("mg_ba_win_1p", "ФІНАЛ: ВИ ПЕРЕМОГЛИ %d : %d! | R — заново") % [_p_score, _ai_score])
	else:
		AudioSfx.play_hit()
		status_changed.emit(ConfigManager.t("mg_ba_lose_1p", "ФІНАЛ: Бот переміг %d : %d | R — реванш") % [_ai_score, _p_score])


func _draw_side_panel(f: Font, panel: Rect2, title: String, words: Array, active: bool, accent: Color, badge_tag: String = "") -> void:
	draw_bevel_rect(self, panel, Color(0.09, 0.12, 0.17), accent if active else Color(0.32, 0.40, 0.52), 0.20)
	var hdr_r := Rect2(panel.position.x + 6.0, panel.position.y + 6.0, panel.size.x - 12.0, 26.0)
	draw_bevel_rect(self, hdr_r, accent.darkened(0.68) if active else Color(0.13, 0.16, 0.22), accent if active else Color(0.38, 0.46, 0.58), 0.14)
	draw_shadow_string(self, f, Vector2(hdr_r.position.x + 6.0, hdr_r.position.y + 18.0), title, HORIZONTAL_ALIGNMENT_CENTER, hdr_r.size.x - 12.0, 14, accent.lightened(0.35) if active else Color(0.88, 0.90, 0.94))
	var lbl_words := ConfigManager.t("mg_ba_words_hdr", "Слова (%d)") % words.size()
	draw_string(f, Vector2(panel.position.x + 10.0, panel.position.y + 49.0), lbl_words, HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 50.0, 11, Color(0.68, 0.78, 0.86))
	if badge_tag != "":
		draw_string(f, Vector2(panel.end.x - 44.0, panel.position.y + 49.0), badge_tag, HORIZONTAL_ALIGNMENT_RIGHT, 34.0, 11, Color(0.96, 0.82, 0.34))
	draw_line(Vector2(panel.position.x + 8.0, panel.position.y + 54.0), Vector2(panel.end.x - 8.0, panel.position.y + 54.0), Color(0.30, 0.38, 0.50, 0.65), 1.0)

	var max_rows := 7
	var start_i := maxi(0, words.size() - max_rows)
	for row_i in range(mini(max_rows, words.size())):
		var wi := start_i + row_i
		var item: Dictionary = words[wi]
		var y := panel.position.y + 72.0 + float(row_i) * 18.0
		var is_last := (wi == words.size() - 1)
		var col_w := Color(0.98, 0.94, 0.72) if is_last else Color(0.84, 0.90, 0.94)
		draw_string(f, Vector2(panel.position.x + 10.0, y), "%d. %s" % [wi + 1, str(item["w"])], HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 62.0, 12, col_w)
		draw_string(f, Vector2(panel.end.x - 54.0, y), "+%d" % int(item["pts"]), HORIZONTAL_ALIGNMENT_RIGHT, 44.0, 12, accent.lightened(0.25))


func _draw() -> void:
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.08, 0.11, 0.15), Color(0.04, 0.06, 0.09))
	var f := ConfigManager.get_ui_font()

	# Left & Right Opponent Panels with Word Lists
	var p1_lbl := (ConfigManager.t("mg_ba_p1_hdr", "Гр.1: %d") if _two_player else ConfigManager.t("mg_ba_you_hdr", "Ви: %d")) % _p_score
	var p2_lbl := (ConfigManager.t("mg_ba_p2_hdr", "Гр.2: %d") if _two_player else ConfigManager.t("mg_ba_bot_hdr", "Бот: %d")) % _ai_score
	_draw_side_panel(f, LEFT_PANEL, p1_lbl, _p1_words, (not _two_player or _turn == 1) and not game_over, Color(0.32, 0.88, 1.0))
	_draw_side_panel(f, RIGHT_PANEL, p2_lbl, _p2_words, _two_player and _turn == 2 and not game_over, Color(1.0, 0.56, 0.34), _lang_code.to_upper())

	# Centered Top 5x5 Board
	draw_bevel_rect(self, Rect2(BOARD_ORG - Vector2(5, 5), Vector2(CELL * 5.0 + 10.0, CELL * 5.0 + 10.0)), Color(0.10, 0.14, 0.20), Color(0.84, 0.68, 0.28), 0.22)
	for r: int in range(5):
		for c: int in range(5):
			var idx := r * 5 + c
			var rect := Rect2(BOARD_ORG + Vector2(float(c), float(r)) * CELL, Vector2(CELL, CELL)).grow(-2.0)
			var bg := Color(0.14, 0.18, 0.25)
			if idx == _placed_idx: bg = Color(0.18, 0.44, 0.26)
			elif idx in _path: bg = Color(0.22, 0.38, 0.58)
			draw_rect(rect, bg)
			draw_rect(rect, Color(0.95, 0.80, 0.28) if idx in _path else Color(0.35, 0.42, 0.54), false, 1.6)
			if _board[idx] != "":
				draw_shadow_string(self, f, Vector2(rect.position.x, rect.position.y + 25.0), _board[idx], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 19, Color.WHITE)
	if _show_cursor and not game_over and not (_placed_idx >= 0 and _board[_placed_idx] == ""):
		var crect := Rect2(BOARD_ORG + Vector2(float(_cursor.x), float(_cursor.y)) * CELL, Vector2(CELL, CELL)).grow(-1.0)
		draw_rect(crect, Color(0.32, 0.88, 1.0) if _turn == 1 else Color(1.0, 0.56, 0.34), false, 2.2)

	# Middle Current Word & Status Strip
	draw_bevel_rect(self, Rect2(12.0, 206.0, 616.0, 24.0), Color(0.08, 0.11, 0.16), Color(0.26, 0.34, 0.46), 0.14)
	var word_txt := ConfigManager.t("mg_ba_word_lbl", "Слово: ") + _cur_word()
	draw_string(f, Vector2(20.0, 223.0), word_txt, HORIZONTAL_ALIGNMENT_LEFT, 210.0, 14, Color(0.32, 0.96, 0.62))
	var msg_fsz := 12
	if f != null:
		while msg_fsz > 9 and f.get_string_size(_msg, HORIZONTAL_ALIGNMENT_LEFT, -1, msg_fsz).x > 386.0:
			msg_fsz -= 1
	draw_string(f, Vector2(232.0, 222.0), _msg, HORIZONTAL_ALIGNMENT_RIGHT, 386.0, msg_fsz, Color(0.94, 0.90, 0.74))

	# Action Buttons Row
	MinigameBase.draw_ui_btn(self, BTN_SUBMIT, ConfigManager.t("mg_ba_submit", "Здати слово [Enter]"), _cur_word().length() >= 3 and not game_over, Color(0.24, 0.88, 0.46))
	MinigameBase.draw_ui_btn(self, BTN_CANCEL, ConfigManager.t("mg_ba_cancel", "Відміна [Bksp]"), _placed_idx >= 0 and not game_over, Color(0.86, 0.52, 0.24))
	MinigameBase.draw_ui_btn(self, BTN_PASS, ConfigManager.t("mg_ba_pass_btn", "Пропустити хід (Пас)"), not game_over)

	# Bottom Alphabet Keyboard
	var can_pick := _placed_idx >= 0 and _board[_placed_idx] == "" and not game_over
	for i: int in range(_keys.length()):
		var kr := _kb_rect(i)
		MinigameBase.draw_ui_btn(self, kr, _keys[i], can_pick, Color(0.85, 0.68, 0.28) if can_pick else Color(0.35, 0.38, 0.42))
		if _show_cursor and i == _kb_idx and can_pick:
			draw_rect(kr, Color(0.98, 0.88, 0.24), false, 2.2)

	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.18)
	if _two_player and game_over:
		var fin := (ConfigManager.t("mg_p1_wins_short", "ГР. 1 ПЕРЕМІГ (%d:%d)") % [_p_score, _ai_score]) if _p_score > _ai_score else ((ConfigManager.t("mg_p2_wins_short", "ГР. 2 ПЕРЕМІГ (%d:%d)") % [_p_score, _ai_score]) if _ai_score > _p_score else (ConfigManager.t("mg_draw_score_short", "НІЧИЯ (%d:%d)") % [_p_score, _ai_score]))
		draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % fin)
	else:
		draw_game_over_banner()
