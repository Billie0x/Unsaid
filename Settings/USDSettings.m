#import "USDSettings.h"
#import "../Crumble.m"
#import "../Pet.m"
#import "../RulerView.m"
#import "../Sounds.m"

NSNotificationName const USDSettingsChanged = @"USDSettingsChanged";

UIColor *USDAccent(void) {
    return USDAccentColor(USDStoredPrefs());
}

void USDSave(NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, CFSTR(USD_DOMAIN));
    USDPublishPrefs();
    notify_post(USD_NOTE_RELOAD);
    [NSNotificationCenter.defaultCenter postNotificationName:USDSettingsChanged object:key];
}

NSAttributedString *USDMarked(NSString *text, NSRange range, USDPrefs prefs, UIFont *font, UIColor *color) {
    NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:text
        attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: color}];
    if (!range.length) return s;
    UIColor *accent = USDAccentColor(prefs);
    if (prefs.style == USDStyleStrike) {
        [s addAttributes:@{NSStrikethroughStyleAttributeName: @(NSUnderlineStyleSingle), NSStrikethroughColorAttributeName: accent,
                           NSForegroundColorAttributeName: [color colorWithAlphaComponent:0.55]} range:range];
    } else {
        UIColor *back = prefs.style == USDStyleSelection ? UIColor.systemBlueColor : accent;
        [s addAttribute:NSBackgroundColorAttributeName value:[back colorWithAlphaComponent:0.38] range:range];
    }
    return s;
}
