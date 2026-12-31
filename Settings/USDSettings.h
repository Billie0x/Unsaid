#import "../Crumble.h"
#import "../Pet.h"
#import "../RulerView.h"
#import "../Sounds.h"

// Posted when a setting changes, so the demo and the pickers can redraw.
extern NSNotificationName const USDSettingsChanged;

UIColor *USDAccent(void); // the color chosen for the ruler
void USDSave(NSString *key, id value); // nil goes back to the default

// Marks part of a string the way the tweak marks text.
NSAttributedString *USDMarked(NSString *text, NSRange range, USDPrefs prefs, UIFont *font, UIColor *color);
