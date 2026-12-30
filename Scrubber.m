#import "Scrubber.h"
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

static const CGFloat kStartDistance = 8;        // travel before a press becomes a drag
static const NSTimeInterval kHoldDelay = 0.18;  // still for this long: normal key repeat
static const CGFloat kSnapVelocity = 650;       // pt/s above which whole words are taken
static const CGFloat kCancelHeight = 70;        // lift the finger this far to cancel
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

#pragma mark - Ruler

@interface USDRulerView : UIView
@property (nonatomic) CGFloat thumbX; // centre of the thumb
@property (nonatomic) BOOL cancelling;
- (instancetype)initWithFrame:(CGRect)frame thumbSize:(CGSize)size color:(UIColor *)color;
- (void)showCount:(NSUInteger)count;
@end

@implementation USDRulerView {
    UIColor *_color;
    UIView *_track, *_fill, *_thumb;
    CAShapeLayer *_ticks, *_fillTicks;
    UIImageView *_icon;
    UILabel *_label;
}

- (instancetype)initWithFrame:(CGRect)frame thumbSize:(CGSize)size color:(UIColor *)color {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    _color = color;

    _track = [[UIView alloc] initWithFrame:self.bounds];
    _track.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0.26 alpha:1]
                                                                : [UIColor colorWithWhite:0.97 alpha:1];
    }];
    _track.layer.cornerRadius = 8;
    _track.layer.cornerCurve = kCACornerCurveContinuous;
    _track.clipsToBounds = YES;
    [self addSubview:_track];

    _ticks = [self ticksWithColor:[UIColor colorWithWhite:0.55 alpha:1]];
    [_track.layer addSublayer:_ticks];

    _fill = [UIView new];
    _fill.backgroundColor = [color colorWithAlphaComponent:0.22];
    _fill.clipsToBounds = YES;
    [_track addSubview:_fill];
    _fillTicks = [self ticksWithColor:[color colorWithAlphaComponent:0.8]];
    [_fill.layer addSublayer:_fillTicks];

    _label = [UILabel new];
    _label.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
    _label.textColor = color;
    [_track addSubview:_label];

    _thumb = [[UIView alloc] initWithFrame:CGRectMake(0, 0, size.width, size.height)];
    _thumb.backgroundColor = color;
    _thumb.layer.cornerRadius = 8;
    _thumb.layer.cornerCurve = kCACornerCurveContinuous;
    _thumb.layer.shadowOpacity = 0.2;
    _thumb.layer.shadowRadius = 3;
    _thumb.layer.shadowOffset = CGSizeMake(0, 1);
    [self addSubview:_thumb];
    _icon = [[UIImageView alloc] initWithFrame:_thumb.bounds];
    _icon.contentMode = UIViewContentModeCenter;
    _icon.tintColor = UIColor.whiteColor;
    [_thumb addSubview:_icon];
    [self updateIcon];
    return self;
}

- (CAShapeLayer *)ticksWithColor:(UIColor *)color {
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat mid = self.bounds.size.height / 2;
    NSInteger i = 0;
    for (CGFloat x = self.bounds.size.width - 20; x > 12; x -= 11, i++) {
        CGFloat half = i % 5 == 0 ? 6 : 3;
        [path moveToPoint:CGPointMake(x, mid - half)];
        [path addLineToPoint:CGPointMake(x, mid + half)];
    }
    CAShapeLayer *layer = [CAShapeLayer layer];
    layer.path = path.CGPath;
    layer.strokeColor = color.CGColor;
    layer.lineWidth = 1;
    return layer;
}

- (void)updateIcon {
    UIImageSymbolConfiguration *config =
        [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightRegular];
    _icon.image = [UIImage systemImageNamed:_cancelling ? @"arrow.uturn.backward" : @"delete.left"
                          withConfiguration:config];
}

- (void)setCancelling:(BOOL)cancelling {
    if (_cancelling == cancelling) return;
    _cancelling = cancelling;
    [self updateIcon];
    [UIView animateWithDuration:0.15 animations:^{
        self->_thumb.backgroundColor = cancelling ? UIColor.systemGrayColor : self->_color;
        self->_fill.alpha = cancelling ? 0.25 : 1;
    }];
}

- (void)setThumbX:(CGFloat)x {
    CGFloat half = _thumb.bounds.size.width / 2, width = self.bounds.size.width, height = self.bounds.size.height;
    _thumbX = MIN(width - half, MAX(half, x));
    _thumb.center = CGPointMake(_thumbX, height / 2);
    _fill.frame = CGRectMake(_thumbX, 0, width - _thumbX, height);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fillTicks.position = CGPointMake(-_thumbX, 0); // keep both sets of ticks aligned
    [CATransaction commit];
    [self placeLabel];
}

- (void)showCount:(NSUInteger)count {
    _label.text = count ? [NSString stringWithFormat:@"−%lu", (unsigned long)count] : nil;
    [_label sizeToFit];
    [self placeLabel];
}

- (void)placeLabel {
    // Keep the number on whichever side of the thumb has more room.
    CGFloat half = _thumb.bounds.size.width / 2, w = _label.bounds.size.width;
    BOOL left = _thumbX > self.bounds.size.width / 2;
    _label.center = CGPointMake(left ? _thumbX - half - 10 - w / 2 : _thumbX + half + 10 + w / 2,
                                self.bounds.size.height / 2);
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
    BOOL _haveAck, _snap, _local;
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
    _snap = NO;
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
    if (_drag.speed > kSnapVelocity) _snap = _prefs.wordSnap;
    else if (_drag.speed < kSnapVelocity * 0.4) _snap = NO;
    [self publish];
}

- (void)publish {
    NSUInteger count = [self count];
    if (_prefs.haptics && count != _lastCount && !(_haveAck && _ack.atStart && count > _lastCount)) {
        [_tick selectionChanged];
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
    USDMessage message = {_session, phase, _snap && !_ruler.cancelling, count};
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
    [UIView animateWithDuration:0.16 animations:^{ ruler.alpha = 0; }
                     completion:^(BOOL done) { [ruler removeFromSuperview]; }];
}

@end
