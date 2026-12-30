#import "Scrubber.h"
#import "RulerView.h"
#import "TextEngine.h"
#import <UIKit/UIGestureRecognizerSubclass.h>
#import <AudioToolbox/AudioToolbox.h>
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

static const CGFloat kStartDistance = 8;        // travel before a press becomes a drag
static const NSTimeInterval kHoldDelay = 0.18;  // still for this long: normal key repeat
static const CGFloat kSnapVelocity = 650;       // pt/s above which whole words are taken
static const CGFloat kCancelHeight = 70;        // lift the finger this far to cancel
static const CGFloat kSentenceDepth = 36;       // slide the finger this far down for whole sentences
static const SystemSoundID kTickSound = 1157, kRemoveSound = 1155; // picker tick, delete key
static const CGFloat kEdge = 14;                // auto-run zone at each end of the ruler

#pragma mark - Gesture

@interface USDDragRecognizer : UIGestureRecognizer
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
    if (_touch) {
        for (UITouch *touch in touches) [self ignoreTouch:touch forEvent:event];
        return;
    }
    _touch = touches.anyObject;
    _startPoint = [_touch locationInView:self.view];
    _lastX = _startPoint.x;
    _lastTime = _touch.timestamp;
    _speed = 0;
    __weak typeof(self) weakSelf = self;
    // Failing hands the delayed touch to the keyboard, which then repeats as usual.
    _holdTimer = [NSTimer timerWithTimeInterval:kHoldDelay repeats:NO block:^(NSTimer *timer) {
        if (weakSelf.state == UIGestureRecognizerStatePossible) weakSelf.state = UIGestureRecognizerStateFailed;
    }];
    [NSRunLoop.mainRunLoop addTimer:_holdTimer forMode:NSRunLoopCommonModes];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (![touches containsObject:_touch]) return;
    CGPoint p = [_touch locationInView:self.view];
    NSTimeInterval dt = _touch.timestamp - _lastTime;
    if (dt > 0) _speed = _speed * 0.6 + (fabs(p.x - _lastX) / dt) * 0.4;
    _lastX = p.x;
    _lastTime = _touch.timestamp;

    if (self.state == UIGestureRecognizerStatePossible) {
        CGFloat dx = p.x - _startPoint.x, dy = p.y - _startPoint.y;
        if (hypot(dx, dy) < kStartDistance) return;
        [_holdTimer invalidate];
        _upward = self.allowsUpward && dy < 0 && fabs(dy) > fabs(dx) * 1.5;
        BOOL leftward = dx < 0 && fabs(dx) >= fabs(dy);
        self.state = (_upward || leftward) ? UIGestureRecognizerStateBegan : UIGestureRecognizerStateFailed;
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
    USDDragRecognizer *_drag;
    USDRulerView *_ruler;
    USDPrefs _prefs;
    CGRect _keyFrame;

    uint16_t _session;
    CGFloat _travel; // finger travel, in points
    CGFloat _run;    // characters added by holding at an edge
    USDAck _ack;
    BOOL _haveAck, _local;
    USDSnap _snap;
    CFTimeInterval _lastSound;
    NSUInteger _lastCount;

    CADisplayLink *_link;
    UISelectionFeedbackGenerator *_tick;
    UIImpactFeedbackGenerator *_thud;
    int _scrubToken, _ackToken;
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

    _drag = [[USDDragRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    _drag.delegate = self;
    // UIKit holds the key press back until we know whether this is a tap or a drag.
    _drag.delaysTouchesBegan = YES;
    _drag.cancelsTouchesInView = YES;
    [layout addGestureRecognizer:_drag];
    return self;
}

- (void)dealloc {
    [_link invalidate];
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
    _drag.allowsUpward = _prefs.undo;
    return !CGRectIsEmpty(_keyFrame);
}

- (void)dragged:(USDDragRecognizer *)drag {
    switch (drag.state) {
        case UIGestureRecognizerStateBegan:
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
                [_thud impactOccurred];
                [self send:USDPhaseUndo];
                return;
            }
            [self showRuler];
            [self update];
            break;
        case UIGestureRecognizerStateChanged:
            if (_ruler) [self update];
            break;
        case UIGestureRecognizerStateEnded:
            if (_ruler) [self finish:_ruler.cancelling || [self count] == 0 ? USDPhaseCancel : USDPhaseCommit];
            break;
        case UIGestureRecognizerStateCancelled:
            if (_ruler) [self finish:USDPhaseCancel];
            break;
        default:
            break;
    }
}

- (void)showRuler {
    UIView *layout = _layout;
    CGFloat margin = MAX(3, CGRectGetWidth(layout.bounds) - CGRectGetMaxX(_keyFrame));
    if (margin > 40) margin = 3;
    CGRect frame = CGRectMake(margin, _keyFrame.origin.y, CGRectGetMaxX(_keyFrame) - margin, _keyFrame.size.height);
    _ruler = [[USDRulerView alloc] initWithFrame:frame thumbSize:_keyFrame.size color:USDAccentColor(_prefs)];
    _ruler.thumbX = frame.size.width;
    _ruler.alpha = 0;
    [layout addSubview:_ruler];
    [UIView animateWithDuration:0.12 animations:^{ self->_ruler.alpha = 1; }];

    _travel = _run = 0;
    _lastCount = 0;
    _haveAck = NO;
    _snap = USDSnapNone;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (NSUInteger)count {
    CGFloat value = _travel / _prefs.sensitivity + _run;
    return (NSUInteger)MIN(4000, MAX(0, floor(value)));
}

- (void)update {
    CGPoint p = [_drag locationInView:_layout];
    _travel = MAX(0, _drag.startPoint.x - kStartDistance - p.x);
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
        CFTimeInterval now = CACurrentMediaTime();
        if (_prefs.sounds && now - _lastSound > 0.045) { // faster than this is just noise
            _lastSound = now;
            AudioServicesPlaySystemSound(kTickSound);
        }
    }
    _lastCount = count;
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
    if (phase == USDPhaseCommit) {
        [_thud impactOccurred];
        if (_prefs.sounds) AudioServicesPlaySystemSound(kRemoveSound);
    }
    USDRulerView *ruler = _ruler;
    _ruler = nil;
    [UIView animateWithDuration:0.16 animations:^{ ruler.alpha = 0; }
                     completion:^(BOOL done) { [ruler removeFromSuperview]; }];
}

@end
