#import <Foundation/Foundation.h>
#import "Shared.h"

typedef NS_ENUM(NSInteger, USDSound) {
    USDSoundTick,    // one more letter marked
    USDSoundRestore, // brought back
    USDSoundRemove,  // let go, with animations off
    USDSoundDust,    // the rest go with the animation of the same name
    USDSoundVacuum,
    USDSoundShatter,
    USDSoundBurn,
    USDSoundConfetti,
    USDSoundBlackHole,
    USDSoundGlitch,
    USDSoundMelt,
    USDSoundInk,
    USDSoundPixelate,
    USDSoundKO,      // Boss Fight won; the same in every pack
    USDSoundCount,
};

void USDPlay(USDSound sound, USDPack pack);
// The sound for removed text. The effect must not be Surprise any more; see USDPickEffect.
void USDPlayRemoved(USDPrefs prefs, USDEffect effect);
BOOL USDSoundReady(USDSound sound, USDPack pack); // YES when iOS accepted our own sound
