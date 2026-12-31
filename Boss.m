#import "Boss.h"
#import "Pet.h"

static const CFTimeInterval kFightTime = 30; // after this long without a hit it is a new fight
static const CGFloat kHigh = 54, kBar = 10;

// SPRITES BEGIN
static const char *const kFace[] = {
    ".k..........k.",
    "krk........krk",
    "krrkkkkkkkkrrk",
    ".kmmmmmmmmmmk.",
    "kmmmmmmmmmmmmk",
    "kmkkmmmmmmkkmk",
    "kmmkkmmmmkkmmk",
    "kmmwkmmmmkwmmk",
    "kmmmmmmmmmmmmk",
    "kmmwkwkwkwkmmk",
    "kmmkkkkkkkkmmk",
    ".kmmmmmmmmmmk.",
    "..kkkkkkkkkk..", NULL
};

static const char *const kHurt[] = {
    ".k..........k.",
    "krk........krk",
    "krrkkkkkkkkrrk",
    ".kmmmmmmmmmmk.",
    "kmmmmmmmmmmmmk",
    "kmkmkmmmmkmkmk",
    "kmmkmmmmmmkmmk",
    "kmkmkmmmmkmkmk",
    "kmmmmmmmmmmmmk",
    "kmmmkkkkkkmmmk",
    "kmmmkttttkmmmk",
    ".kmmmkkkkmmmk.",
    "..kkkkkkkkkk..", NULL
};
// SPRITES END

static UIFont *rounded(CGFloat size, UIFontWeight weight) {
    UIFont *font = [UIFont systemFontOfSize:size weight:weight];
    UIFontDescriptor *look = [font.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    return look ? [UIFont fontWithDescriptor:look size:size] : font;
}

@implementation USDBoss {
    UIView *_bar, *_health, *_wound;
    UIImageView *_face;
    UIImage *_calm, *_hurt;
    UILabel *_name, *_points;
    __weak id _field;
    NSUInteger _full, _now; // health at the start and after the last hit
    CFTimeInterval _last;
    NSUInteger _visit; // counts up, so an old timer cannot close a new fight
}

- (void)aimAt:(NSUInteger)left of:(NSUInteger)length field:(id)field window:(UIWindow *)window {
    if (!window) return;
    CFTimeInterval time = CACurrentMediaTime();
    BOOL same = _full && field == _field && time - _last < kFightTime;
    if (!same) {
        if (length < USDBossMinimum) {
            [self leave:0];
            return;
        }
        _full = length;
        _field = field;
    }
    _full = MAX(_full, length);
    _now = length;
    _last = time;
    _visit++;
    if (!_card || _card.window != window) [self enter:window];
    _face.image = _calm; // ready for the next hit
    _name.text = _full < 150 ? @"The Overthinker" : _full < 400 ? @"Wall of Text" : @"The Novel";
    [self showHealth:left wound:length];
}

- (void)enter:(UIWindow *)window {
    [_card removeFromSuperview];
    UIColor *red = [UIColor.systemRedColor resolvedColorWithTraitCollection:window.traitCollection];
    _calm = USDPixelImage(kFace, red);
    _hurt = USDPixelImage(kHurt, red);
    UIEdgeInsets safe = window.safeAreaInsets;
    CGFloat wide = MIN(360, window.bounds.size.width - safe.left - safe.right - 32);
    _card = [[UIView alloc] initWithFrame:CGRectMake((window.bounds.size.width - wide) / 2, safe.top + 4, wide, kHigh)];
    _card.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    _card.userInteractionEnabled = NO;
    _card.accessibilityIdentifier = @"unsaid.boss";
    _card.layer.zPosition = 10001;
    _card.layer.shadowOpacity = 0.3;
    _card.layer.shadowRadius = 14;
    _card.layer.shadowOffset = CGSizeMake(0, 5);

    UIView *back = [[UIView alloc] initWithFrame:_card.bounds];
    back.backgroundColor = [UIColor colorWithRed:0.09 green:0.07 blue:0.13 alpha:0.96];
    back.layer.cornerRadius = 20;
    back.layer.cornerCurve = kCACornerCurveContinuous;
    back.layer.borderWidth = 1;
    back.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor;
    [_card addSubview:back];

    _face = [[UIImageView alloc] initWithImage:_calm];
    _face.layer.magnificationFilter = kCAFilterNearest;
    _face.frame = CGRectMake(13, (kHigh - 32.5) / 2, 35, 32.5);
    _name = [[UILabel alloc] initWithFrame:CGRectMake(60, 8, wide - 60 - 76, 18)];
    _name.font = rounded(14, UIFontWeightBold);
    _name.textColor = UIColor.whiteColor;
    _points = [[UILabel alloc] initWithFrame:CGRectMake(wide - 76, 8, 60, 18)];
    _points.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
    _points.textColor = [UIColor colorWithWhite:1 alpha:0.7];
    _points.textAlignment = NSTextAlignmentRight;
    _bar = [[UIView alloc] initWithFrame:CGRectMake(60, 32, wide - 76, kBar)];
    _bar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
    _bar.layer.cornerRadius = kBar / 2;
    _bar.clipsToBounds = YES;
    _wound = [[UIView alloc] initWithFrame:_bar.bounds];
    _wound.backgroundColor = [UIColor colorWithWhite:1 alpha:0.85];
    _health = [[UIView alloc] initWithFrame:_bar.bounds];
    [_bar addSubview:_wound];
    [_bar addSubview:_health];
    for (UIView *v in @[_face, _name, _points, _bar]) [_card addSubview:v];
    [window addSubview:_card];
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    _card.transform = CGAffineTransformMakeTranslation(0, -kHigh - safe.top);
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.68 initialSpringVelocity:0 options:0
                     animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:nil];
}

- (CGRect)barFor:(NSUInteger)points {
    return CGRectMake(0, 0, _full ? _bar.bounds.size.width * MIN(points, _full) / _full : 0, kBar);
}

- (void)showHealth:(NSUInteger)left wound:(NSUInteger)wound {
    CGFloat part = _full ? (CGFloat)left / _full : 0;
    _health.backgroundColor = part > 0.5 ? UIColor.systemGreenColor : part > 0.2 ? UIColor.systemYellowColor : UIColor.systemRedColor;
    _health.frame = [self barFor:left];
    _wound.frame = [self barFor:wound];
    _points.text = @(left).stringValue;
    _card.accessibilityValue = [NSString stringWithFormat:@"%lu/%lu", (unsigned long)left, (unsigned long)_full];
}

- (BOOL)hit:(NSUInteger)left accent:(UIColor *)accent {
    if (!_card || !_full) return NO;
    NSUInteger damage = _now > left ? _now - left : 0;
    if (!damage) {
        [self leave:0.4];
        return NO;
    }
    [self showHealth:left wound:_now];
    _now = left;
    _last = CACurrentMediaTime();
    BOOL out = left == 0;
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    [UIView animateWithDuration:0.4 delay:0.18 options:UIViewAnimationOptionCurveEaseIn
                     animations:^{ self->_wound.frame = [self barFor:left]; } completion:nil];
    _face.image = _hurt;
    if (!still) {
        CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
        shake.values = @[@0, @-9, @8, @-6, @4, @0];
        shake.duration = 0.34;
        [_card.layer addAnimation:shake forKey:@"shake"];
    }
    [self showDamage:damage accent:accent];
    if (out) {
        [self knockOut:accent];
        return YES;
    }
    NSUInteger visit = _visit;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (visit == self->_visit) self->_face.image = self->_calm;
    });
    [self leave:2.4];
    return NO;
}

// The number that jumps out of the bar.
- (void)showDamage:(NSUInteger)damage accent:(UIColor *)accent {
    UILabel *number = [UILabel new];
    number.text = [NSString stringWithFormat:@"−%lu", (unsigned long)damage];
    number.font = rounded(22, UIFontWeightBlack);
    number.textColor = accent;
    number.layer.shadowOpacity = 0.5;
    number.layer.shadowRadius = 2;
    number.layer.shadowOffset = CGSizeMake(0, 1);
    [number sizeToFit];
    CGFloat x = 60 + _health.frame.size.width;
    number.center = CGPointMake(MAX(80, MIN(_card.bounds.size.width - 30, x)), kHigh + 8);
    [_card addSubview:number];
    [UIView animateWithDuration:0.9 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        number.center = CGPointMake(number.center.x, kHigh + 30);
    } completion:nil];
    [UIView animateWithDuration:0.35 delay:0.55 options:0 animations:^{ number.alpha = 0; }
                     completion:^(BOOL done) { [number removeFromSuperview]; }];
}

- (void)knockOut:(UIColor *)accent {
    UIWindow *window = _card.window;
    _full = 0; // the next long message is a new boss
    UILabel *sign = [UILabel new];
    sign.accessibilityIdentifier = @"unsaid.ko";
    sign.font = rounded(84, UIFontWeightBlack);
    sign.attributedText = [[NSAttributedString alloc] initWithString:@"K.O." attributes:@{
        NSStrokeWidthAttributeName: @-4, NSStrokeColorAttributeName: UIColor.whiteColor, NSForegroundColorAttributeName: accent}];
    sign.layer.shadowColor = accent.CGColor;
    sign.layer.shadowOpacity = 0.9;
    sign.layer.shadowRadius = 18;
    sign.layer.shadowOffset = CGSizeZero;
    sign.layer.zPosition = 10003;
    sign.userInteractionEnabled = NO;
    [sign sizeToFit];
    sign.center = CGPointMake(window.bounds.size.width / 2, window.bounds.size.height * 0.3);
    [window addSubview:sign];
    if (!UIAccessibilityIsReduceMotionEnabled()) {
        CGAffineTransform tilt = CGAffineTransformMakeRotation(-0.1);
        sign.transform = CGAffineTransformScale(tilt, 3, 3);
        [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.5 initialSpringVelocity:0 options:0
                         animations:^{ sign.transform = tilt; } completion:nil];
        // The boss topples over.
        [UIView animateWithDuration:0.6 delay:0.3 options:UIViewAnimationOptionCurveEaseIn animations:^{
            self->_face.transform = CGAffineTransformTranslate(CGAffineTransformMakeRotation(-M_PI / 2), -4, 0);
            self->_face.alpha = 0.5;
        } completion:nil];
    }
    // One animation for the whole fade: two on the same property would get in each other's way.
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [sign removeFromSuperview]; }];
    CAKeyframeAnimation *fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    fade.values = @[@0, @1, @1, @0];
    fade.keyTimes = @[@0, @0.06, @0.8, @1];
    fade.duration = 1.9;
    sign.layer.opacity = 0; // how it ends
    [sign.layer addAnimation:fade forKey:@"fade"];
    [CATransaction commit];
    [self leave:1.7];
}

- (void)heal:(NSUInteger)length field:(id)field {
    if (!_card || !_full || field != _field) return;
    _full = MAX(_full, length);
    _now = length;
    _last = CACurrentMediaTime();
    [UIView animateWithDuration:0.35 animations:^{ [self showHealth:length wound:length]; }];
    [self leave:1.6];
}

- (void)leave:(NSTimeInterval)delay {
    if (!_card) return;
    NSUInteger visit = ++_visit;
    void (^go)(void) = ^{
        if (visit != self->_visit) return;
        UIView *card = self->_card;
        self->_card = nil;
        card.accessibilityIdentifier = nil; // on its way out
        [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
            card.alpha = 0;
            card.transform = CGAffineTransformMakeTranslation(0, -30);
        } completion:^(BOOL done) { [card removeFromSuperview]; }];
    };
    if (delay <= 0) go();
    else dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), go);
}

@end
