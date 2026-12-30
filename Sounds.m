#import "Sounds.h"
#import <AudioToolbox/AudioToolbox.h>

static const double kRate = 44100;

// Drawn from math, so the tweak needs no sound files that a sandboxed app might not reach.
static NSData *soundData(USDSound sound) {
    const double length[] = {0.03, 0.24, 0.2};
    uint32_t frames = (uint32_t)(length[sound] * kRate), bytes = frames * 2;
    NSMutableData *data = [NSMutableData new];
    void (^put)(uint32_t, NSUInteger) = ^(uint32_t v, NSUInteger size) { [data appendBytes:&v length:size]; }; // little endian
    [data appendBytes:"RIFF" length:4]; put(36 + bytes, 4);
    [data appendBytes:"WAVEfmt " length:8]; put(16, 4); put(1, 2); put(1, 2);
    put((uint32_t)kRate, 4); put((uint32_t)kRate * 2, 4); put(2, 2); put(16, 2);
    [data appendBytes:"data" length:4]; put(bytes, 4);

    uint32_t noise = 22222;
    double phase = 0, smooth = 0;
    for (uint32_t i = 0; i < frames; i++) {
        double t = i / kRate, u = t / length[sound], v = 0;
        noise = noise * 1664525u + 1013904223u;
        double hiss = (noise >> 16) / 32768.0 - 1;
        smooth += (hiss - smooth) * 0.35;
        if (sound == USDSoundTick) { // a small wooden tick
            phase += 2 * M_PI * 1900 / kRate;
            v = (sin(phase) * 0.7 + hiss * 0.25) * exp(-t * 190);
        } else if (sound == USDSoundRemove) { // a crunch that drops away
            phase += 2 * M_PI * (520 - 380 * u) / kRate;
            double bites = 0.45 + 0.55 * pow(fabs(sin(M_PI * 3.5 * u)), 3);
            v = (sin(phase) * 0.55 + smooth * 1.1 * bites) * exp(-t * 13);
        } else { // the same thing backwards: up it comes
            phase += 2 * M_PI * (430 + 620 * u) / kRate;
            v = sin(phase) * 0.6 * sin(M_PI * pow(u, 0.6));
        }
        v *= MIN(1, i / 40.0) * MIN(1, (frames - i) / 200.0); // no clicks at the ends
        put((uint16_t)(int16_t)(MAX(-1, MIN(1, v)) * 30000), 2);
    }
    return data;
}

static SystemSoundID soundID(USDSound sound) {
    static SystemSoundID ids[3];
    static BOOL tried[3];
    if (tried[sound]) return ids[sound];
    tried[sound] = YES;
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"unsaid-1-%ld.wav", (long)sound]];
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
