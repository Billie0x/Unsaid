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
    USDSoundCount,
};

void USDPlay(USDSound sound);
// The sound for removed text. The effect must not be Surprise any more; see USDPickEffect.
void USDPlayRemoved(USDPrefs prefs, USDEffect effect);
BOOL USDSoundReady(USDSound sound); // YES when iOS accepted our own sound
