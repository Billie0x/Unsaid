#import "TextEngine.h"
#import "Boss.h"
#import "Crumble.h"
#import "Drawer.h"
#import "RulerView.h"
#import "Sounds.h"
#import <objc/runtime.h>

static const NSInteger kWindow = 4000;  // most characters one scrub can reach
static const NSInteger kBlindMax = 500; // cap where the text cannot be read
static const NSUInteger kHistory = 10;  // removals that can be brought back
static const NSUInteger kWatchMax = 20000; // longer texts are not watched for normal deletes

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

static NSUInteger letterCount(NSString *text) {
    __block NSUInteger count = 0;
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                             options:NSStringEnumerationByComposedCharacterSequences | NSStringEnumerationSubstringNotRequired
                          usingBlock:^(NSString *s, NSRange range, NSRange enclosing, BOOL *stop) { count++; }];
    return count;
}

// The whole text of a field; nil for passwords and very long texts.
static NSString *fieldText(UIResponder<UITextInput> *field) {
    if ([field respondsToSelector:@selector(isSecureTextEntry)] && field.isSecureTextEntry) return nil;
    if ([field isKindOfClass:UITextView.class] && ((UITextView *)field).textStorage.length > kWatchMax) return nil;
    NSString *text = [(UITextView *)field text] ?: @"";
    return text.length > kWatchMax ? nil : [text copy];
}

// Everything before the cursor, however the field counts it.
static NSString *textBeforeCursor(UIResponder<UITextInput> *input) {
    UITextPosition *start = input.beginningOfDocument, *end = input.selectedTextRange.end;
    UITextRange *range = start && end ? [input textRangeFromPosition:start toPosition:end] : nil;
    return range ? [input textInRange:range] : nil;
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

    USDBoss *_boss;
    NSString *_whole;   // the whole field, only while Boss Fight is on
    NSUInteger _cursor; // where the slide started in it

    NSMutableArray<USDRemoval *> *_history; // newest last, gone when the app is left
    __weak USDDrawer *_drawer;
    BOOL _unseen; // the newest removal could not be read, so a swipe up has nothing to bring back

    // Normal deletes: the field being typed in and its text after the last change.
    __weak UIResponder<UITextInput> *_watched;
    NSString *_seen;
    USDRemoval *_run; // grows while backspace keeps deleting
    NSUInteger _runAt;
    BOOL _editing; // the change is ours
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
    _boss = [USDBoss new];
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
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(appCovered:)
                                               name:UIApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(appLeft:)
                                               name:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(appBack:)
                                               name:UIApplicationDidBecomeActiveNotification object:nil];
    for (NSNotificationName name in @[UITextViewTextDidBeginEditingNotification, UITextFieldTextDidBeginEditingNotification]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(editingBegan:) name:name object:nil];
    }
    for (NSNotificationName name in @[UITextViewTextDidChangeNotification, UITextFieldTextDidChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(textChanged:) name:name object:nil];
    }
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (Class type in @[UITextView.class, UITextField.class]) {
            [self followSetter:@selector(setText:) of:type];
            [self followSetter:@selector(setAttributedText:) of:type];
        }
    });
}

#pragma mark - Normal deletes

// An app that empties the field after sending has not deleted anything.
- (void)followSetter:(SEL)setter of:(Class)type {
    Method method = class_getInstanceMethod(type, setter);
    if (!method) return;
    void (*original)(id, SEL, id) = (void (*)(id, SEL, id))method_getImplementation(method);
    __weak typeof(self) weakSelf = self;
    IMP follow = imp_implementationWithBlock(^(UIResponder<UITextInput> *field, id text) {
        USDTextEngine *engine = NSThread.isMainThread ? weakSelf : nil;
        BOOL ours = engine && engine->_watched == field;
        if (ours) [engine compare:field]; // some apps restyle the text after every key
        original(field, setter, text);
        if (ours) [engine watch:field];
    });
    // Adds an override where the class only inherits the method.
    if (!class_addMethod(type, setter, follow, method_getTypeEncoding(method))) method_setImplementation(method, follow);
}

- (void)watch:(UIResponder<UITextInput> *)field {
    NSString *text = field ? fieldText(field) : nil;
    if (field != _watched || ![text isEqualToString:_seen]) _run = nil;
    _watched = field;
    _seen = text;
}

- (void)editingBegan:(NSNotification *)note {
    [self watch:note.object];
}

- (void)textChanged:(NSNotification *)note {
    UIResponder<UITextInput> *field = note.object;
    if (field == _watched) [self compare:field];
    else [self watch:field];
}

// Keeps what a normal delete took: the old text with one piece missing and nothing added.
- (void)compare:(UIResponder<UITextInput> *)field {
    if (field.markedTextRange) return; // still composing Chinese or Japanese
    NSString *old = _seen, *now = fieldText(field);
    if (old && now && [old isEqualToString:now]) return;
    _seen = now;
    USDPrefs prefs = USDCurrentPrefs();
    if (_editing || !old || !now || now.length >= old.length || !prefs.enabled || !(prefs.undo || prefs.drawer)) {
        _run = nil;
        return;
    }
    NSUInteger cut = old.length - now.length, at = NSNotFound;
    UITextPosition *cursor = field.selectedTextRange.start;
    NSInteger offset = cursor ? [field offsetFromPosition:field.beginningOfDocument toPosition:cursor] : -1;
    NSUInteger same = [old commonPrefixWithString:now options:NSLiteralSearch].length;
    for (NSNumber *guess in @[@(offset), @(same)]) {
        NSInteger place = guess.integerValue;
        if (place < 0 || place > (NSInteger)now.length || (NSUInteger)place > same) continue;
        if (![[old substringFromIndex:place + cut] isEqualToString:[now substringFromIndex:place]]) continue;
        at = place;
        break;
    }
    if (at == NSNotFound) {
        _run = nil;
        return;
    }
    NSString *piece = [old substringWithRange:NSMakeRange(at, cut)];
    if (_run && at + cut == _runAt) {
        _run.text = [piece stringByAppendingString:_run.text];
    } else {
        _run = [USDRemoval new];
        _run.text = piece;
        _run.input = field;
    }
    _runAt = at;
    // Fixing a single wrong letter would only push out what matters.
    if (letterCount(_run.text) > 1 && [_history indexOfObjectIdenticalTo:_run] == NSNotFound) [self keep:_run];
}

- (void)keep:(USDRemoval *)removal {
    [_history addObject:removal];
    if (_history.count > kHistory) [_history removeObjectAtIndex:0];
    _unseen = NO;
}

#pragma mark - Slides

- (void)keyboardChanged:(NSNotification *)note {
    NSNumber *local = note.userInfo[UIKeyboardIsLocalUserInfoKey];
    _keyboardIsOurs = local.boolValue; // unknown means no: never edit the wrong app
    _keyboardFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
}

- (void)keyboardGone:(NSNotification *)note {
    _keyboardIsOurs = NO;
    [_drawer close];
    [self abandon];
    [_boss leave:0];
}

- (void)appCovered:(NSNotification *)note {
    [self abandon];
    [_boss leave:0];
    [_drawer close]; // its text must not show in the app switcher
}

- (void)appLeft:(NSNotification *)note {
    [_history removeAllObjects];
    _run = nil;
    _seen = nil;
}

- (void)appBack:(NSNotification *)note {
    if (_watched) [self watch:_watched];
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
        if (USDCurrentPrefs().boss) [self meetBoss:input cursor:total];
    }
    return YES;
}

// Boss Fight needs the length of the whole message, not only the part before the cursor.
- (void)meetBoss:(UIResponder<UITextInput> *)input cursor:(NSUInteger)cursor {
    BOOL known = [input isKindOfClass:UITextView.class] || [input isKindOfClass:UITextField.class];
    NSString *whole = known ? fieldText(input) : nil;
    // Trust it only when it agrees with what stands before the cursor.
    if (cursor > whole.length || ![[whole substringToIndex:cursor] hasSuffix:_text]) return;
    _whole = whole;
    _cursor = cursor;
}

// What stays of the message; 0 when only spaces would be left.
- (NSUInteger)leftOfWhole {
    NSString *rest = [_whole stringByReplacingCharactersInRange:NSMakeRange(_cursor - _markedLength, _markedLength) withString:@""];
    return [rest stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length ? rest.length : 0;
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
            if (_whole) [_boss aimAt:self.leftOfWhole of:_whole.length field:input window:[self viewOf:input].window];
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
    _editing = YES;
    [self commitNow:m input:input];
    _editing = NO;
    _run = nil;
    if (_watched == input) [self watch:input];
}

- (void)commitNow:(USDMessage)m input:(UIResponder<UITextInput> *)input {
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
                [self keep:removal];
                [self report:m.session letters:_markedCount words:wordCount(removal.text)];
            }
            [self crumble:range in:input prefs:prefs];
            NSUInteger left = _whole ? self.leftOfWhole : 0;
            [self remove:range from:input];
            if (_whole && [_boss hit:left accent:USDAccentColor(prefs)] && prefs.sounds) USDPlay(USDSoundKO, prefs.pack);
        } else {
            if (_originalRange) input.selectedTextRange = _originalRange;
            [_boss leave:0.4];
        }
    } else {
        NSInteger count = MIN((NSInteger)m.count, kBlindMax);
        NSString *before = secure ? nil : textBeforeCursor(input);
        for (NSInteger i = 0; i < count; i++) [input deleteBackward];
        // This field counts its text in its own way. What is missing now is what went.
        NSString *after = before.length ? (textBeforeCursor(input) ?: @"") : nil;
        if (count) _unseen = YES;
        if (after && after.length < before.length && [before hasPrefix:after]) {
            USDRemoval *removal = [USDRemoval new];
            removal.text = [before substringFromIndex:after.length];
            removal.input = input;
            [self keep:removal];
        }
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
    [_boss leave:0.4];
    UIResponder<UITextInput> *input = _input;
    if (input && _text && _originalRange && _markedLength) input.selectedTextRange = _originalRange;
    [self reset];
}

- (void)reset {
    _active = NO;
    _input = nil;
    _originalRange = nil;
    _anchor = nil;
    _text = _whole = nil;
    _markedLength = _markedCount = _heard = 0;
}

- (void)restoreLastDeletion {
    UIResponder<UITextInput> *input = USDFocusedInput();
    USDRemoval *last = _history.lastObject;
    // An older removal must not come back in place of one that was never seen.
    if (last && !_unseen && last.input == input) [self restore:last to:input];
}

- (BOOL)isSecure:(UIResponder<UITextInput> *)input {
    return [input respondsToSelector:@selector(isSecureTextEntry)] && input.isSecureTextEntry;
}

- (void)restore:(USDRemoval *)removal to:(UIResponder<UITextInput> *)input {
    if (!input || [self isSecure:input]) return;
    [_history removeObjectIdenticalTo:removal];
    USDComboReset();
    _editing = YES;
    [input insertText:removal.text];
    _editing = NO;
    _run = nil;
    if (_watched == input) [self watch:input];
    USDPrefs prefs = USDCurrentPrefs();
    if (_boss.card && input == _watched) [_boss heal:_seen.length field:input];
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
