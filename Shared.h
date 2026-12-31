// Shared by the keyboard half, the app half and the settings bundle.
//
// Since iOS 17 the keyboard is drawn in its own process, so the half that sees
// the finger and the half that owns the text cannot call each other. They talk
// through Darwin notifications, each carrying one 64-bit state value. Every
// message holds the whole current state, so a dropped message is harmless.
#import <Foundation/Foundation.h>
#import <notify.h>

// The package was once called this. Keeping it here keeps everyone's settings and stats.
#define USD_DOMAIN "com.unsaid.tweak"
#define USD_NOTE_SCRUB USD_DOMAIN ".scrub"   // keyboard -> app
#define USD_NOTE_ACK USD_DOMAIN ".ack"       // app -> keyboard
#define USD_NOTE_PREFS USD_DOMAIN ".prefs"   // state = packed settings
#define USD_NOTE_RELOAD USD_DOMAIN ".reload" // settings changed on disk
#define USD_NOTE_STAT USD_DOMAIN ".stat"     // app -> SpringBoard: how much one scrub removed

typedef NS_ENUM(uint8_t, USDPhase) {
    USDPhaseMove = 1,
    USDPhaseCommit = 2,
    USDPhaseCancel = 3,
    USDPhaseUndo = 4,
    USDPhaseDrawer = 5, // show the last removals to choose from
};

typedef NS_ENUM(uint8_t, USDStyle) {
    USDStyleHighlight = 0,
    USDStyleStrike = 1,
    USDStyleSelection = 2,
};

typedef NS_ENUM(uint8_t, USDSnap) {
    USDSnapNone = 0,
    USDSnapWord = 1,
    USDSnapSentence = 2,
};

// What removed text does.
typedef NS_ENUM(uint8_t, USDEffect) {
    USDEffectDust = 0,
    USDEffectVacuum = 1,
    USDEffectShatter = 2,
    USDEffectBurn = 3,
    USDEffectConfetti = 4,
    USDEffectSurprise = 5, // a different one each time
    USDEffectBlackHole = 6,
    USDEffectGlitch = 7,
    USDEffectMelt = 8,
    USDEffectInk = 9,
    USDEffectPixelate = 10,
    USDEffectCount = 11,
};

// Adds its own ticks and hits. The sound of the animation stays.
typedef NS_ENUM(uint8_t, USDPack) {
    USDPackNatural = 0,
    USDPackKeyboard = 1,
    USDPackRetro = 2,
    USDPackSamurai = 3,
    USDPackCount = 4,
};

typedef NS_ENUM(uint8_t, USDTheme) {
    USDThemeClassic = 0,
    USDThemeGlass = 1,
    USDThemeNeon = 2,
    USDThemeMinimal = 3,
    USDThemeWave = 4,
    USDThemeDots = 5,
    USDThemeRainbow = 6,
    USDThemeCandy = 7,
    USDThemeTape = 8,
    USDThemeWood = 9,
    USDThemeKatana = 10,
    USDThemePixel = 11,
    USDThemeGalaxy = 12,
    USDThemeLava = 13,
    USDThemeIce = 14,
    USDThemePiano = 15,
    USDThemeCircuit = 16,
    USDThemeBamboo = 17,
    USDThemeSunset = 18,
    USDThemeFilm = 19,
    USDThemeCount = 20,
};

// Who runs along the ruler.
typedef NS_ENUM(uint8_t, USDPet) {
    USDPetNone = 0,
    USDPetCat = 1,
    USDPetGhost = 2,
    USDPetSamurai = 3,
    USDPetCount = 4,
};

typedef struct {
    uint16_t session;
    USDPhase phase;
    USDSnap snap;
    uint16_t count; // characters, counted back from the cursor
} USDMessage;

#define USD_MAGIC 0xB5ULL

static inline uint64_t USDPackMessage(USDMessage m) {
    return (USD_MAGIC << 56) | ((uint64_t)m.session << 32) | ((uint64_t)m.phase << 24) |
           ((uint64_t)m.snap << 16) | m.count;
}

static inline BOOL USDUnpackMessage(uint64_t v, USDMessage *m) {
    if ((v >> 56) != USD_MAGIC) return NO;
    m->session = (v >> 32) & 0xFFFF;
    m->phase = (USDPhase)((v >> 24) & 0xFF);
    m->snap = (USDSnap)((v >> 16) & 0xFF);
    m->count = v & 0xFFFF;
    return m->phase >= USDPhaseMove && m->phase <= USDPhaseDrawer;
}

typedef struct {
    uint16_t session;
    uint16_t count; // characters really marked
    BOOL atStart;   // nothing left to mark
} USDAck;

static inline uint64_t USDPackAck(USDAck a) {
    return (USD_MAGIC << 56) | ((uint64_t)a.session << 32) | ((uint64_t)(a.atStart ? 1 : 0) << 16) | a.count;
}

static inline BOOL USDUnpackAck(uint64_t v, USDAck *a) {
    if ((v >> 56) != USD_MAGIC) return NO;
    a->session = (v >> 32) & 0xFFFF;
    a->atStart = (v >> 16) & 1;
    a->count = v & 0xFFFF;
    return YES;
}

// Settings also travel as a notification state: sandboxed apps cannot read the
// preferences file, but any process can read a state.
typedef struct {
    BOOL enabled, haptics, wordSnap, undo, crumble, sounds, sentences;
    USDStyle style;
    USDEffect effect;
    uint8_t color;       // 0 red, 1 blue, 2 purple, 3 orange, 4 green, 5 custom
    uint8_t sensitivity; // points of travel per character, 3...14
    uint32_t custom;     // 0xRRGGBB, used by color 5
    BOOL combo, drawer;
    USDPack pack;
    USDTheme theme;
    USDPet pet;
    BOOL boss;
} USDPrefs;

#define USD_COLOR_CUSTOM 5
#define USD_PREFS_MAGIC 0xB9ULL // changes whenever the layout below does

static inline USDPrefs USDDefaultPrefs(void) {
    return (USDPrefs){YES, YES, YES, YES, YES, YES, YES, USDStyleHighlight, USDEffectDust, 0, 7, 0x00C7BE,
                      YES, YES, USDPackNatural, USDThemeClassic, USDPetNone, NO};
}

// Bits: 0-7 switches, 8-9 style, 10-12 color, 13-16 sensitivity, 17-20 effect, 21-22 pack, 23 drawer,
// 24-47 custom color, 48-52 theme, 53-54 pet, 55 boss. That is all of them.
static inline uint64_t USDPackPrefs(USDPrefs p) {
    return (USD_PREFS_MAGIC << 56) | (p.enabled ? 1 : 0) | (p.haptics ? 2 : 0) | (p.wordSnap ? 4 : 0) |
           (p.undo ? 8 : 0) | (p.crumble ? 16 : 0) | (p.sounds ? 32 : 0) | (p.sentences ? 64 : 0) |
           ((uint64_t)(p.style & 3) << 8) | ((uint64_t)(p.color & 7) << 10) | ((uint64_t)(p.sensitivity & 15) << 13) |
           ((uint64_t)(p.effect & 15) << 17) | ((uint64_t)(p.custom & 0xFFFFFF) << 24) |
           (p.combo ? 128 : 0) | ((uint64_t)(p.pack & 3) << 21) | ((uint64_t)(p.drawer ? 1 : 0) << 23) | ((uint64_t)(p.theme & 31) << 48) |
           ((uint64_t)(p.pet & 3) << 53) | ((uint64_t)(p.boss ? 1 : 0) << 55);
}

static inline USDPrefs USDUnpackPrefs(uint64_t v) {
    if ((v >> 56) != USD_PREFS_MAGIC) return USDDefaultPrefs();
    USDPrefs p;
    p.enabled = (v & 1) != 0;
    p.haptics = (v & 2) != 0;
    p.wordSnap = (v & 4) != 0;
    p.undo = (v & 8) != 0;
    p.crumble = (v & 16) != 0;
    p.sounds = (v & 32) != 0;
    p.sentences = (v & 64) != 0;
    p.style = (USDStyle)((v >> 8) & 3);
    p.color = (v >> 10) & 7;
    p.sensitivity = MIN(14, MAX(3, (int)((v >> 13) & 15)));
    p.effect = (USDEffect)MIN((int)USDEffectCount - 1, (int)((v >> 17) & 15));
    p.combo = (v & 128) != 0;
    p.pack = (USDPack)((v >> 21) & 3);
    p.drawer = ((v >> 23) & 1) != 0;
    p.theme = (USDTheme)MIN((int)USDThemeCount - 1, (int)((v >> 48) & 31));
    p.pet = (USDPet)((v >> 53) & 3);
    p.boss = ((v >> 55) & 1) != 0;
    p.custom = (v >> 24) & 0xFFFFFF;
    return p;
}
static inline NSInteger USDReadInt(CFStringRef key, NSInteger fallback) {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue(key, CFSTR(USD_DOMAIN)));
    return [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : fallback;
}

// Only SpringBoard and Settings call these; both may read the preferences.
static inline USDPrefs USDStoredPrefs(void) {
    CFPreferencesAppSynchronize(CFSTR(USD_DOMAIN));
    USDPrefs d = USDDefaultPrefs(), p;
    p.enabled = USDReadInt(CFSTR("enabled"), d.enabled) != 0;
    p.haptics = USDReadInt(CFSTR("haptics"), d.haptics) != 0;
    p.wordSnap = USDReadInt(CFSTR("wordSnap"), d.wordSnap) != 0;
    p.undo = USDReadInt(CFSTR("undo"), d.undo) != 0;
    p.crumble = USDReadInt(CFSTR("crumble"), d.crumble) != 0;
    p.sounds = USDReadInt(CFSTR("sounds"), d.sounds) != 0;
    p.sentences = USDReadInt(CFSTR("sentences"), d.sentences) != 0;
    p.style = (USDStyle)USDReadInt(CFSTR("style"), d.style);
    p.color = (uint8_t)MIN(USD_COLOR_CUSTOM, MAX(0, USDReadInt(CFSTR("color"), d.color)));
    p.custom = (uint32_t)(USDReadInt(CFSTR("customColor"), d.custom) & 0xFFFFFF);
    p.effect = (USDEffect)MIN(USDEffectCount - 1, MAX(0, USDReadInt(CFSTR("effect"), d.effect)));
    p.combo = USDReadInt(CFSTR("combo"), d.combo) != 0;
    p.drawer = USDReadInt(CFSTR("drawer"), d.drawer) != 0;
    p.pack = (USDPack)MIN(USDPackCount - 1, MAX(0, USDReadInt(CFSTR("pack"), d.pack)));
    p.theme = (USDTheme)MIN(USDThemeCount - 1, MAX(0, USDReadInt(CFSTR("theme"), d.theme)));
    p.pet = (USDPet)MIN(USDPetCount - 1, MAX(0, USDReadInt(CFSTR("pet"), d.pet)));
    p.boss = USDReadInt(CFSTR("boss"), d.boss) != 0;
    p.sensitivity = (uint8_t)MIN(14, MAX(3, USDReadInt(CFSTR("sensitivity"), d.sensitivity)));
    return p;
}

static inline void USDPublishPrefs(void) {
    static int token = NOTIFY_TOKEN_INVALID;
    if (token == NOTIFY_TOKEN_INVALID &&
        notify_register_check(USD_NOTE_PREFS, &token) != NOTIFY_STATUS_OK) return;
    notify_set_state(token, USDPackPrefs(USDStoredPrefs()));
}

#pragma mark - Counter

// Only numbers travel, never text. The session makes two equal scrubs differ.
static inline uint64_t USDPackStat(uint16_t session, NSUInteger letters, NSUInteger words) {
    return (USD_MAGIC << 56) | ((uint64_t)session << 32) | ((uint64_t)MIN(words, 0xFFFF) << 16) | MIN(letters, 0xFFFF);
}

static inline void USDAddToTotal(CFStringRef key, NSInteger amount) {
    CFPreferencesSetAppValue(key, (__bridge CFNumberRef)@(USDReadInt(key, 0) + amount), CFSTR(USD_DOMAIN));
}

// SpringBoard keeps the totals, because a sandboxed app cannot write them.
static inline void USDCountStat(uint64_t v) {
    if ((v >> 56) != USD_MAGIC || !(v & 0xFFFF)) return;
    CFPreferencesAppSynchronize(CFSTR(USD_DOMAIN));
    USDAddToTotal(CFSTR("totalLetters"), v & 0xFFFF);
    USDAddToTotal(CFSTR("totalWords"), (v >> 16) & 0xFFFF);
    USDAddToTotal(CFSTR("totalSwipes"), 1);
    CFPreferencesAppSynchronize(CFSTR(USD_DOMAIN));
}
