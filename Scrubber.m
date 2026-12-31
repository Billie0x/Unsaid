#import "Scrubber.h"
#import "RulerView.h"
#import "TextEngine.h"
#import <UIKit/UIGestureRecognizerSubclass.h>
#import <objc/runtime.h>

// Private UIKit, present in the iOS 15, 16, 17, 18 and 26 header dumps.
@interface UIKBTree : NSObject
- (NSString *)name;
- (NSString *)representedString;
- (CGRect)frame;
- (CGRect)paddedFrame;
@end

@interface UIView (UnsaidKeyboardLayout)
- (UIKBTree *)keyHitTest:(CGPoint)point;
@end

static const NSTimeInterval kHoldDelay = 0.18;  // still for this long: normal key repeat
static const CGFloat kSnapVelocity = 650;       // pt/s above which whole words are taken
static const CGFloat kCancelHeight = 70;        // lift the finger this far to cancel
static const CGFloat kSentenceDepth = 36;       // slide the finger this far down for whole sentences
static const NSTimeInterval kDrawerDelay = 0.35; // hold this long after swiping up for the Trash Drawer
static const CGFloat kEdge = 14;                // auto-run zone at each end of the ruler

#pragma mark - Gesture

// Two of these watch backspace. The first holds the key press back for a moment, so
// a quick slide never types a delete. If it gives up, the key works as usual and the
// second one still turns the same touch into a drag when the finger slides left.
@interface USDDragRecognizer : UIGestureRecognizer
@property (nonatomic, weak) USDDragRecognizer *first; // set on the second one
@property (nonatomic, readonly) BOOL gaveUp;
@property (nonatomic) CGPoint startPoint;
@property (nonatomic) BOOL upward;
@property (nonatomic) BOOL allowsUpward;
@property (nonatomic) CGFloat speed;
@end

@implementation USDDragRecognizer {
    UITouch *_touch;
    NSTimer *_holdTimer;
    CGFloat _lastX;
    NSTimeInterval _lastTime;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    // A touch that ended without a reset must not block the next one.
    if (_touch.phase == UITouchPhaseEnded || _touch.phase == UITouchPhaseCancelled) _touch = nil;
    if (_touch) {
        for (UITouch *touch in touches) [self ignoreTouch:touch forEvent:event];
        return;
    }
    _touch = touches.anyObject;
    _startPoint = [_touch locationInView:self.view];
    _lastX = _startPoint.x;
    _lastTime = _touch.timestamp;
    _speed = 0;
    _gaveUp = NO;
    if (self.first) return;
    __weak typeof(self) weakSelf = self;
    // Failing hands the delayed touch to the keyboard, which then repeats as usual.
    _holdTimer = [NSTimer timerWithTimeInterval:kHoldDelay repeats:NO block:^(NSTimer *timer) {
        if (weakSelf.state == UIGestureRecognizerStatePossible) [weakSelf giveUp];
    }];
    [NSRunLoop.mainRunLoop addTimer:_holdTimer forMode:NSRunLoopCommonModes];
}

- (void)giveUp {
    _gaveUp = YES;
    self.state = UIGestureRecognizerStateFailed;
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (![touches containsObject:_touch]) return;
    CGPoint p = [_touch locationInView:self.view];
    NSTimeInterval dt = _touch.timestamp - _lastTime;
    if (dt > 0) _speed = _speed * 0.6 + (fabs(p.x - _lastX) / dt) * 0.4;
    _lastX = p.x;
    _lastTime = _touch.timestamp;

    if (self.state == UIGestureRecognizerStatePossible) {
        USDDragRecognizer *first = self.first;
        if (first && !first.gaveUp) return;
        USDDragStart start = USDDragDecision(p.x - _startPoint.x, p.y - _startPoint.y, first != nil, self.allowsUpward);
        if (start == USDDragWait) return;
        [_holdTimer invalidate];
        _upward = start == USDDragUp;
        if (start == USDDragGiveUp) [self giveUp];
        else self.state = UIGestureRecognizerStateBegan;
    } else {
        self.state = UIGestureRecognizerStateChanged;
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (![touches containsObject:_touch]) return;
    self.state = self.state == UIGestureRecognizerStatePossible ? UIGestureRecognizerStateFailed
                                                              : UIGestureRecognizerStateEnded;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (![touches containsObject:_touch]) return;
    self.state = self.state == UIGestureRecognizerStatePossible ? UIGestureRecognizerStateFailed
                                                              : UIGestureRecognizerStateCancelled;
}

- (void)reset {
    [super reset];
    [_holdTimer invalidate];
    _holdTimer = nil;
    _touch = nil;
}
@end

#pragma mark - Controller

@implementation USDScrubber {
    __weak UIView *_layout;
    USDDragRecognizer *_drag, *_first; // _drag is the one in use
    USDRulerView *_ruler;
    USDPrefs _prefs;
    CGRect _keyFrame;

    uint16_t _session;
    CGFloat _travel; // finger travel, in points
    CGFloat _run;    // characters added by holding at an edge
    USDAck _ack;
    BOOL _haveAck, _local, _slipped;
    USDSnap _snap;
    NSUInteger _most; // highest count of this drag
    NSUInteger _lastCount;

    CADisplayLink *_link;
    UISelectionFeedbackGenerator *_tick;
    UIImpactFeedbackGenerator *_thud;
    int _scrubToken, _ackToken;
    NSTimer *_drawerTimer; // runs while a finger that swiped up is still down
}

+ (void)attachToLayout:(UIView *)layout {
    static char key;
    if (objc_getAssociatedObject(layout, &key)) return;
    USDScrubber *scrubber = [[self alloc] initWithLayout:layout];
    objc_setAssociatedObject(layout, &key, scrubber, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (instancetype)initWithLayout:(UIView *)layout {
    if (!(self = [super init])) return nil;
    _layout = layout;
    _session = (uint16_t)arc4random();
    _scrubToken = _ackToken = NOTIFY_TOKEN_INVALID;
    notify_register_check(USD_NOTE_SCRUB, &_scrubToken);
    __weak typeof(self) weakSelf = self;
    notify_register_dispatch(USD_NOTE_ACK, &_ackToken, dispatch_get_main_queue(), ^(int token) {
        uint64_t state = 0;
        USDAck ack;
        if (notify_get_state(token, &state) == NOTIFY_STATUS_OK && USDUnpackAck(state, &ack)) [weakSelf gotAck:ack];
    });

    _first = [[USDDragRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    USDDragRecognizer *second = [[USDDragRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    second.first = _first;
    // UIKit holds the key press back until the first one knows whether this is a drag.
    _first.delaysTouchesBegan = YES;
    second.delaysTouchesEnded = NO;
    for (USDDragRecognizer *drag in @[_first, second]) {
        drag.delegate = self;
        drag.cancelsTouchesInView = YES; // also stops a running key repeat
        [layout addGestureRecognizer:drag];
    }
    return self;
}

- (void)dealloc {
    [_link invalidate];
    [_drawerTimer invalidate];
    if (_scrubToken != NOTIFY_TOKEN_INVALID) notify_cancel(_scrubToken);
    if (_ackToken != NOTIFY_TOKEN_INVALID) notify_cancel(_ackToken);
}

- (UIKBTree *)deleteKeyAt:(CGPoint)point {
    UIView *layout = _layout;
    if (![layout respondsToSelector:@selector(keyHitTest:)]) return nil;
    UIKBTree *key = [layout keyHitTest:point];
    if (![key respondsToSelector:@selector(frame)]) return nil;
    NSString *title = [key respondsToSelector:@selector(representedString)] ? key.representedString : nil;
    NSString *name = [key respondsToSelector:@selector(name)] ? key.name : nil;
    BOOL match = ([title isKindOfClass:NSString.class] && [title caseInsensitiveCompare:@"Delete"] == NSOrderedSame) ||
                 ([name isKindOfClass:NSString.class] && [name hasPrefix:@"Delete-Key"]);
    return match ? key : nil;
}

// Touches on every other key never reach the recogniser, so typing is not delayed.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    if (_ruler) return NO;
    _prefs = USDCurrentPrefs();
    if (!_prefs.enabled) return NO;
    UIKBTree *key = [self deleteKeyAt:[touch locationInView:_layout]];
    if (!key) return NO;
    _keyFrame = [key respondsToSelector:@selector(paddedFrame)] ? key.paddedFrame : key.frame;
    if (CGRectIsEmpty(_keyFrame)) _keyFrame = key.frame;
    _first.allowsUpward = _prefs.undo || _prefs.drawer;
    return !CGRectIsEmpty(_keyFrame);
}

- (void)dragged:(USDDragRecognizer *)drag {
    switch (drag.state) {
        case UIGestureRecognizerStateBegan:
            _drag = drag;
            _session++;
            _tick = nil;
            _thud = nil;
            if (_prefs.haptics) {
                _tick = [UISelectionFeedbackGenerator new];
                _thud = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
                [_tick prepare];
            }
            _local = [USDTextEngine.shared canHandleLocally];
            if (drag.upward) {
                [self swipedUp];
                return;
            }
            [self showRuler];
            [self update];
            break;
        case UIGestureRecognizerStateChanged:
            if (_ruler) [self update];
            break;
        case UIGestureRecognizerStateEnded:
            if (drag.upward) {
                // Lifted before the drawer opened: a plain swipe up.
                if (_drawerTimer.valid) [self restoreLast];
                break;
            }
            if (!_ruler) break;
            // A tap that slipped a little is still a tap: delete one character.
            _slipped = _most == 0 && !_ruler.cancelling && !drag.first;
            if (_slipped) _snap = USDSnapNone;
            [self finish:_ruler.cancelling || ([self count] == 0 && !_slipped) ? USDPhaseCancel : USDPhaseCommit];
            break;
        case UIGestureRecognizerStateCancelled:
            [_drawerTimer invalidate];
            if (_ruler) [self finish:USDPhaseCancel];
            break;
        default:
            break;
    }
}

- (void)swipedUp {
    [_drawerTimer invalidate];
    _travel = _run = 0;
    _snap = USDSnapNone;
    if (!_prefs.drawer) {
        [self restoreLast];
        return;
    }
    __weak typeof(self) weakSelf = self;
    _drawerTimer = [NSTimer timerWithTimeInterval:kDrawerDelay repeats:NO block:^(NSTimer *timer) {
        USDScrubber *scrubber = weakSelf;
        if (!scrubber) return;
        [scrubber->_thud impactOccurred];
        [scrubber send:USDPhaseDrawer];
    }];
    [NSRunLoop.mainRunLoop addTimer:_drawerTimer forMode:NSRunLoopCommonModes];
}

- (void)restoreLast {
    [_drawerTimer invalidate];
    if (!_prefs.undo) return;
    [_thud impactOccurred];
    [self send:USDPhaseUndo];
}

- (void)showRuler {
    UIView *layout = _layout;
    CGFloat margin = MAX(3, CGRectGetWidth(layout.bounds) - CGRectGetMaxX(_keyFrame));
    if (margin > 40) margin = 3;
    CGRect frame = CGRectMake(margin, _keyFrame.origin.y, CGRectGetMaxX(_keyFrame) - margin, _keyFrame.size.height);
    _ruler = [[USDRulerView alloc] initWithFrame:frame thumbSize:_keyFrame.size prefs:_prefs];
    _ruler.thumbX = frame.size.width;
    [layout addSubview:_ruler];
    [_ruler appear];

    _travel = _run = 0;
    _lastCount = _most = 0;
    _slipped = NO;
    _haveAck = NO;
    _snap = USDSnapNone;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (NSUInteger)count {
    if (_slipped) return 1;
    CGFloat value = _travel / _prefs.sensitivity + _run;
    return (NSUInteger)MIN(4000, MAX(0, floor(value)));
}

- (void)update {
    CGPoint p = [_drag locationInView:_layout];
    _travel = MAX(0, _drag.startPoint.x - (_drag.first ? kLateStartDistance : kStartDistance) - p.x);
    _ruler.thumbX = _ruler.bounds.size.width - _keyFrame.size.width / 2 - _travel;
    _ruler.cancelling = _drag.startPoint.y - p.y > kCancelHeight;
    // Fast drags take whole words; slowing down goes back to single characters.
    BOOL sentences = _prefs.sentences && p.y - _drag.startPoint.y > kSentenceDepth;
    if (sentences != _ruler.sentences) [_thud impactOccurred];
    _ruler.sentences = sentences;
    if (sentences) _snap = USDSnapSentence;
    else if (_drag.speed > kSnapVelocity) _snap = _prefs.wordSnap ? USDSnapWord : USDSnapNone;
    else if (_snap == USDSnapSentence || _drag.speed < kSnapVelocity * 0.4) _snap = USDSnapNone;
    [self publish];
}

- (void)publish {
    NSUInteger count = [self count];
    if (count != _lastCount && !(_haveAck && _ack.atStart && count > _lastCount)) {
        [_tick selectionChanged]; // nil when haptics are off
    }
    _lastCount = count;
    _most = MAX(_most, count);
    [self send:USDPhaseMove];
}

// Holding at the left end keeps going through long text; the right end gives it back.
- (void)step:(CADisplayLink *)link {
    if (!_ruler || _ruler.cancelling) return;
    CGFloat half = _keyFrame.size.width / 2, width = _ruler.bounds.size.width;
    CGFloat dt = MIN(0.05, link.targetTimestamp - link.timestamp), before = _run;
    if (_ruler.thumbX <= half + kEdge && !(_haveAck && _ack.atStart)) _run += dt * (18 + _run * 0.6);
    else if (_ruler.thumbX >= width - half - kEdge && _run > 0) _run = MAX(0, _run - dt * (18 + _run * 0.6));
    if (floor(before) != floor(_run)) [self publish];
}

- (void)gotAck:(USDAck)ack {
    if (!_ruler || ack.session != _session) return;
    if (ack.atStart && !(_haveAck && _ack.atStart)) [_thud impactOccurred];
    _ack = ack;
    _haveAck = YES;
    [_ruler showCount:ack.count];
}

- (void)send:(USDPhase)phase {
    // Lifting the finger to cancel clears the marks straight away.
    uint16_t count = _ruler.cancelling ? 0 : (uint16_t)[self count];
    USDMessage message = {_session, phase, _ruler.cancelling ? USDSnapNone : _snap, count};
    if (_local) {
        [USDTextEngine.shared handle:message];
    } else {
        notify_set_state(_scrubToken, USDPackMessage(message));
        notify_post(USD_NOTE_SCRUB);
    }
}

- (void)finish:(USDPhase)phase {
    [_link invalidate];
    _link = nil;
    [self send:phase];
    if (phase == USDPhaseCommit) [_thud impactOccurred];
    USDRulerView *ruler = _ruler;
    _ruler = nil;
    [ruler leave];
}

@end
