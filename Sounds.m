#import "Sounds.h"
#import <AudioToolbox/AudioToolbox.h>

// Drawn from math, so the tweak needs no sound files that a sandboxed app might not reach.
// RENDER BEGIN (plain C)
static const double kRate = 44100;

static double tone(double hz, double t) {
    return sin(2 * M_PI * hz * t);
}

// Fills a new buffer with samples between -1 and 1. The caller frees it.
static double *renderSound(int sound, uint32_t *count) {
    //                       tick  restore remove dust  vacuum shatter burn confetti
    const double length[] = {0.03, 0.2,    0.24,  0.6,  0.62,  0.75,   0.9, 0.75};
    const double loudness[] = {0.6, 0.7, 0.85, 0.4, 0.85, 0.85, 0.85, 0.85};
    const double seconds = length[sound];
    uint32_t frames = (uint32_t)(seconds * kRate), noise = 22222;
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
        }
        v *= fmin(1, i / 40.0) * fmin(1, (frames - i) / 800.0); // no clicks at the ends
        out[i] = v;
        peak = fmax(peak, fabs(v));
    }
    // The long ones have one sharp peak each. Rounding it off lets the rest be heard.
    double drive = sound < 3 ? 0 : 4;
    for (uint32_t i = 0; i < frames && peak > 0; i++) {
        double x = out[i] / peak;
        out[i] = loudness[sound] * (drive > 0 ? tanh(drive * x) / tanh(drive) : x);
    }
    *count = frames;
    return out;
}
// RENDER END

static NSData *soundData(USDSound sound) {
    uint32_t frames = 0;
    double *samples = renderSound((int)sound, &frames);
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

static SystemSoundID soundID(USDSound sound) {
    static SystemSoundID ids[USDSoundCount];
    static BOOL tried[USDSoundCount];
    if (tried[sound]) return ids[sound];
    tried[sound] = YES;
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"unsaid-2-%ld.wav", (long)sound]];
    if (![soundData(sound) writeToFile:path atomically:YES]) return 0;
    if (AudioServicesCreateSystemSoundID((__bridge CFURLRef)[NSURL fileURLWithPath:path], &ids[sound]) != kAudioServicesNoError) {
        ids[sound] = 0;
        return 0;
    }
    UInt32 no = 0; // otherwise iOS mutes it when keyboard clicks are off
    AudioServicesSetProperty(kAudioServicesPropertyIsUISound, sizeof(SystemSoundID), &ids[sound], sizeof(no), &no);
    return ids[sound];
}

BOOL USDSoundReady(USDSound sound) {
    return soundID(sound) != 0;
}

void USDPlay(USDSound sound) {
    static CFAbsoluteTime lastTick;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (sound == USDSoundTick) {
        if (now - lastTick < 0.04) return; // faster than this is just noise
        lastTick = now;
    }
    SystemSoundID own = soundID(sound);
    AudioServicesPlaySystemSound(own ?: (sound == USDSoundTick ? 1104 : 1155)); // iOS's own key sounds
}

void USDPlayRemoved(USDPrefs prefs, USDEffect effect) {
    if (!prefs.sounds) return;
    USDPlay(prefs.crumble && effect < USDEffectSurprise ? (USDSound)(USDSoundDust + effect) : USDSoundRemove);
}
