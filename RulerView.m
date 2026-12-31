#import "RulerView.h"

static CGFloat lightness(CGFloat r, CGFloat g, CGFloat b) {
    return 0.299 * r + 0.587 * g + 0.114 * b;
}

// The picked color as it is, except near black on dark and near white on light,
// where marked text and buttons would disappear.
static UIColor *customColor(uint32_t rgb) {
    CGFloat r = ((rgb >> 16) & 0xFF) / 255.0, g = ((rgb >> 8) & 0xFF) / 255.0, b = (rgb & 0xFF) / 255.0;
    CGFloat light = lightness(r, g, b);
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        if (t.userInterfaceStyle == UIUserInterfaceStyleDark && light < 0.25) {
            CGFloat mix = (0.35 - light) / (1 - light);
            return [UIColor colorWithRed:r + (1 - r) * mix green:g + (1 - g) * mix blue:b + (1 - b) * mix alpha:1];
        }
        if (t.userInterfaceStyle != UIUserInterfaceStyleDark && light > 0.85) {
            CGFloat scale = 0.78 / light;
            return [UIColor colorWithRed:r * scale green:g * scale blue:b * scale alpha:1];
        }
        return [UIColor colorWithRed:r green:g blue:b alpha:1];
    }];
}

UIColor *USDColorOn(UIColor *background) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        [[background resolvedColorWithTraitCollection:t] getRed:&r green:&g blue:&b alpha:&a];
        return lightness(r, g, b) > 0.72 ? [UIColor colorWithWhite:0.1 alpha:1] : UIColor.whiteColor;
    }];
}

UIColor *USDAccentColor(USDPrefs prefs) {
    switch (prefs.color) {
        case USD_COLOR_CUSTOM: return customColor(prefs.custom);
        case 1: return UIColor.systemBlueColor;
        case 2: return UIColor.systemPurpleColor;
        case 3: return UIColor.systemOrangeColor;
        case 4: return UIColor.systemGreenColor;
        default: return UIColor.systemRedColor;
    }
}

@implementation USDRulerView {
    UIColor *_color;
    UIView *_track, *_fill, *_thumb;
    CAShapeLayer *_ticks, *_fillTicks;
    UIImageView *_icon;
    UILabel *_label;
    NSUInteger _shown;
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
    _label.textAlignment = NSTextAlignmentCenter;
    _label.backgroundColor = _track.backgroundColor; // hides the ticks behind the number
    _label.layer.cornerRadius = 6;
    _label.clipsToBounds = YES;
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
    _icon.tintColor = USDColorOn(color);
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
    _icon.image = [UIImage systemImageNamed:_cancelling ? @"arrow.uturn.backward" : _sentences ? @"text.badge.minus" : @"delete.left"
                          withConfiguration:config];
}

- (void)popThumb {
    _thumb.transform = CGAffineTransformMakeScale(1.22, 1.22);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.45 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ self->_thumb.transform = CGAffineTransformIdentity; } completion:nil];
}

- (void)appear {
    CGFloat width = self.bounds.size.width;
    _track.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.2, 1), CGAffineTransformMakeTranslation(width * 0.4, 0));
    self.alpha = 0;
    [UIView animateWithDuration:0.1 animations:^{ self.alpha = 1; }];
    [UIView animateWithDuration:0.38 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ self->_track.transform = CGAffineTransformIdentity; } completion:nil];
    [self popThumb];
}

- (void)leave {
    [self showCount:0];
    [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ self.thumbX = self.bounds.size.width; } completion:nil];
    [UIView animateWithDuration:0.13 delay:0.13 options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ self.alpha = 0; } completion:^(BOOL done) { [self removeFromSuperview]; }];
}

- (void)setCancelling:(BOOL)cancelling {
    if (_cancelling == cancelling) return;
    _cancelling = cancelling;
    [self updateIcon];
    [self popThumb];
    [UIView animateWithDuration:0.15 animations:^{
        self->_thumb.backgroundColor = cancelling ? UIColor.systemGrayColor : self->_color;
        self->_fill.alpha = cancelling ? 0.25 : 1;
    }];
}

- (void)setSentences:(BOOL)sentences {
    if (_sentences == sentences) return;
    _sentences = sentences;
    [self updateIcon];
    [self popThumb];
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
    if (count && count != _shown) { // the number bumps as it changes
        _label.transform = CGAffineTransformMakeScale(1.2, 1.2);
        [UIView animateWithDuration:0.14 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ self->_label.transform = CGAffineTransformIdentity; } completion:nil];
    }
    _shown = count;
    _label.text = count ? [NSString stringWithFormat:@"−%lu", (unsigned long)count] : nil;
    CGSize size = [_label sizeThatFits:CGSizeMake(200, 40)];
    _label.bounds = count ? CGRectMake(0, 0, size.width + 10, size.height + 4) : CGRectZero;
    [self placeLabel];
}

- (void)placeLabel {
    // Keep the number on whichever side of the thumb has more room.
    CGFloat half = _thumb.bounds.size.width / 2, w = _label.bounds.size.width;
    BOOL left = _thumbX > self.bounds.size.width / 2;
    _label.center = CGPointMake(left ? _thumbX - half - 6 - w / 2 : _thumbX + half + 6 + w / 2,
                                self.bounds.size.height / 2);
}
@end
