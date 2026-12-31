#import "TextEngine.h"
#import "Crumble.h"
#import "Drawer.h"
#import "RulerView.h"
#import "Sounds.h"

static const NSInteger kWindow = 4000;  // most characters one scrub can reach
static const NSInteger kBlindMax = 500; // cap where the text cannot be read
static const NSUInteger kHistory = 10;  // removals that can be brought back

USDPrefs USDCurrentPrefs(void) {
    static int token = NOTIFY_TOKEN_INVALID;
    if (token == NOTIFY_TOKEN_INVALID &&
        notify_register_check(USD_NOTE_PREFS, &token) != NOTIFY_STATUS_OK) return USDDefaultPrefs();
    uint64_t state = 0;
    notify_get_state(token, &state);
    return USDUnpackPrefs(state);
}

#pragma mark - First responder

static __weak UIResponder *gFoundResponder;

@interface UIResponder (Unsaid)
- (void)usd_captureFirstResponder:(id)sender;
@end

@implementation UIResponder (Unsaid)
- (void)usd_captureFirstResponder:(id)sender {
    gFoundResponder = self;
}
@end

static UIResponder<UITextInput> *USDFocusedInput(void) {
    gFoundResponder = nil;
    // An action sent to nil is delivered to the first responder.
    [UIApplication.sharedApplication sendAction:@selector(usd_captureFirstResponder:) to:nil from:nil forEvent:nil];
    UIResponder *found = gFoundResponder;
    if (![found conformsToProtocol:@protocol(UITextInput)]) return nil;
    if ([found isKindOfClass:UITextView.class] && !((UITextView *)found).isEditable) return nil;
    return (UIResponder<UITextInput> *)found;
}

#pragma mark - Engine

@interface USDRemoval : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, weak) UIResponder *input;
@end
@implementation USDRemoval
@end

// Where the sentence holding this character begins.
static NSUInteger sentenceStart(NSString *text, NSUInteger index) {
    __block NSUInteger start = index;
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                             options:NSStringEnumerationBySentences | NSStringEnumerationSubstringNotRequired
                          usingBlock:^(NSString *s, NSRange range, NSRange enclosing, BOOL *stop) {
        if (!NSLocationInRange(index, enclosing)) return;
        start = MIN(index, range.location);
        *stop = YES;
    }];
    return start;
}

static NSUInteger wordCount(NSString *text) {
    __block NSUInteger count = 0;
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                             options:NSStringEnumerationByWords | NSStringEnumerationSubstringNotRequired
                          usingBlock:^(NSString *s, NSRange range, NSRange enclosing, BOOL *stop) { count++; }];
    return count;
}

@implementation USDTextEngine {
    int _scrubToken, _ackToken, _statToken;
    BOOL _keyboardIsOurs;
    CGRect _keyboardFrame; // on screen
    NSUInteger _heard;     // count at the last tick

    BOOL _active;
    int _lastSession, _finishedSession;
    __weak UIResponder<UITextInput> *_input;
    UITextRange *_originalRange;
    UITextPosition *_anchor;
    NSString *_text; // text before the cursor; nil when it cannot be read
    BOOL _windowReachesStart;
    NSUInteger _markedLength; // UTF-16 units
    NSUInteger _markedCount;  // visible characters
    CAShapeLayer *_overlay;

    NSMutableArray<USDRemoval *> *_history; // newest last, gone when the app is left
    __weak USDDrawer *_drawer;
}

+ (instancetype)shared {
    static USDTextEngine *engine;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ engine = [self new]; });
    return engine;
}

- (void)start {
    _lastSession = _finishedSession = -1;
    _ackToken = _statToken = NOTIFY_TOKEN_INVALID;
    _history = [NSMutableArray new];
    notify_register_check(USD_NOTE_ACK, &_ackToken);
    notify_register_check(USD_NOTE_STAT, &_statToken);

    __weak typeof(self) weakSelf = self;
    notify_register_dispatch(USD_NOTE_SCRUB, &_scrubToken, dispatch_get_main_queue(), ^(int token) {
        USDTextEngine *engine = weakSelf;
        uint64_t state = 0;
        USDMessage message;
        // Every UIKit process hears this. Only the one being typed in may act.
        if (!engine || !engine->_keyboardIsOurs) return;
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
        if (notify_get_state(token, &state) != NOTIFY_STATUS_OK || !USDUnpackMessage(state, &message)) return;
        [engine handle:message];
    });

    for (NSNotificationName name in @[UIKeyboardWillShowNotification, UIKeyboardDidShowNotification,
                                      UIKeyboardWillChangeFrameNotification]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardChanged:) name:name object:nil];
    }
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardGone:)
                                               name:UIKeyboardDidHideNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(appLeft:)
                                               name:UIApplicationWillResignActiveNotification object:nil];
}

- (void)keyboardChanged:(NSNotification *)note {
    NSNumber *local = note.userInfo[UIKeyboardIsLocalUserInfoKey];
    _keyboardIsOurs = local.boolValue; // unknown means no: never edit the wrong app
    _keyboardFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
}

- (void)keyboardGone:(NSNotification *)note {
    _keyboardIsOurs = NO;
    [_drawer close];
    [self abandon];
}

- (void)appLeft:(NSNotification *)note {
    [self abandon];
    [_drawer close]; // its text must not show in the app switcher
    [_history removeAllObjects];
}

- (BOOL)canHandleLocally {
    return USDFocusedInput() != nil;
}

- (void)handle:(USDMessage)m {
    if (m.session == _finishedSession) return; // late or repeated message
    if (m.phase == USDPhaseUndo) {
        _finishedSession = m.session;
        [_drawer close];
        [self restoreLastDeletion];
        return;
    }
    if (m.phase == USDPhaseDrawer) {
        _finishedSession = m.session;
        [self showDrawer];
        return;
    }
    if (m.session != _lastSession) {
        [_drawer close];
        [self abandon];
        _lastSession = m.session;
        if (m.phase == USDPhaseCancel || ![self begin]) {
            _finishedSession = m.session;
            return;
        }
    }
    if (!_active) return;

    UIResponder<UITextInput> *input = _input;
    if (!input || !input.isFirstResponder || m.phase == USDPhaseCancel) {
        _finishedSession = m.session;
        [self abandon];
        return;
    }
    [self mark:m input:input];
    if (m.phase == USDPhaseCommit) {
        _finishedSession = m.session;
        [self commit:m input:input];
    }
}

- (BOOL)begin {
    UIResponder<UITextInput> *input = USDFocusedInput();
    if (!input) return NO;
    // Finish any Chinese/Japanese composition so offsets refer to real text.
    if (input.markedTextRange) [input unmarkText];

    _input = input;
    _text = nil;
    _markedLength = 0;
    _active = YES;
    _originalRange = input.selectedTextRange;
    _anchor = _originalRange.end;

    UITextPosition *start = input.beginningOfDocument;
    if (!_anchor || !start) return YES; // web view: carry on without a preview
    NSInteger total = [input offsetFromPosition:start toPosition:_anchor];
    if (total < 0) return YES;
    NSInteger window = MIN(total, kWindow);
    UITextPosition *from = [input positionFromPosition:_anchor offset:-window];
    UITextRange *range = from ? [input textRangeFromPosition:from toPosition:_anchor] : nil;
    NSString *text = range ? ([input textInRange:range] ?: @"") : nil;
    // Offsets must match the string one for one or we would cut the wrong text.
    if (text && (NSInteger)text.length == window) {
        _text = text;
        _windowReachesStart = window == total;
    }
    return YES;
}

- (UITextRange *)markedRangeFor:(UIResponder<UITextInput> *)input {
    if (!_markedLength) return nil;
    UITextPosition *from = [input positionFromPosition:_anchor offset:-(NSInteger)_markedLength];
    return from ? [input textRangeFromPosition:from toPosition:_anchor] : nil;
}

- (void)mark:(USDMessage)m input:(UIResponder<UITextInput> *)input {
    USDAck ack = {m.session, m.count, NO};
    if (_text) {
        // Step by whole visible characters, so an emoji is never cut in half.
        NSUInteger index = _text.length, count = 0;
        while (index > 0 && count < m.count) {
            index = [_text rangeOfComposedCharacterSequenceAtIndex:index - 1].location;
            count++;
        }
        if (m.snap == USDSnapSentence && count > 0) {
            NSUInteger start = sentenceStart(_text, index);
            while (index > start) {
                index = [_text rangeOfComposedCharacterSequenceAtIndex:index - 1].location;
                count++;
            }
        } else if (m.snap == USDSnapWord && count > 0) {
            NSCharacterSet *space = NSCharacterSet.whitespaceAndNewlineCharacterSet;
            while (index > 0 && ![space characterIsMember:[_text characterAtIndex:index - 1]]) {
                index = [_text rangeOfComposedCharacterSequenceAtIndex:index - 1].location;
                count++;
            }
        }
        ack.count = (uint16_t)count;
        _markedCount = count;
        ack.atStart = index == 0;
        NSUInteger length = _text.length - index;
        if (length != _markedLength) {
            _markedLength = length;
            [self drawIn:input];
        }
    } else if (m.count >= kBlindMax) {
        ack.count = kBlindMax;
        ack.atStart = YES;
    }
    if (m.phase == USDPhaseMove && ack.count != _heard && USDCurrentPrefs().sounds) USDPlay(USDSoundTick, USDCurrentPrefs().pack);
    _heard = ack.count;
    notify_set_state(_ackToken, USDPackAck(ack));
    notify_post(USD_NOTE_ACK);
}

- (UIView *)viewOf:(UIResponder<UITextInput> *)input {
    UIView *view = [input respondsToSelector:@selector(textInputView)] ? input.textInputView : nil;
    return view || ![input isKindOfClass:UIView.class] ? view : (UIView *)input;
}

- (NSArray<NSValue *> *)rectsOf:(UITextRange *)range in:(UIResponder<UITextInput> *)input {
    NSMutableArray *rects = [NSMutableArray new];
    for (UITextSelectionRect *piece in [input selectionRectsForRange:range]) {
        CGRect rect = piece.rect;
        if (rect.size.width < 0.5 || CGRectIsNull(rect) || CGRectIsInfinite(rect)) continue;
        [rects addObject:[NSValue valueWithCGRect:rect]];
    }
    return rects;
}

- (void)drawIn:(UIResponder<UITextInput> *)input {
    USDPrefs prefs = USDCurrentPrefs();
    UITextRange *range = [self markedRangeFor:input];
    if (prefs.style == USDStyleSelection) {
        input.selectedTextRange = range ?: _originalRange;
        return;
    }
    if (!range) {
        [self clearOverlay];
        return;
    }

    UIView *view = [self viewOf:input];
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (NSValue *value in [self rectsOf:range in:input]) {
        CGRect rect = value.CGRectValue;
        if (prefs.style == USDStyleStrike) {
            [path appendPath:[UIBezierPath bezierPathWithRect:
                CGRectMake(rect.origin.x, CGRectGetMidY(rect), rect.size.width, 1.5)]];
        } else {
            [path appendPath:[UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:4]];
        }
    }
    if (!view || path.empty) {
        // This field will not say where its text is. Use the system selection.
        [self clearOverlay];
        input.selectedTextRange = range;
        return;
    }
    if (!_overlay) {
        _overlay = [CAShapeLayer layer];
        _overlay.zPosition = 1000;
    }
    if (_overlay.superlayer != view.layer) [view.layer addSublayer:_overlay];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    UIColor *color = [USDAccentColor(prefs) resolvedColorWithTraitCollection:view.traitCollection];
    _overlay.fillColor = [color colorWithAlphaComponent:prefs.style == USDStyleStrike ? 0.9 : 0.28].CGColor;
    _overlay.path = path.CGPath;
    [CATransaction commit];
}

- (void)clearOverlay {
    [_overlay removeFromSuperlayer];
    _overlay = nil;
}

- (void)commit:(USDMessage)m input:(UIResponder<UITextInput> *)input {
    [self clearOverlay];
    BOOL secure = [input respondsToSelector:@selector(isSecureTextEntry)] && input.isSecureTextEntry;
    USDPrefs prefs = USDCurrentPrefs();
    prefs.effect = USDPickEffect(prefs.effect);
    if (m.count) USDPlayRemoved(prefs, prefs.effect);
    if (_text) {
        UITextRange *range = [self markedRangeFor:input];
        if (range) {
            // Passwords are never kept or counted.
            if (!secure) {
                USDRemoval *removal = [USDRemoval new];
                removal.text = [_text substringFromIndex:_text.length - _markedLength];
                removal.input = input;
                [_history addObject:removal];
                if (_history.count > kHistory) [_history removeObjectAtIndex:0];
                [self report:m.session letters:_markedCount words:wordCount(removal.text)];
            }
            [self crumble:range in:input prefs:prefs];
            [self remove:range from:input];
        } else if (_originalRange) {
            input.selectedTextRange = _originalRange;
        }
    } else {
        // An older removal must not come back in place of this one, which was never seen.
        [_history removeAllObjects];
        NSInteger count = MIN((NSInteger)m.count, kBlindMax);
        for (NSInteger i = 0; i < count; i++) [input deleteBackward];
        if (!secure) [self report:m.session letters:count words:0];
    }
    [self reset];
}

- (void)report:(uint16_t)session letters:(NSUInteger)letters words:(NSUInteger)words {
    if (!letters) return;
    notify_set_state(_statToken, USDPackStat(session, letters, words));
    notify_post(USD_NOTE_STAT);
}

// The visible parts of a range, in window coordinates.
- (NSArray<NSValue *> *)shownRectsOf:(UITextRange *)range in:(UIResponder<UITextInput> *)input {
    UIView *view = [self viewOf:input];
    // A text view scrolls inside its own frame; only the part that shows counts.
    UIView *frame = [input isKindOfClass:UIView.class] ? (UIView *)input : view;
    CGRect visible = [frame convertRect:frame.bounds toView:nil];
    NSMutableArray *rects = [NSMutableArray new];
    for (NSValue *value in [self rectsOf:range in:input]) {
        CGRect rect = CGRectIntersection([view convertRect:value.CGRectValue toView:nil], visible);
        if (!CGRectIsEmpty(rect)) [rects addObject:[NSValue valueWithCGRect:rect]];
    }
    return rects;
}

- (void)crumble:(UITextRange *)range in:(UIResponder<UITextInput> *)input prefs:(USDPrefs)prefs {
    UIWindow *window = [self viewOf:input].window;
    if (!prefs.crumble || !window) return;
    // Backspace sits a little below the middle of the keyboard, at its right edge.
    CGPoint target = CGPointMake(CGRectGetMaxX(window.bounds) - 26, CGRectGetMaxY(window.bounds) - 130);
    CGRect keyboard = [self keyboardIn:window];
    if (!CGRectIsEmpty(keyboard)) {
        target = CGPointMake(CGRectGetMaxX(keyboard) - 26, CGRectGetMinY(keyboard) + keyboard.size.height * 0.54);
    }
    // A single letter is not worth a combo.
    NSUInteger combo = prefs.combo && _markedCount > 1 ? USDComboHit() : 1;
    USDPlayRemoval(window, [self shownRectsOf:range in:input], prefs.effect, USDAccentColor(prefs), target, combo);
}

- (CGRect)keyboardIn:(UIWindow *)window {
    if (CGRectIsEmpty(_keyboardFrame)) return CGRectZero;
    return [window convertRect:_keyboardFrame fromCoordinateSpace:window.screen.coordinateSpace];
}

// iOS's smart delete also takes the space beside a whole word, which was never marked.
- (void)remove:(UITextRange *)range from:(UIResponder<UITextInput> *)input {
    UITextPosition *start = input.beginningOfDocument;
    NSInteger want = [input offsetFromPosition:start toPosition:range.start];
    unichar before = _markedLength < _text.length ? [_text characterAtIndex:_text.length - _markedLength - 1] : 0;
    input.selectedTextRange = range;
    [input deleteBackward];
    UITextPosition *cursor = input.selectedTextRange.start;
    if (before != ' ' || !cursor) return;
    if ([input offsetFromPosition:input.beginningOfDocument toPosition:cursor] == want - 1) [input insertText:@" "];
}

- (void)abandon {
    if (!_active) return;
    [self clearOverlay];
    UIResponder<UITextInput> *input = _input;
    if (input && _text && _originalRange && _markedLength) input.selectedTextRange = _originalRange;
    [self reset];
}

- (void)reset {
    _active = NO;
    _input = nil;
    _originalRange = nil;
    _anchor = nil;
    _text = nil;
    _markedLength = _markedCount = _heard = 0;
}

- (void)restoreLastDeletion {
    UIResponder<UITextInput> *input = USDFocusedInput();
    USDRemoval *last = _history.lastObject;
    if (last && last.input == input) [self restore:last to:input];
}

- (BOOL)isSecure:(UIResponder<UITextInput> *)input {
    return [input respondsToSelector:@selector(isSecureTextEntry)] && input.isSecureTextEntry;
}

- (void)restore:(USDRemoval *)removal to:(UIResponder<UITextInput> *)input {
    if (!input || [self isSecure:input]) return;
    [_history removeObjectIdenticalTo:removal];
    USDComboReset();
    [input insertText:removal.text];
    USDPrefs prefs = USDCurrentPrefs();
    if (prefs.sounds) USDPlay(USDSoundRestore, prefs.pack);
    UITextPosition *end = input.selectedTextRange.start;
    UITextPosition *from = end ? [input positionFromPosition:end offset:-(NSInteger)removal.text.length] : nil;
    UITextRange *range = from ? [input textRangeFromPosition:from toPosition:end] : nil;
    if (range && prefs.crumble) USDPlayRestore([self viewOf:input].window, [self shownRectsOf:range in:input], USDAccentColor(prefs));
}

// Unlike a swipe up, a choice from the drawer may go into another field of the same app.
- (void)showDrawer {
    [_drawer close];
    [self abandon];
    UIResponder<UITextInput> *input = USDFocusedInput();
    UIWindow *window = [self viewOf:input].window;
    if (!window || [self isSecure:input]) return;
    NSArray<USDRemoval *> *shown = _history.reverseObjectEnumerator.allObjects;
    CGRect keyboard = [self keyboardIn:window];
    CGFloat height = window.bounds.size.height;
    CGFloat bottom = CGRectIsEmpty(keyboard) || CGRectGetMinY(keyboard) < height * 0.25 ? height * 0.6 : MIN(height, CGRectGetMinY(keyboard));
    __weak typeof(self) weakSelf = self;
    _drawer = [USDDrawer showIn:window texts:[shown valueForKey:@"text"] bottom:bottom accent:USDAccentColor(USDCurrentPrefs()) pick:^(NSUInteger row) {
        [weakSelf restore:shown[row] to:USDFocusedInput()];
    }];
}

@end
