#import "Sounds.h"
#import <AudioToolbox/AudioToolbox.h>

// Drawn from math, so the tweak needs no sound files that a sandboxed app might not reach.
// RENDER BEGIN (plain C)
static const double kRate = 44100;

static double tone(double hz, double t) {
    return sin(2 * M_PI * hz * t);
}

static double square(double hz, double t) {
    return tone(hz, t) >= 0 ? 0.6 : -0.6;
}

// One key of a mechanical keyboard, p seconds after it goes down.
static double keyTap(double p, double hiss, double body) {
    if (p < 0) return 0;
    return hiss * exp(-p * 380) * 0.8 + tone(2600, p) * exp(-p * 260) * 0.35 + tone(body, p) * exp(-p * 75) * 0.8;
}

static double pluck(double p, double hz) {
    double v = 0;
    for (int k = 1; k < 7 && p >= 0; k++) v += tone(hz * k, p) * exp(-p * (5 + 3 * k)) / k;
    return v;
}

// A number between 0 and 1 that is always the same for the same step.
static double chance(int step, double salt) {
    double x = sin(step * 127.1 + salt) * 43758.5453;
    return x - floor(x);
}

// Ids 0-12 are USDSound. From 13 on come tick, restore and remove of each sound pack, then the K.O.
static double *renderOne(int sound, uint32_t *count) {
    static const double length[] = {
        0.03, 0.2, 0.24,                 // tick, restore, remove
        0.6, 0.62, 0.75, 0.9, 0.75,      // dust, vacuum, shatter, burn, confetti
        0.95, 0.48, 0.9, 0.6, 0.55,      // black hole, glitch, melt, ink, pixelate
        0.07, 0.27, 0.3,                 // keyboard
        0.04, 0.4, 0.42,                 // retro
        0.07, 0.9, 0.95,                 // samurai
        1.3,                             // K.O.
    };
    static const double loudness[] = {
        0.6, 0.7, 0.85, 0.4, 0.85, 0.85, 0.85, 0.85, 0.6, 0.42, 0.75, 0.8, 0.38,
        0.6, 0.75, 0.9, 0.3, 0.5, 0.55, 0.5, 0.75, 0.85, 0.85,
    };
    const double seconds = length[sound];
    uint32_t frames = (uint32_t)(seconds * kRate), noise = 22222;
    double held = 0;
    double *out = calloc(frames, sizeof(double));
    double phase = 0, smooth = 0, deep = 0, grain = 0, low = 0, band = 0, peak = 0;
    for (uint32_t i = 0; i < frames; i++) {
        double t = i / kRate, u = t / seconds, v = 0;
        noise = noise * 1664525u + 1013904223u;
        double hiss = (noise >> 16) / 32768.0 - 1;
        double luck = ((noise >> 8) & 0xFFFF) / 65536.0; // decides when a grain falls
        smooth += (hiss - smooth) * 0.35;
        deep += (hiss - deep) * 0.05;
        switch (sound) {
            case 0: // tick: a small wooden tap
                v = (tone(1900, t) * 0.7 + hiss * 0.25) * exp(-t * 190);
                break;
            case 1: // restore: a note that slides up
                phase += 2 * M_PI * (430 + 620 * u) / kRate;
                v = sin(phase) * sin(M_PI * pow(u, 0.6));
                break;
            case 2: // remove: a crunch that drops away
                phase += 2 * M_PI * (520 - 380 * u) / kRate;
                v = (sin(phase) * 0.55 + smooth * 1.1 * (0.45 + 0.55 * pow(fabs(sin(M_PI * 3.5 * u)), 3))) * exp(-t * 13);
                break;
            case 3: // dust: a soft breath with sand running through it
                if (luck < 0.006 * (1 - u)) grain = 1;
                grain *= 0.988;
                v = ((hiss - smooth) * 0.15 + smooth * 0.6 + (hiss - smooth) * grain * 0.9) * fmin(1, u * 14) * pow(1 - u, 2);
                break;
            case 4: { // vacuum: air rushing in faster and faster, then the last bit pops through
                const double pop = 0.47;
                double w = fmin(1, t / pop), pull = t < pop ? pow(w, 1.3) : exp(-(t - pop) * 60);
                double cut = 2 * sin(M_PI * (260 + 2600 * w * w) / kRate); // a filter that sweeps up
                low += cut * band;
                band += cut * (hiss - low - 0.25 * band);
                phase += 2 * M_PI * (110 + 520 * w * w) / kRate;
                v = (band * 0.55 + sin(phase) * 0.3) * pull;
                if (t > pop) {
                    double p = t - pop;
                    v += sin(2 * M_PI * (300 * p + 520 * (1 - exp(-p * 40)) / 40)) * exp(-p * 28) * 1.1;
                }
                break;
            }
            case 5: { // shatter: one hard crack, then glass tinkling down
                const double hz[] = {3150, 4720, 2480, 5630, 3890, 6480, 2910, 5080, 4260, 6010};
                const double at[] = {0, 0, 0.012, 0.045, 0.085, 0.12, 0.175, 0.225, 0.3, 0.39};
                v = hiss * exp(-t * 55) * 1.1 + smooth * exp(-t * 28) * 0.6;
                for (int n = 0; n < 10; n++) {
                    double p = t - at[n];
                    if (p > 0) v += (tone(hz[n], p) + 0.5 * tone(hz[n] * 1.51, p)) * exp(-p * 24) * (0.42 - 0.025 * n);
                }
                break;
            }
            case 6: // burn: it catches with a whoosh, then crackles
                if (luck < 0.0007 + 0.0006 * (u > 0.2)) grain = 0.5 + ((noise >> 4) & 15) / 30.0;
                grain *= 0.991;
                v = deep * 3.2 * fmin(1, t / 0.09) * exp(-t * 4.5) + (hiss - deep) * grain * 1.3 * (1 - u * u);
                break;
            case 7: { // confetti: the popper, paper flutter, three happy notes
                const double hz[] = {1046.5, 1318.5, 1568, 2093};
                phase += 2 * M_PI * (180 + 900 * exp(-t * 45)) / kRate;
                v = sin(phase) * exp(-t * 32) + hiss * exp(-t * 80) * 0.8;
                v += (hiss - smooth) * 0.1 * fabs(tone(11, t)) * (1 - u);
                for (int n = 0; n < 4; n++) {
                    double p = t - 0.1 - n * 0.075;
                    if (p > 0) v += (tone(hz[n], p) + 0.3 * tone(hz[n] * 2, p)) * exp(-p * 11) * 0.36;
                }
                break;
            }
            case 8: { // black hole: a deep hum that sinks and swells until it snaps shut
                const double shut = 0.8;
                double w = fmin(1, t / shut), open = t < shut ? 1 : exp(-(t - shut) * 45);
                phase += 2 * M_PI * (38 + 170 * pow(1 - w, 1.6)) / kRate;
                v = ((sin(phase) + 0.4 * sin(2 * phase) + 0.2 * sin(3 * phase)) * (0.35 + 0.65 * w) * (0.75 + 0.25 * sin(2 * M_PI * (4 + 7 * w) * t))
                     + deep * 3 * w * w) * open;
                if (t > shut) v += tone(52, t - shut) * exp(-(t - shut) * 22) * 1.4;
                break;
            }
            case 9: { // glitch: a stuck, torn signal
                int step = (int)(t / 0.022);
                double kind = chance(step, 3.7), pitch = chance(step, 9.2);
                if (i % 14 == 0) held = hiss;
                v = kind < 0.22 ? 0 : kind < 0.5 ? held * 0.7 : square(150 + pitch * pitch * 2800, t);
                v *= sqrt(1 - u);
                break;
            }
            case 10: { // melt: it sags, and bubbles rise through it
                const double at[] = {0.04, 0.2, 0.33, 0.52, 0.66};
                phase += 2 * M_PI * (80 + 300 * (1 - u) * (1 - u)) / kRate;
                v = sin(phase + 1.4 * tone(6, t)) * 0.45 * exp(-t * 2);
                for (int n = 0; n < 5; n++) {
                    double p = t - at[n];
                    if (p > 0) v += sin(2 * M_PI * ((210 + 45 * n) * p + 1500 * p * p)) * exp(-p * 24) * (0.9 - 0.1 * n);
                }
                break;
            }
            case 11: { // ink: a fat drop, a splat and two small drips
                const double at[] = {0, 0.21, 0.34}, big[] = {1, 0.5, 0.35};
                v = smooth * exp(-t * 26) * 0.8 + deep * exp(-t * 14);
                for (int n = 0; n < 3; n++) {
                    double p = t - at[n];
                    if (p > 0) v += sin(2 * M_PI * ((1250 + 260 * n) * p - 850 * (1 - exp(-p * 55)) / 55)) * exp(-p * 30) * big[n];
                }
                break;
            }
            case 12: { // pixelate: a scale going down in square steps
                int step = (int)(t / 0.055);
                v = square(1568 * pow(2, -step * 3 / 12.0), t) * exp(-(t - step * 0.055) * 20) * (1 - 0.5 * u);
                break;
            }
            case 13: // keyboard tick: down and up
                v = keyTap(t, hiss, 330) + 0.35 * keyTap(t - 0.036, hiss, 520);
                break;
            case 14: // keyboard restore: three quick keys
                v = keyTap(t, hiss, 260) + keyTap(t - 0.075, hiss, 310) + keyTap(t - 0.15, hiss, 370);
                break;
            case 15: // keyboard remove: the big key, with its spring
                v = keyTap(t, hiss, 120) * 1.2 + tone(118, t) * exp(-t * 32) * 0.7 + tone(3100, t) * exp(-t * 18) * 0.05 + 0.5 * keyTap(t - 0.09, hiss, 210);
                break;
            case 16: // retro tick: a blip
                v = square(1175, t) * exp(-t * 60);
                break;
            case 17: // retro restore: a coin
                v = t < 0.08 ? square(988, t) : square(1319, t) * exp(-(t - 0.08) * 9);
                break;
            case 18: // retro remove: a laser falling in steps
                v = square(1320 * pow(2, -(int)(t / 0.03) * 3 / 12.0), t) * (1 - u) + held * 0.12 * (1 - u);
                if (i % 20 == 0) held = hiss;
                break;
            case 19: // samurai tick: wooden clappers
                v = tone(1250, t) * exp(-t * 95) + 0.5 * tone(1930, t) * exp(-t * 130) + hiss * exp(-t * 320) * 0.3;
                break;
            case 20: // samurai restore: two koto strings
                v = pluck(t, 440) + 0.9 * pluck(t - 0.13, 659.3);
                break;
            case 21: { // samurai remove: the blade cuts the air, then rings
                const double hz[] = {2350, 3710, 5190, 6820, 8130};
                const double cut = 0.1;
                if (t < cut) v = (hiss - smooth) * pow(t / cut, 2) * 0.9;
                else {
                    double p = t - cut;
                    v = hiss * exp(-p * 90) * 0.9;
                    for (int n = 0; n < 5; n++) v += (tone(hz[n], p) + 0.6 * tone(hz[n] * 1.004, p)) * exp(-p * (5 + 2 * n)) * 0.3;
                }
                break;
            }
            case 22: { // K.O.: one heavy blow, then the bell three times
                const double hz[] = {1320, 2110, 3170, 4480};
                phase += 2 * M_PI * (55 + 130 * exp(-t * 30)) / kRate;
                v = sin(phase) * exp(-t * 11) * 1.2 + hiss * exp(-t * 90) * 0.8;
                for (int n = 0; n < 3; n++) {
                    double p = t - 0.24 - n * 0.17;
                    for (int k = 0; k < 4 && p > 0; k++) v += tone(hz[k], p) * exp(-p * (4 + 3 * k)) * 0.4 / (1 + k * 0.6);
                }
                break;
            }
        }
        v *= fmin(1, i / 40.0) * fmin(1, (frames - i) / 800.0); // no clicks at the ends
        out[i] = v;
        peak = fmax(peak, fabs(v));
    }
    // The long ones have one sharp peak each. Rounding it off lets the rest be heard.
    double drive = sound == 15 || sound == 21 ? 5 : sound < 3 || sound >= 13 ? 1.5 : sound < 9 ? 4 : 2.5;
    for (uint32_t i = 0; i < frames && peak > 0; i++) out[i] = loudness[sound] * tanh(drive * out[i] / peak) / tanh(drive);
    *count = frames;
    return out;
}

// Fills a new buffer with samples between -1 and 1. The caller frees it.
// A pack brings its own tick, restore and hit; an animation keeps its sound under the hit.
static double *renderSound(int sound, int pack, uint32_t *count) {
    if (sound == 13) return renderOne(22, count);
    if (pack == 0) return renderOne(sound, count);
    int first = 13 + (pack - 1) * 3;
    if (sound < 3) return renderOne(first + sound, count);
    uint32_t a = 0, b = 0;
    double *own = renderOne(sound, &a), *hit = renderOne(first + 2, &b), peak = 0;
    *count = a > b ? a : b;
    double *out = calloc(*count, sizeof(double));
    for (uint32_t i = 0; i < *count; i++) {
        out[i] = (i < a ? own[i] * 0.6 : 0) + (i < b ? hit[i] * 0.8 : 0);
        peak = fmax(peak, fabs(out[i]));
    }
    for (uint32_t i = 0; i < *count && peak > 0; i++) out[i] *= 0.88 / peak;
    free(own);
    free(hit);
    return out;
}
// RENDER END

static NSData *soundData(USDSound sound, USDPack pack) {
    uint32_t frames = 0;
    double *samples = renderSound((int)sound, pack, &frames);
    uint32_t bytes = frames * 2;
    NSMutableData *data = [NSMutableData new];
    void (^put)(uint32_t, NSUInteger) = ^(uint32_t v, NSUInteger size) { [data appendBytes:&v length:size]; }; // little endian
    [data appendBytes:"RIFF" length:4]; put(36 + bytes, 4);
    [data appendBytes:"WAVEfmt " length:8]; put(16, 4); put(1, 2); put(1, 2);
    put((uint32_t)kRate, 4); put((uint32_t)kRate * 2, 4); put(2, 2); put(16, 2);
    [data appendBytes:"data" length:4]; put(bytes, 4);
    for (uint32_t i = 0; i < frames; i++) put((uint16_t)(int16_t)(samples[i] * 32000), 2);
    free(samples);
    return data;
}

// Each one is made the first time it is needed.
static SystemSoundID soundID(USDSound sound, USDPack pack) {
    static SystemSoundID ids[USDPackCount][USDSoundCount];
    static BOOL tried[USDPackCount][USDSoundCount];
    SystemSoundID *made = &ids[pack][sound];
    if (tried[pack][sound]) return *made;
    tried[pack][sound] = YES;
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"unsaid-3-%d-%ld.wav", pack, (long)sound]];
    if (![soundData(sound, pack) writeToFile:path atomically:YES]) return 0;
    if (AudioServicesCreateSystemSoundID((__bridge CFURLRef)[NSURL fileURLWithPath:path], made) != kAudioServicesNoError) {
        *made = 0;
        return 0;
    }
    UInt32 no = 0; // otherwise iOS mutes it when keyboard clicks are off
    AudioServicesSetProperty(kAudioServicesPropertyIsUISound, sizeof(SystemSoundID), made, sizeof(no), &no);
    return *made;
}

BOOL USDSoundReady(USDSound sound, USDPack pack) {
    return soundID(sound, pack) != 0;
}

void USDPlay(USDSound sound, USDPack pack) {
    static CFAbsoluteTime lastTick;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (sound == USDSoundTick) {
        if (now - lastTick < 0.04) return; // faster than this is just noise
        lastTick = now;
    }
    SystemSoundID own = soundID(sound, pack);
    AudioServicesPlaySystemSound(own ?: (sound == USDSoundTick ? 1104 : 1155)); // iOS's own key sounds
}

void USDPlayRemoved(USDPrefs prefs, USDEffect effect) {
    if (!prefs.sounds) return;
    // Surprise sits in the middle of the list and has no sound of its own.
    USDSound own = (USDSound)(USDSoundDust + effect - (effect > USDEffectSurprise ? 1 : 0));
    USDPlay(prefs.crumble && effect != USDEffectSurprise ? own : USDSoundRemove, prefs.pack);
}
