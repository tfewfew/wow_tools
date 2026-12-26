WoWTools.lueur.RegisterSource(function(...)
-- Lueur : textes en allemand

local _, ns = ...

local L = {}
ns.LOCALES.deDE = L

L.LANGUAGE_NAME = "Deutsch"
L.PREFIX = "|cffffd200Lueur|r: "
L.YES = "ja"
L.NO = "nein"
L.SETTING = "%s: %s"
L.FORMAT_PERCENT = "%d %%"
L.FORMAT_RANGE = "%d m"
L.CONFIRM = "Bestätigen?"

L.COMMANDS = {
	gemeinsam = "shared",
	vorschau = "preview", effekt = "effect", farbe = "color", standard = "default", ["größe"] = "size",
	["intensität"] = "intensity", versatz = "offset", verblassen = "fade", symbol = "icon", schrift = "font", zeigen = "show",
	reichweite = "range", kampf = "combat", instanz = "instance", gesperrt = "unavailable", beruf = "profession",
	erz = "ore", kraut = "herb", truhe = "chest", schwimmer = "bobber", sonstiges = "other", ignorieren = "ignore", liste = "list",
	leeren = "clear", ziele = "objectives", hilfe = "help", taste = "key", keine = "none", sprache = "language",
	wechseln = "switch", profil = "profile", tauschen = "swap",
	nurlicht = "glowonly",
	klang = "sound", ["bücher"] = "books", rast = "rest",
	teich = "pond", anzahl = "count", sprung = "leap",
}

---------------------------------------------------------------------------
-- Catégories, états, effets
---------------------------------------------------------------------------

L.CATEGORY_ORE = "Erze"
L.CATEGORY_ORE_TIP = "Erzadern und Erzvorkommen."
L.CATEGORY_HERB = "Kräuter"
L.CATEGORY_HERB_TIP = "Pflanzen, die du sammeln kannst."
L.CATEGORY_QUEST = "Quests"
L.CATEGORY_QUEST_TIP = "Objekte, die zu einer deiner laufenden Quests gehören."
L.CATEGORY_CHEST = "Truhen"
L.CATEGORY_CHEST_TIP = "Truhen, Kisten und andere Behälter, die du plündern kannst."
L.CATEGORY_BOBBER = "Schwimmer"
L.CATEGORY_BOBBER_TIP = "Der Schwimmer deiner Angelschnur."
L.CATEGORY_OTHER = "Andere Objekte"
L.CATEGORY_OTHER_TIP = "Alltägliche Objekte: Türen, Briefkästen, Hebel…"

L.NAME_ORE = "Erz"
L.NAME_HERB = "Kraut"
L.NAME_QUEST = "Quest"
L.NAME_CHEST = "Truhe"
L.NAME_BOBBER = "Schwimmer"
L.NAME_OTHER = "Sonstiges"
L.NAME_NONE = "keine"
L.NAME_UNNAMED = "Jedes namenlose Objekt"

L.SAMPLE_ORE = "Kupferader"
L.SAMPLE_HERB = "Friedensblume"
L.SAMPLE_QUEST = "Vorratskiste"
L.SAMPLE_CHEST = "Ramponierte Truhe"
L.SAMPLE_BOBBER = "Schwimmer"
L.SAMPLE_OTHER = "Briefkasten"

L.STATE_FAR = "außer Reichweite"
L.STATE_READY = "in Reichweite"
L.STATE_LOCKED = "nicht verfügbar"

L.EFFECT_AURA = "Aura"
L.EFFECT_AURA_TIP = "Ein Lichthof mit Schwaden, Ring, Kometen und Glühwürmchen."
L.EFFECT_SUBTLE = "Dezent"
L.EFFECT_SUBTLE_TIP = "Ein sanfter Schein, ohne Ring und ohne Kometen."
L.EFFECT_SIGIL = "Siegel"
L.EFFECT_SIGIL_TIP = "Ein Runenkreis dreht sich langsam um das Objekt."
L.EFFECT_BRACKETS = "Sucher"
L.EFFECT_BRACKETS_TIP = "Vier Ecken rahmen das Objekt ein und rasten ein, sobald es in Reichweite ist."
L.EFFECT_VORTEX = "Wirbel"
L.EFFECT_VORTEX_TIP = "Lichtarme winden sich um das Objekt, wie ein Portal, das sich öffnet."
L.EFFECT_FLAME = "Flamme"
L.EFFECT_FLAME_TIP = "Feuerzungen steigen vom Objekt auf, in seiner Farbe."
L.EFFECT_RIFT = "Riss"
L.EFFECT_RIFT_TIP = "Ein von Licht umringtes schwarzes Loch saugt Funken in eine Spirale."
L.EFFECT_STORM = "Gewitter"
L.EFFECT_STORM_TIP = "Über dem Objekt ballt sich eine Gewitterwolke, aus der Blitze einschlagen."
L.EFFECT_GEYSER = "Geysir"
L.EFFECT_GEYSER_TIP = "Eine Lichtfontäne schießt aus dem Objekt und fällt um es herum zurück."
L.EFFECT_SPIRIT = "Geist"
L.EFFECT_SPIRIT_TIP = "Zwei Irrlichter tanzen um das Objekt und ziehen ein Lichtband hinter sich her."
L.EFFECT_BEAM = "Lichtsäule"
L.EFFECT_BEAM_TIP = "Eine Lichtsäule steigt vom Objekt auf, Funken ziehen an ihr empor."
L.EFFECT_BEACON = "Leuchtfeuer"
L.EFFECT_BEACON_TIP = "Ein Kristall schwebt über dem Objekt, durch einen Lichtfaden mit ihm verbunden."
L.EFFECT_ORBIT = "Umlaufbahn"
L.EFFECT_ORBIT_TIP = "Drei Irrlichter kreisen um das Objekt, jedes auf seiner eigenen Bahn."
L.EFFECT_RIPPLE = "Wellen"
L.EFFECT_RIPPLE_TIP = "Wellen breiten sich auf dem Boden um das Objekt aus."
L.EFFECT_POND = "Teich"
L.EFFECT_POND_TIP = "Fische und Schildkröten schwimmen gemeinsam in einem ruhigen Teich."
L.EFFECT_SPARKLE = "Funkeln"
L.EFFECT_SPARKLE_TIP = "Lichtpunkte funkeln um das Objekt, ganz ohne Kreis."

---------------------------------------------------------------------------
-- Menu
---------------------------------------------------------------------------

L.HEADER_SILHOUETTE = "Ausschnitt um den Charakter"
L.HEADER_OBJECTS = "Hervorgehobene Objekte"
L.HEADER_HIDE = "Effekt ausblenden"
L.HEADER_DETECTION = "Erkennung"
L.HEADER_GENERAL = "Allgemein"
L.HEADER_ADVANCED = "Erweitert"
L.SETTINGS = "Einstellungen"

L.SCOPE_ALL = "Alle"
L.SCOPE_ALL_TIP = "Was du einstellst, gilt für alle Kategorien. Eine Kategorie mit eigenem Wert für diese Einstellung verliert ihn."
L.SCOPE_ONE_TIP = "Was du einstellst, gilt nur für diese Kategorie; sie behält es, was auch immer mit den anderen geschieht."
L.EFFECT = "Effekt"
L.EFFECT_TIP = "Die Form des Lichts."
L.LOOK_OF_ALL = "Aussehen aller Objekte"
L.LOOK_OF = "Aussehen: %s"
L.OF_CATEGORY = "%s (%s)"
L.SHARED = "Wie alle Objekte"
L.SHARED_TIP = "Nimmt dieser Kategorie ihren eigenen Effekt und ihr eigenes Aussehen: Sie übernimmt wieder die aller Objekte."

L.SIZE = "Größe"
L.SIZE_TIP = "Wie groß der Effekt ist."
L.INTENSITY = "Intensität"
L.INTENSITY_TIP = "Wie hell der Effekt ist."
L.OFFSET = "Vertikaler Versatz"
L.OFFSET_TIP = "Verschiebt den Effekt gegenüber der Namensplakette des Objekts nach oben oder unten. Die Vorschau zeigt, wo er landet."
L.FADE = "Verblasst hinter der Umgebung"
L.FADE_TIP = "Der Effekt verblasst zusammen mit der Namensplakette des Objekts, etwa wenn die Umgebung es verdeckt."

L.SILHOUETTE = "Hinter meinem Charakter"
L.SILHOUETTE_TIP = "Der Effekt wird um deinen Charakter herum ausgeschnitten: Er scheint hinter dir zu liegen, statt dich zu überdecken."
L.ZONE_SIZE = "Größe"
L.ZONE_SIZE_TIP = "Vergrößern, wenn der Effekt in deinen Charakter hineinragt; verkleinern, wenn er zu viel Abstand hält. Jeder Charakter behält seinen eigenen Wert."
L.ZONE_HEIGHT = "Höhe"
L.ZONE_HEIGHT_TIP = "Verschiebt den Ausschnitt nach oben oder unten. Jeder Charakter behält seinen eigenen Wert."
L.ZONE_SHOW = "Umriss anzeigen"
L.ZONE_SHOW_TIP = "Zeichnet den Umriss des Ausschnitts in Rot: Er soll deinen Charakter eng umschließen. Verschwindet, wenn dieses Fenster geschlossen wird."

L.SHOW_NAME = "Namen anzeigen"
L.SHOW_NAME_TIP = "Schreibt den Namen des Objekts über es, anstelle dessen, den das Spiel schreibt."
L.SHOW_ICON = "Symbol anzeigen"
L.SHOW_ICON_TIP = "Zeigt das Interaktionssymbol des Objekts über ihm, anstelle dessen, das das Spiel zeichnet."
L.TEXT_SIZE = "Namensgröße"
L.TEXT_SIZE_TIP = "Größe des Namens über dem Objekt, gemessen am Text des Spiels."
L.FONT = "Schriftart des Namens"
L.FONT_TIP = "Schriftart des Namens über dem Objekt."
L.FONT_GAME = "Spielschrift"
L.COLOR = "Farbe"
L.COLOR_TIP = "Die Farbe des Effekts auf diesen Objekten."
L.COLOR_SECOND = "Zweite Farbe"
L.COLOR_SECOND_TIP = "Die Farbe der feinen Linien und Funken des Effekts auf diesen Objekten. Dieselbe wie die erste, bis du eine wählst."
L.TIP_COLOR_SAME = "Rechtsklick: wie die erste Farbe"
L.TIP_COLOR_SWAP = "Umschalt-Klick: beide Farben tauschen"
L.TIP_COLOR_SET = "Linksklick: Farbe wählen"
L.TIP_COLOR_RESET = "Rechtsklick: zurück zur ursprünglichen Farbe"
L.IGNORED = "Ignorierte Objekte: %d"
L.IGNORED_TIP = "Objekte, die nie einen Effekt erhalten, gleich welcher Kategorie. /lueur ignorieren liste nennt sie, /lueur ignorieren leeren vergisst sie alle."
L.IGNORE_TARGET = "Objekt ignorieren"
L.IGNORE_TARGET_TIP = "Ignoriert das Objekt, das Lueur gerade beleuchtet, und alle gleichnamigen. Vor einem bereits ignorierten Objekt hebt ein zweiter Klick das wieder auf."

L.HIDE_COMBAT = "Im Kampf"
L.HIDE_COMBAT_TIP = "Kein Effekt, solange du im Kampf bist."
L.HIDE_INSTANCE = "In Instanzen"
L.HIDE_INSTANCE_TIP = "Kein Effekt in Dungeons, Schlachtzügen und auf Schlachtfeldern."
L.HIDE_LOCKED = "Auf Objekten, die ich nicht nutzen kann"
L.HIDE_LOCKED_TIP = "Der Effekt erlischt auf einem Objekt, das das Spiel dir vorerst verweigert: Fertigkeit zu niedrig, Objekt verschlossen… Das Spiel verrät es erst, wenn du in Reichweite bist."
L.HIDE_UNTRAINED = "Kräuter und Erz: nur mit dem Beruf"
L.HIDE_UNTRAINED_TIP = "Kräuter leuchten nur, wenn dieser Charakter Kräuterkunde hat, Erz nur mit Bergbau."

L.RANGE = "Reichweite"
L.RANGE_TIP = "Bis zu welcher Entfernung das Spiel ein Objekt zum Hervorheben auswählen darf."
L.DIRECTION = "Richtung"
L.DIRECTION_TIP = "Wo das Spiel nach einem Objekt sucht."
L.ARC_0 = "Geradeaus"
L.ARC_0_TIP = "Nur was direkt vor dir steht."
L.ARC_1 = "Vor mir"
L.ARC_1_TIP = "Alles, was vor dir liegt."
L.ARC_2 = "Überall"
L.ARC_2_TIP = "In jeder Richtung, auch hinter deinem Rücken."
L.GLOW_ONLY = "Namen und Symbol des Spiels behalten"
L.GLOW_ONLY_TIP = "Lueur schreibt Namen und Symbol des Objekts nicht mehr und lässt, was das Spiel oder ein anderes Addon dort zeigt. Immer aktiv, solange Plumbers Soft-Target-Namensplakette eingeschaltet ist."

L.KEY = "Interaktionstaste"
L.KEY_TIP = "Die Taste, die das hervorgehobene Objekt aufhebt, sammelt oder benutzt, sobald es in Reichweite ist. Es ist die Interaktionstaste des Spiels: Sie funktioniert auch bei NSCs und lässt sich ebenso in der Tastaturbelegung des Spiels ändern."
L.KEY_NONE = "Nicht belegt"
L.KEY_LISTEN = "Taste drücken"
L.KEY_LISTEN_TIP = "Drücke die gewünschte Taste, Maustaste oder Mausradrichtung. Escape bricht ab."
L.KEY_TAKEN = "%s wird bereits für „%s“ verwendet. Drücke sie erneut, um sie stattdessen der Interaktion zu geben, oder wähle eine andere Taste."
L.TIP_KEY_SET = "Linksklick: Taste wählen"
L.TIP_KEY_CLEAR = "Rechtsklick: Taste entfernen"

L.LANGUAGE = "Sprache"
L.LANGUAGE_TIP = "Die Sprache der Texte und Befehle von Lueur."
L.LANGUAGE_AUTO = "Automatisch"

L.ENABLE = "Lueur aktivieren"
L.ENABLE_TIP = "Ist Lueur deaktiviert, erhält das Spiel deine ursprünglichen Zieleinstellungen zurück."
L.MINIMAP = "Minikartenknopf"
L.MINIMAP_TIP = "Zeigt den Knopf von Lueur am Rand der Minikarte."
L.DEBUG = "Diagnose im Chat anzeigen"
L.DEBUG_TIP = "Beschreibt im Chatfenster jedes anvisierte Objekt und was Lueur daraus schließt."

L.HEADER_SWITCH = "Kräuter- und Erzsuche"
L.NODE_SWITCH = "Beide Suchen abwechseln"
L.NODE_SWITCH_TIP = "Das Spiel zeigt die Punkte der Kräutersuche oder die der Mineraliensuche, nie beide. Lueur schaltet die andere Suche ein, sobald du dich weit genug bewegt hast. Jeder Charakter hat seine eigene Einstellung."
L.NODE_SWITCH_YARDS = "Wechsel alle"
L.NODE_SWITCH_YARDS_TIP = "Wie weit du läufst, bevor Lueur die andere Suche einschaltet."

L.PREVIEW_NO_MODEL = "3D-Modell auf diesem Client nicht verfügbar"
L.PREVIEW_HINT = "Ziehen: drehen  ·  Rechtsklick: verschieben  ·  Mausrad: zoomen"
L.HEADER_PROFILE = "Profil"
L.HEADER_PROFILE_TIP = "Ein benannter Satz von Einstellungen für Effekt, Erkennung und Ausblenden. Jeder Charakter nutzt das hier gewählte Profil."
L.PROFILE_DEFAULT = "Standard"
L.PROFILE_NEW = "Neu"
L.PROFILE_NEW_TIP = "Erstellt ein Profil mit den ursprünglichen Einstellungen und gibt es diesem Charakter."
L.PROFILE_COPY = "Kopieren"
L.PROFILE_COPY_TIP = "Erstellt ein Profil mit den Einstellungen dieses Profils und gibt es diesem Charakter."
L.PROFILE_RENAME = "Name"
L.PROFILE_RENAME_TIP = "Gibt diesem Profil einen anderen Namen."
L.PROFILE_DELETE = "Löschen"
L.PROFILE_DELETE_TIP = "Löscht dieses Profil. Charaktere, die es nutzten, erhalten wieder das erste. Ein zweiter Klick bestätigt."
L.PROFILE_OK = "OK"
L.PROFILE_CANCEL = "Abbrechen"
L.DEFAULTS = "Zurücksetzen"
L.DEFAULTS_TIP = "Setzt die Einstellungen dieses Profils und dieses Charakters auf ihre ursprünglichen Werte zurück. Ein zweiter Klick bestätigt."
L.FOOTER = "Lueur %s  ·  /lueur hilfe: alle Befehle"

L.OPTIONS_NOTE = "Lässt Erzadern, Kräuter, Questobjekte und Truhen aufleuchten, wenn du dich ihnen näherst."
L.OPTIONS_OPEN = "Einstellungen von Lueur öffnen"

L.TIP_ENABLED = "Aktiviert"
L.TIP_DISABLED = "Deaktiviert"
L.TIP_LEFT_CLICK = "Linksklick: Einstellungen öffnen"
L.TIP_RIGHT_CLICK = "Rechtsklick: aktivieren oder deaktivieren"
L.TIP_DRAG = "Ziehen: diesen Knopf verschieben"

---------------------------------------------------------------------------
-- Messages des commandes
---------------------------------------------------------------------------

L.MSG_ENABLED = "aktiviert."
L.MSG_DISABLED = "deaktiviert, deine ursprünglichen Einstellungen sind wiederhergestellt."
L.MSG_RESTART = "starte das Spiel vollständig neu, um die Aktualisierung von Lueur abzuschließen."
L.MSG_SILHOUETTE_ON = "der Effekt liegt hinter deinem Charakter."
L.MSG_SILHOUETTE_OFF = "der Effekt überdeckt deinen Charakter."
L.MSG_CUTOUT_UNAVAILABLE = "Ausschnitt nicht verfügbar: %s."
L.MSG_ZONE_SHOWN = "Ausschnitt in Rot umrissen: Er soll deinen Charakter eng umschließen."
L.MSG_ZONE_HIDDEN = "Umriss des Ausschnitts ausgeblendet."
L.MSG_SILHOUETTE_VALUES = "Silhouette: Größe %d %%, Höhe %d %%"
L.MSG_SILHOUETTE_USAGE = "Verwendung: /lueur silhouette | zeigen | <Größe {bodyScale}> [Höhe {bodyShift}]"
L.MSG_EFFECTS = "verfügbare Effekte: %s (aktuell: %s)"
L.MSG_FONTS = "verfügbare Schriftarten: %s (aktuell: %s)"
L.MSG_COLOR_TWO = "%s: Farben %s und %s"
L.MSG_COLOR = "%s: Farbe %s"
L.MSG_NO_PICKER = "dieser Client hat keine Farbauswahl: Tippe /lueur farbe <Kategorie> <rrggbb>."
L.MSG_SHARED = "%s: wieder Effekt und Aussehen aller Objekte."
L.MSG_HIDE_COMBAT = "Effekt im Kampf ausgeblendet: %s"
L.MSG_HIDE_INSTANCE = "Effekt in Instanzen ausgeblendet: %s"
L.MSG_HIDE_LOCKED = "Effekt auf nicht nutzbaren Objekten ausgeblendet: %s"
L.MSG_HIDE_UNTRAINED = "Effekt auf Kräutern und Erz ohne den Beruf ausgeblendet: %s"
L.MSG_GLOW_ONLY = "nur das Leuchten, die Namensplakette bleibt dem Spiel oder einem anderen Addon: %s"
L.MSG_IGNORED = "%s erhält keinen Effekt mehr."
L.MSG_UNIGNORED = "%s wird nicht mehr ignoriert."
L.MSG_IGNORED_ALREADY = "%s wird bereits ignoriert, wie alle Objekte dieses Namens. Wiederhole es, um das aufzuheben."
L.MSG_IGNORE_NO_TARGET = "kein Objekt vor dir, das ignoriert werden könnte."
L.MSG_IGNORE_LIST = "ignorierte Objekte: %s"
L.MSG_IGNORE_EMPTY = "kein Objekt wird ignoriert."
L.MSG_RANGE = "Reichweite: %d m"
L.MSG_RANGE_COMBAT = "Reichweite: %d m, wird nach dem Kampf angewendet."
L.MSG_RANGE_CLIENT = "Reichweite: %d m angefordert, der Client hat %s behalten."
L.MSG_KEY_COMBAT = "die Tastaturbelegung lässt sich im Kampf nicht ändern."
L.MSG_KEY_REFUSED = "das Spiel hat die Taste „%s“ abgelehnt."
L.MSG_KEY_REPLACED = "%s löst nicht mehr „%s“ aus."

L.FAIL_NO_MASK = "dieser Client unterstützt keine Masken"
L.FAIL_MASK_TEXTURE = "Maskentextur nicht gefunden (Spiel vollständig neu starten)"
L.FAIL_MASK_REFUSED = "der Client hat die Maske abgelehnt"

L.STATUS_CLIENT = "Client %s (%s), Sprache %s; Texte von Lueur: %s. Geltende Werte:"
L.STATUS_CVAR_UNKNOWN = "diesem Client unbekannt"
L.STATUS_CVAR_DEFAULT = " (Standard %s)"
L.STATUS_EXPECTED = "von Lueur erwartet: Reichweite %d, Bogen %d"
L.STATUS_GLOW_ONLY = "nur das Leuchten: %s | Plumbers Name des Soft-Ziels: %s"
L.STATUS_SILHOUETTE = "Effekt hinter dem Charakter: %s"
L.STATUS_UNAVAILABLE = "nicht verfügbar, %s"
L.STATUS_DIRECT = "Ziel direkt über „softinteract“ gelesen: %s"
L.STATUS_NOT_YET = "noch nicht beobachtet"
L.STATUS_RANGE_API = "Interaktionsreichweite lesbar: %s"
L.STATUS_LINE = "Angelschnur im Wasser: %s | laufende Kanalisierung: %s"
L.STATUS_HIDE = "im Kampf ausgeblendet: %s | in Instanzen: %s | auf nicht nutzbaren Objekten: %s | im Moment pausiert: %s"
L.STATUS_SWITCH = "Suchen im Wechsel: %s | verfügbar: %s"
L.MSG_PROFILES = "Profile: %s. Dieser Charakter nutzt: %s."
L.MSG_PROFILE_UNNAMED = "ein Profil braucht einen Namen."
L.MSG_PROFILE_TAKEN = "ein anderes Profil heißt bereits %s."
L.STATUS_PROFILE = "Profil: %s | Profile: %d"
L.STATUS_COST = "CPU seit dem letzten Status: Ziel %d Aufrufe, je %.3f ms (längster %.2f) | Animation %d Bilder, je %.3f ms (längstes %.2f)"
L.STATUS_TRAINED = "kein Effekt auf Kräutern und Erz ohne den Beruf: %s | Kräuterkunde: %s, Bergbau: %s"
L.STATUS_OBJECTS = "auf diesem Charakter angezeigte Kategorien: %s | ignorierte Objekte: %d"
L.STATUS_OWN = "Kategorien mit eigenen Einstellungen: %s"
L.STATUS_EFFECT = "Effekt: %s | Texturen: %s"
L.STATUS_KEY = "Interaktionstaste: %s"
L.TEXTURES_PENDING = "noch nicht geladen"
L.TEXTURES_MISSING = "nicht gefunden, Ersatzeffekt wird gezeigt (Spiel vollständig neu starten)"
L.TEXTURES_LOADED = "geladen"

L.OBJECTIVES_HEADER = "%d laufende(s) Questziel(e):"
L.OBJECTIVES_NOT_ITEM = "  (kein Objekt: nur mit dem ganzen Namen verglichen)"
L.OBJECTIVES_LEARNED = "aus einem Tooltip gelernt: %s (%s)"


---------------------------------------------------------------------------
-- Diagnostic (/lueur debug)
---------------------------------------------------------------------------

L.DEBUG_NO_TARGET = "kein Interaktionsziel mehr"
L.DEBUG_PAUSED = "pausiert (Kampf oder Instanz)"
L.DEBUG_LINE_OUT = "Angelschnur im Wasser: %d m angefordert, der Client hat %s behalten"
L.DEBUG_LINE_IN = "Angelschnur eingeholt: %d m angefordert, der Client hat %s behalten"
L.DEBUG_IGNORED = "%s ignoriert (kein Objekt der Spielwelt)"
L.DEBUG_SKIPPED = "%s ignoriert (steht auf deiner Liste ignorierter Objekte)"
L.DEBUG_HIDDEN = "%s → %s, kein Effekt (Kategorie ausgeblendet oder unbekannt)"
L.DEBUG_UNTRAINED = "%s → %s, kein Effekt (dieser Charakter hat den Beruf nicht)"
L.DEBUG_NO_PLATE = "%s → %s, erkannt, aber ohne Namensplakette: kein Effekt möglich"
L.DEBUG_CVARS_BACK = "%s wurde von %s geändert: Lueur setzt seine Werte erneut."
L.DEBUG_SHOWN = "%s → %s, %s"
L.DEBUG_CURSOR = "Mauszeiger: %s"
L.DEBUG_VIA = "Ziel: %s"
L.VIA_DIRECT = "direkt"
L.VIA_SWEEP = "Durchlauf"
L.DEBUG_RANGE = "in Interaktionsreichweite: %s"
L.DEBUG_OBJECT = "Objekt-ID: %s"
L.DEBUG_FISHING = "beim Angeln: %s"
L.DEBUG_QUEST = "questbezogen: %s"
L.DEBUG_MATCH = "einem Questziel zugeordnet durch: %s (%d laufende Questziele)"
L.MATCH_NONE = "nichts"
L.MATCH_CURSOR = "nichts, sein Mauszeiger sagt, was es ist"
L.MATCH_TOOLTIP = "seinen Tooltip"
L.MATCH_NAME = "seinen Namen"
L.MATCH_WORD = "das Wort „%s“"
L.MATCH_LOOT = "seine Beute, schon einmal genommen"
L.DEBUG_CHEST = "als Behälter erkannt durch: %s"
L.DEBUG_SECRET = "geheime Identität: %s"
L.DEBUG_BEHIND = "hinter der Kamera: %s"

---------------------------------------------------------------------------
-- Aide (/lueur hilfe)
---------------------------------------------------------------------------

L.HELP_HEADER = "Befehle:"
-- 2.1.0 : son, PNJ, objets à lire, alternance en ville, raccourcis
L.SOUND = "Klang bei Erkennung"
L.SOUND_TIP = "Klang, der gespielt wird, wenn ein neues Objekt aufleuchtet (einmal pro Objekt alle 30 Sekunden)."
L.SOUND_NONE = "Keiner"
L.SOUND_WAYPOINT = "Wegpunkt"
L.SOUND_PING = "Signal"
L.SOUND_CHIME = "Glockenspiel"
L.SOUND_TOAST = "Hinweis"
L.SOUND_COIN = "Münzen"
L.SOUND_PAGE = "Seite"
L.MSG_SOUNDS = "Klänge: %s. Aktiv: %s."
L.OTHER_READABLES = "Andere Objekte: nur Lesbares"
L.OTHER_READABLES_TIP = "In der Kategorie Andere Objekte leuchten nur Bücher, Notizen und Schilder."
L.NODE_SWITCH_REST = "Außer in Städten und Gasthäusern"
L.NODE_SWITCH_REST_TIP = "In einem Erholungsgebiet wechselt die Suche nicht. Sie wechselt nie auf einem Flug mit dem Flugmeister, stehend auf einem Schiff, im Kampf, vor einem feindlichen Ziel oder während der globalen Abklingzeit."
L.DEBUG_NOT_READABLE = "%s → sonstiges, nicht lesbares Objekt: kein Effekt"
L.MSG_CVAR_GIVEN = "%s wird auch von %s verwaltet: Lueur überlässt sie diesem Addon, um einen Konflikt zu vermeiden. /lueur on holt sie zurück."
L.MSG_INTERACT_OFF = "Die Interaktionstaste wurde in den Spieloptionen ausgeschaltet: Lueur schaltet sich ebenfalls aus, es braucht sie. /lueur on schaltet beides wieder ein."
L.WRITER_UNKNOWN = "das Spiel oder ein unbekanntes Addon"
L.STATUS_WRITER = "%s zuletzt geändert von %s, vor %d s"
L.STATUS_GIVEN = "%s überlassen an %s"
L.STATUS_GAMEPAD = "Controller-Oberfläche: %s (das Spiel stellt dann Interaktionstaste, Reichweite und Richtung selbst ein)"
L.BINDING_TOGGLE = "Lueur ein- oder ausschalten"
L.BINDING_SWITCH = "Wechsel der Suchen ein- oder ausschalten"
L.BINDING_IGNORE = "Beleuchtetes Objekt ignorieren"

-- Les réglages propres à l'effet Étang (2026-12-21) : écrits par Claude, relus par personne qui parle cette langue
L.POND_OPTIONS = "Teich anpassen"
L.POND_OPTIONS_TIP = "Wer im Teich schwimmt, wie viele, wie groß, in welchen Farben und ob sie springen."
L.BACK = "Zurück"
L.BACK_TIP = "Zurück zum Effekt und seinem Aussehen."
L.POND_FISH = "Art"
L.POND_FISH_TIP = "Jede Art einzeln einstellen. Mit 0 wird sie aus dem Teich entfernt."
L.FISH_KOI = "Koi-Karpfen"
L.FISH_GOLDFISH = "Schleierschwänze"
L.FISH_CATFISH = "Welse"
L.FISH_TROUT = "Forellen"
L.FISH_TURTLE = "Schildkröten"
L.POND_COUNT = "Anzahl"
L.POND_COUNT_TIP = "Jede Art einzeln einstellen. Mit 0 wird sie aus dem Teich entfernt."
L.POND_SCALE = "Größe"
L.POND_SCALE_TIP = "Größe dieser Art, ohne die anderen Arten oder den Teich zu ändern."
L.POND_MARKER = "Markierung des Angelkorkens"
L.POND_MARKER_TIP = "Markiert den Angelkorken auch bei durchsichtigem Teich."
L.MARKER_OPTIONS = "Markierung anpassen"
L.MARKER_OPTIONS_TIP = "Passt die Markierung unabhängig vom Teich an."
L.MARKER_ENABLED = "Markierung anzeigen"
L.MARKER_ENABLED_TIP = "Markiert den Angelkorken auch bei durchsichtigem Teich."
L.MARKER_STYLE = "Stil der Markierung"
L.MARKER_STYLE_TIP = "Wählt einen Lueur-Effekt für den Angelkorken."
L.MARKER_SIZE = "Größe der Markierung"
L.MARKER_SIZE_TIP = "Ändert nur die Größe der Markierung."
L.MARKER_OFFSET = "Vertikaler Versatz der Markierung"
L.MARKER_OFFSET_TIP = "Abstand zur Namensplakette des Angelkorkens. Negative Werte verschieben die Markierung nach unten."
L.MARKER_COLOR = "Farbe der Markierung"
L.MARKER_COLOR_TIP = "Die Farbe ist unabhängig von Wasser und Tieren."
L.MARKER_RESET = "Stil zurücksetzen"
L.MARKER_RESET_TIP = "Stellt das goldene Visier mit ursprünglicher Größe und Position wieder her."
L.MARKER_BACK = "Zum Teich"
L.MARKER_BACK_TIP = "Zurück zu den Teicheinstellungen."
L.POND_TRANSPARENT = "Durchsichtiger Teich"
L.POND_TRANSPARENT_TIP = "Blendet Teichgrund und Spiegelungen aus. Kielwasser und Spritzer bleiben sichtbar."
L.POND_LEAP = "Sprünge"
L.POND_LEAP_TIP = "Diese Art darf aus dem Wasser springen."
L.POND_ROBE = "Körper"
L.POND_ROBE_TIP = "Körperfarbe dieser Art."
L.POND_SPOTS = "Flecken"
L.POND_SPOTS_TIP = "Musterfarbe dieser Art."
L.TIP_COLOR_AUTO = "Rechtsklick für die natürliche Farbe"
L.POND_AUTO = "natürlich"
L.MSG_POND = "Teich: %s, Anzahl %d, Größe %d %%, Sprünge: %s, Körper %s, Flecken %s."
L.MSG_FISH = "Bewohner: %s. Aktiv: %s."

L.HELP = {
	"/lueur — öffnet oder schließt das Einstellungsfenster (wie ein Klick auf den Minikartenknopf)",
	"/lueur minimap — zeigt oder verbirgt den Minikartenknopf",
	"/lueur on | off — aktiviert oder deaktiviert Lueur (off stellt deine Einstellungen wieder her)",
	"/lueur vorschau — öffnet das Einstellungsfenster mit der Vorschau, die den Effekt auf einem 3D-Objekt zeigt",
	"/lueur effekt [Kategorie] <Name> — gibt diesen Effekt allen Kategorien oder nur einer (erz, kraut, quest, truhe, schwimmer, sonstiges); ohne Namen werden die Effekte aufgelistet",
	"/lueur farbe <Kategorie> <rrggbb> [<rrggbb>] | tauschen | standard — Farbe des Effekts einer Kategorie, und eine zweite Farbe für seine feinen Linien und Funken; tauschen vertauscht beide; ohne Farbe werden sie angezeigt",
	"/lueur gemeinsam <Kategorie> — gibt einer Kategorie wieder Effekt und Aussehen aller Objekte",
	"/lueur größe [Kategorie] <{size}> — Größe des Effekts (Standard {size=})",
	"/lueur intensität [Kategorie] <{intensity}> — Helligkeit des Effekts, in % (Standard {intensity=})",
	"/lueur versatz [Kategorie] <{offsetY}> — vertikaler Versatz des Effekts (Standard {offsetY=})",
	"/lueur verblassen [Kategorie] — ob der Effekt mit der Namensplakette verblasst (Objekt von der Umgebung verdeckt)",
	"/lueur name | symbol [Kategorie] — ob der Name des Objekts oder sein Symbol über ihm angezeigt wird; text [Kategorie] <{textSize}> stellt die Größe des Namens ein, in % (Standard {textSize=})",
	"/lueur schrift [Kategorie] <Name> | standard — Schriftart des Objektnamens; ohne Namen werden sie aufgelistet",
	"/lueur silhouette [Kategorie] — ob der Effekt hinter deinem Charakter liegt, statt ihn zu überdecken",
	"/lueur silhouette zeigen | <Größe %> [Höhe %] — zeigt den Ausschnitt und passt ihn an",
	"/lueur reichweite <{range}> — bis wohin das Spiel Objekte auswählt, in Metern (Standard {range=})",
	"/lueur arc <{arc}> — 0 genau voraus, 1 vor mir, 2 alle Richtungen (Standard {arc=})",
	"/lueur nurlicht — ob Lueur nur das Licht zeichnet und die Namensplakette des Ziels (Name, Symbol) dem Spiel oder einem anderen Addon überlässt",
	"/lueur kampf | instanz | gesperrt | beruf — ob der Effekt im Kampf, in Instanzen, auf nicht nutzbaren Objekten, auf Kräutern und Erz ohne den Beruf ausgeblendet wird",
	"/lueur taste <TASTE> | keine — belegt die Taste, die das hervorgehobene Objekt aufhebt (F, SHIFT-E, BUTTON4…); ohne Taste wird sie angezeigt",
	"/lueur erz | kraut | quest | truhe | schwimmer | sonstiges — zeigt oder verbirgt eine Kategorie, für diesen Charakter",
	"/lueur profil [<Name>] — listet die Profile auf oder gibt diesem Charakter das mit diesem Namen",
	"/lueur wechseln [<{nodeSwitchYards}>] — mit beiden Sammelberufen: wechselt beim Laufen zwischen Kräutersuche und Mineraliensuche; eine Zahl stellt die Strecke zwischen zwei Wechseln ein, in Metern (Standard {nodeSwitchYards=})",
	"/lueur klang [kategorie] <name> | keine — Klang, wenn ein neues Objekt aufleuchtet; ohne Namen werden sie aufgelistet",
	"/lueur teich [Kategorie] <Bewohner> [<{pondCount}> [<{pondScale}>]] | anzahl <{pondCount}> | größe <{pondScale}> | sprung | farbe <rrggbb> [<rrggbb>] | farbe standard — Nur der Name wählt eine einzelne Art. Zum Mischen Anzahl und Größe angeben. /lueur pond turtle 2 120 | /lueur pond koi color fff0cd ff5722 | /lueur pond koi leap | /lueur pond transparent | /lueur pond marker",
	"/lueur pond marker [brackets | sigil | beacon | ... | size <{markerSize}> | offset <{markerOffset}> | color <rrggbb> | default] — Passt die Markierung unabhängig vom Teich an.",
	"/lueur bücher — ob von den sonstigen Objekten nur die lesbaren aufleuchten (Bücher, Schilder)",
	"/lueur wechseln rast — ob die Suchen in Städten und Gasthäusern warten",
	"/lueur ignorieren — ignoriert das Objekt, vor dem du stehst, und alle gleichnamigen (zweimal bei einem ignorierten Objekt: hebt das auf); ignorieren liste, ignorieren leeren, ignorieren <Name>",
	"/lueur sprache <auto | de | en | es | fr | it | ko | pt | ru | zhCN | zhTW> — Sprache der Texte und Befehle von Lueur",
	"/lueur debug — beschreibt jedes anvisierte Objekt und was Lueur daraus schließt",
	"/lueur ziele — listet die Questziele auf, mit denen Objektnamen verglichen werden",
	"/lueur status — zeigt die Werte, die der Client tatsächlich anwendet",
	"/lueur hilfe — zeigt diese Liste",
}
end)
