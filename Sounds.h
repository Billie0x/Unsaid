#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, USDSound) {
    USDSoundTick,    // one more letter marked
    USDSoundRemove,  // let go
    USDSoundRestore, // brought back
};

void USDPlay(USDSound sound);
BOOL USDSoundReady(USDSound sound); // YES when iOS accepted our own sound
