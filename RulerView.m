#import "RulerView.h"
#import "Pet.h"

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

CGRect USDRulerFrame(CGRect key, CGFloat width) {
    CGFloat margin = MAX(1, width - CGRectGetMaxX(key));
    if (margin > 40) margin = 1;
    return CGRectMake(margin, key.origin.y, CGRectGetMaxX(key) - margin, key.size.height);
}

static UIColor *hex(uint32_t rgb, CGFloat alpha) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:alpha];
}

static CAGradientLayer *gradient(CGRect frame, NSArray<UIColor *> *colors, BOOL across) {
    CAGradientLayer *layer = [CAGradientLayer layer];
    layer.frame = frame;
    NSMutableArray *list = [NSMutableArray new];
    for (UIColor *c in colors) [list addObject:(id)c.CGColor];
    layer.colors = list;
    if (across) {
        layer.startPoint = CGPointMake(0, 0.5);
        layer.endPoint = CGPointMake(1, 0.5);
    }
    return layer;
}

@implementation USDRulerView {
    UIColor *_color;
    USDTheme _theme;
    UIView *_track, *_fill, *_thumb;
    CALayer *_fillArt; // moves against the fill, so both sets of ticks stay aligned
    UIImageView *_icon;
    UILabel *_label;
    USDPetView *_pet;
    NSUInteger _shown;
}

- (instancetype)initWithFrame:(CGRect)frame thumbSize:(CGSize)size prefs:(USDPrefs)prefs {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    _theme = prefs.theme;
    UIColor *color = _color = USDAccentColor(prefs);
    CGRect all = self.bounds;
    CGFloat radius = _theme == USDThemePixel ? 3 : USDRulerRadius;

    // What each ruler is made of. Classic is the starting point.
    UIColor *base = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0.26 alpha:1]
                                                                : [UIColor colorWithWhite:0.97 alpha:1];
    }];
    UIColor *tick = [UIColor colorWithWhite:0.55 alpha:1], *fill = [color colorWithAlphaComponent:0.22];
    UIColor *fillTick = [color colorWithAlphaComponent:0.8], *edge = nil;
    CGFloat edgeWidth = 1;
    NSArray<UIColor *> *shades = nil;
    BOOL plainLabel = NO; // the number sits on the ruler's own color
    switch (_theme) {
        case USDThemeGlass:
            base = nil;
            fill = [color colorWithAlphaComponent:0.32];
            edge = [UIColor colorWithWhite:1 alpha:0.35];
            break;
        case USDThemeNeon:
            base = hex(0x0A0814, 1);
            tick = [color colorWithAlphaComponent:0.45];
            fillTick = edge = color;
            edgeWidth = 1.5;
            plainLabel = YES;
            break;
        case USDThemeMinimal:
            tick = [tick colorWithAlphaComponent:0.6];
            fill = UIColor.clearColor;
            fillTick = color;
            plainLabel = YES;
            break;
        case USDThemeWave:
            base = hex(0x15151B, 1);
            tick = [UIColor colorWithWhite:1 alpha:0.3];
            fill = [color colorWithAlphaComponent:0.14];
            fillTick = color;
            break;
        case USDThemeDots:
            fillTick = color;
            plainLabel = YES;
            break;
        case USDThemeRainbow:
            fill = UIColor.clearColor;
            fillTick = [UIColor colorWithWhite:1 alpha:0.85];
            break;
        case USDThemeCandy:
            fill = color;
            fillTick = [UIColor colorWithWhite:1 alpha:0.38];
            break;
        case USDThemeTape:
            shades = @[hex(0xFFE45C, 1), hex(0xFFC60A, 1)];
            tick = fillTick = hex(0x1C1600, 0.8);
            fill = [color colorWithAlphaComponent:0.45];
            break;
        case USDThemeWood:
            shades = @[hex(0xE6BC82, 1), hex(0xC8904F, 1)];
            tick = fillTick = hex(0x4A2A10, 0.9);
            fill = [color colorWithAlphaComponent:0.42];
            break;
        case USDThemeKatana:
            shades = @[hex(0x6F7884, 1), hex(0xAEB6C1, 1), hex(0xF1F4F8, 1), hex(0xC3CAD3, 1)];
            tick = hex(0xFFFFFF, 0.95);
            fill = [color colorWithAlphaComponent:0.6];
            fillTick = hex(0xFFFFFF, 0.8);
            break;
        case USDThemePixel:
            base = hex(0x11111A, 1);
            tick = [UIColor colorWithWhite:1 alpha:0.2];
            fill = UIColor.clearColor;
            fillTick = edge = color;
            edgeWidth = 2;
            plainLabel = YES;
            break;
        case USDThemeGalaxy:
            shades = @[hex(0x120A2E, 1), hex(0x3B1A6B, 1), hex(0x0B1740, 1)];
            tick = hex(0xFFFFFF, 0.8);
            fill = [color colorWithAlphaComponent:0.4];
            fillTick = UIColor.whiteColor;
            break;
        case USDThemeLava:
            shades = @[hex(0x1E0C08, 1), hex(0x3D120A, 1)];
            tick = hex(0xFF6A1F, 0.7);
            fill = UIColor.clearColor;
            fillTick = hex(0xFFF1B8, 0.85);
            break;
        case USDThemeIce:
            shades = @[hex(0xF1FBFF, 1), hex(0x9AD5F2, 1)];
            tick = hex(0x4FA6D6, 0.65);
            fill = [color colorWithAlphaComponent:0.42];
            fillTick = hex(0xFFFFFF, 0.9);
            break;
        case USDThemePiano:
            base = hex(0xF8F7F2, 1);
            tick = hex(0x17171B, 1);
            fill = [color colorWithAlphaComponent:0.45];
            fillTick = hex(0x17171B, 0.9);
            break;
        case USDThemeCircuit:
            shades = @[hex(0x0A3B2A, 1), hex(0x05261B, 1)];
            tick = hex(0x3BE08F, 0.6);
            fill = [color colorWithAlphaComponent:0.4];
            fillTick = hex(0xFFFFFF, 0.85);
            break;
        case USDThemeBamboo:
            shades = @[hex(0xC6DD7E, 1), hex(0x9CBF52, 1), hex(0x7A9E3A, 1)];
            tick = fillTick = hex(0x3F5E17, 0.75);
            fill = [color colorWithAlphaComponent:0.45];
            break;
        case USDThemeSunset:
            shades = @[hex(0xFFB259, 1), hex(0xF4517F, 1), hex(0x6A2C91, 1)];
            tick = hex(0x3A1258, 0.5);
            fill = [color colorWithAlphaComponent:0.5];
            fillTick = hex(0xFFFFFF, 0.85);
            break;
        case USDThemeFilm:
            base = hex(0x17171B, 1);
            tick = fillTick = hex(0xF4F1E8, 0.9);
            fill = [color colorWithAlphaComponent:0.5];
            break;
        default:
            plainLabel = YES;
            break;
    }

    _track = [[UIView alloc] initWithFrame:all];
    _track.layer.cornerRadius = radius;
    _track.layer.cornerCurve = kCACornerCurveContinuous;
    _track.clipsToBounds = YES;
    _track.backgroundColor = base;
    [self addSubview:_track];
    if (!base) {
        UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
        blur.frame = all;
        [_track addSubview:blur];
    }
    if (shades) [_track.layer addSublayer:gradient(all, shades, NO)];
    if (_theme == USDThemeWood) [_track.layer addSublayer:[self grain]];
    if (edge) {
        _track.layer.borderWidth = edgeWidth;
        _track.layer.borderColor = edge.CGColor;
    }
    if (_theme == USDThemeNeon) {
        self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:all cornerRadius:radius].CGPath;
        self.layer.shadowColor = color.CGColor;
        self.layer.shadowOpacity = 0.8;
        self.layer.shadowRadius = 7;
        self.layer.shadowOffset = CGSizeZero;
    }
    [_track.layer addSublayer:[self ticksWithColor:tick filled:NO]];

    _fill = [UIView new];
    _fill.backgroundColor = fill;
    _fill.clipsToBounds = YES;
    [_track addSubview:_fill];
    _fillArt = [CALayer layer];
    [_fill.layer addSublayer:_fillArt];
    if (_theme == USDThemeRainbow) {
        NSMutableArray *hues = [NSMutableArray new];
        for (NSInteger i = 0; i <= 8; i++) [hues addObject:[UIColor colorWithHue:i / 9.0 saturation:0.75 brightness:0.95 alpha:1]];
        [_fillArt addSublayer:gradient(all, hues, YES)];
    }
    if (_theme == USDThemeLava) [_fillArt addSublayer:gradient(all, @[hex(0xFFC93A, 1), hex(0xFF7A1A, 1), hex(0xD9260C, 1)], NO)];
    [_fillArt addSublayer:[self ticksWithColor:fillTick filled:YES]];

    _label = [UILabel new];
    _label.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
    _label.textColor = plainLabel ? color : UIColor.whiteColor;
    _label.textAlignment = NSTextAlignmentCenter;
    _label.backgroundColor = plainLabel ? base : [UIColor colorWithWhite:0 alpha:0.6]; // hides the ticks behind the number
    _label.layer.cornerRadius = 6;
    _label.clipsToBounds = YES;
    [_track addSubview:_label];

    BOOL neon = _theme == USDThemeNeon, minimal = _theme == USDThemeMinimal;
    if (minimal) size.width = size.height = MIN(size.width, size.height) - 10; // a round knob inside the track
    _thumb = [[UIView alloc] initWithFrame:CGRectMake(0, 0, size.width, size.height)];
    _thumb.layer.cornerRadius = minimal ? size.height / 2 : radius;
    if (!minimal) _thumb.layer.cornerCurve = kCACornerCurveContinuous;
    _thumb.layer.shadowOpacity = neon ? 1 : minimal ? 0 : 0.2;
    _thumb.layer.shadowRadius = neon ? 6 : 3;
    _thumb.layer.shadowOffset = neon ? CGSizeZero : CGSizeMake(0, 1);
    if (_theme == USDThemeGlass) { // a shine over a solid key, so the ruler does not show through
        CAGradientLayer *shine = gradient(_thumb.bounds, @[[UIColor colorWithWhite:1 alpha:0.38], [UIColor colorWithWhite:1 alpha:0.04]], NO);
        shine.cornerRadius = radius;
        shine.cornerCurve = kCACornerCurveContinuous;
        [_thumb.layer addSublayer:shine];
    }
    [self addSubview:_thumb];
    _icon = [[UIImageView alloc] initWithFrame:_thumb.bounds];
    _icon.contentMode = UIViewContentModeCenter;
    [_thumb addSubview:_icon];
    [self colorThumb:color];
    [self updateIcon];
    if (prefs.pet != USDPetNone && !UIAccessibilityIsReduceMotionEnabled()) {
        _pet = [[USDPetView alloc] initWithPet:prefs.pet accent:color];
        [self addSubview:_pet];
    }
    return self;
}

- (void)colorThumb:(UIColor *)color {
    if (_theme == USDThemeNeon) {
        _thumb.backgroundColor = [UIColor colorWithRed:0.1 green:0.07 blue:0.16 alpha:1];
        _thumb.layer.borderWidth = 2;
        _thumb.layer.borderColor = _thumb.layer.shadowColor = color.CGColor;
        _icon.tintColor = color;
        return;
    }
    if (_theme == USDThemeKatana) { // the handle: black with a gold rim
        _thumb.backgroundColor = hex(0x16161B, 1);
        _thumb.layer.borderWidth = 2;
        _thumb.layer.borderColor = hex(0xD9B24C, 1).CGColor;
        _icon.tintColor = color;
        return;
    }
    _thumb.backgroundColor = color;
    BOOL colorful = _theme == USDThemeRainbow || _theme == USDThemeCandy || _theme == USDThemePixel || _theme == USDThemeGalaxy ||
                    _theme == USDThemeLava || _theme == USDThemeCircuit || _theme == USDThemeSunset || _theme == USDThemeFilm;
    if (_theme == USDThemeGlass || colorful) {
        _thumb.layer.borderWidth = _theme == USDThemeGlass ? 1 : 2;
        _thumb.layer.borderColor = [UIColor colorWithWhite:1 alpha:_theme == USDThemeGlass ? 0.55 : 0.95].CGColor;
    }
    _icon.tintColor = USDColorOn(color);
}

// The marks along the ruler. The filled part has its own set, in another color.
- (CAShapeLayer *)ticksWithColor:(UIColor *)color filled:(BOOL)filled {
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat height = self.bounds.size.height, mid = height / 2, width = self.bounds.size.width, line = 1;
    BOOL solid = NO; // shapes instead of lines
    NSInteger i = 0;
    if (_theme == USDThemeMinimal) {
        line = 3;
        [path moveToPoint:CGPointMake(16, mid)];
        [path addLineToPoint:CGPointMake(width - 16, mid)];
    } else if (_theme == USDThemeWave) {
        line = 2.5;
        for (CGFloat x = width - 14; x > 10; x -= 6, i++) {
            CGFloat half = 2 + (mid - 8) * fabs(sin(i * 0.62) * cos(i * 0.23));
            [path moveToPoint:CGPointMake(x, mid - half)];
            [path addLineToPoint:CGPointMake(x, mid + half)];
        }
    } else if (_theme == USDThemeDots) {
        solid = YES;
        for (CGFloat x = width - 20; x > 12; x -= 11, i++)
            [path appendPath:[UIBezierPath bezierPathWithArcCenter:CGPointMake(x, mid) radius:i % 5 == 0 ? 3.4 : 1.8 startAngle:0 endAngle:2 * M_PI clockwise:YES]];
    } else if (_theme == USDThemePixel) {
        solid = YES;
        for (CGFloat x = width - 17; x > 8; x -= 12, i++)
            [path appendPath:[UIBezierPath bezierPathWithRect:CGRectMake(x, mid - 4, 8, 8)]];
    } else if (_theme == USDThemeCandy && filled) {
        solid = YES;
        for (CGFloat x = -height; x < width + height; x += 22) {
            [path moveToPoint:CGPointMake(x, height)];
            [path addLineToPoint:CGPointMake(x + 11, height)];
            [path addLineToPoint:CGPointMake(x + 11 + height * 0.6, 0)];
            [path addLineToPoint:CGPointMake(x + height * 0.6, 0)];
            [path closePath];
        }
    } else if (_theme == USDThemeKatana) { // the wavy temper line of the blade
        line = 1.5;
        CGFloat y = height * 0.68;
        [path moveToPoint:CGPointMake(0, y)];
        for (CGFloat x = 0; x < width; x += 26, i++)
            [path addCurveToPoint:CGPointMake(x + 26, y) controlPoint1:CGPointMake(x + 9, y - (i % 3 ? 7 : 11)) controlPoint2:CGPointMake(x + 17, y + 7)];
    } else if (_theme == USDThemeGalaxy) { // four-pointed stars with dust between them
        solid = YES;
        for (CGFloat x = width - 16; x > 8; x -= 9, i++) {
            CGFloat y = mid + sin(i * 2.4) * (mid - 8), size = i % 4 == 0 ? 5 : i % 2 ? 1 : 1.6;
            if (i % 4) {
                [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - size, y - size, 2 * size, 2 * size)]];
                continue;
            }
            [path moveToPoint:CGPointMake(x, y - size)];
            [path addQuadCurveToPoint:CGPointMake(x + size, y) controlPoint:CGPointMake(x, y)];
            [path addQuadCurveToPoint:CGPointMake(x, y + size) controlPoint:CGPointMake(x, y)];
            [path addQuadCurveToPoint:CGPointMake(x - size, y) controlPoint:CGPointMake(x, y)];
            [path addQuadCurveToPoint:CGPointMake(x, y - size) controlPoint:CGPointMake(x, y)];
        }
    } else if (_theme == USDThemeLava) { // cracks in the rock
        line = 1.5;
        for (CGFloat x = width - 6; x > -10; x -= 26, i++) {
            CGFloat lean = i % 2 ? 7 : -6;
            [path moveToPoint:CGPointMake(x, 0)];
            [path addLineToPoint:CGPointMake(x + lean, height * 0.3)];
            [path addLineToPoint:CGPointMake(x - lean * 0.6, height * 0.62)];
            [path addLineToPoint:CGPointMake(x + lean * 0.7, height)];
            [path moveToPoint:CGPointMake(x + lean, height * 0.3)];
            [path addLineToPoint:CGPointMake(x + lean + 11, height * (i % 2 ? 0.45 : 0.2))];
        }
    } else if (_theme == USDThemeIce) { // icicles
        solid = YES;
        for (CGFloat x = width - 10; x > 4; x -= 11, i++) {
            CGFloat length = height * (i % 5 == 0 ? 0.62 : i % 2 ? 0.26 : 0.4);
            [path moveToPoint:CGPointMake(x - 4.5, 0)];
            [path addLineToPoint:CGPointMake(x + 4.5, 0)];
            [path addLineToPoint:CGPointMake(x, length)];
            [path closePath];
        }
    } else if (_theme == USDThemePiano) {
        solid = YES;
        for (CGFloat x = width; x > 0; x -= 15, i++) {
            [path appendPath:[UIBezierPath bezierPathWithRect:CGRectMake(x - 0.5, 0, 1, height)]];
            if (i % 7 != 2 && i % 7 != 6) // no black key between E and F, or B and C
                [path appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x - 4.5, -2, 9, height * 0.6 + 2) cornerRadius:1.5]];
        }
    } else if (_theme == USDThemeCircuit) { // copper traces that end in round pads
        line = 1.5;
        for (CGFloat x = width - 14; x > -20; x -= 38, i++) {
            CGFloat from = height * (i % 2 ? 0.25 : 0.75), to = height - from;
            [path moveToPoint:CGPointMake(x, from)];
            [path addLineToPoint:CGPointMake(x - 12, from)];
            [path addLineToPoint:CGPointMake(x - 12 - height * 0.5, to)];
            [path addLineToPoint:CGPointMake(x - 46, to)];
            [path moveToPoint:CGPointMake(x + 6, from)];
            [path addArcWithCenter:CGPointMake(x + 3, from) radius:3 startAngle:0 endAngle:2 * M_PI clockwise:YES];
        }
    } else if (_theme == USDThemeBamboo) { // the knots
        line = 1.5;
        for (CGFloat x = width - 26; x > 0; x -= 44) {
            for (NSNumber *side in @[@-2, @2]) {
                [path moveToPoint:CGPointMake(x + side.doubleValue, 0)];
                [path addQuadCurveToPoint:CGPointMake(x + side.doubleValue, height) controlPoint:CGPointMake(x + side.doubleValue * 2.5, mid)];
            }
        }
    } else if (_theme == USDThemeSunset && !filled) { // bands that get wider towards the sea
        solid = YES;
        CGFloat y = height * 0.42;
        for (NSInteger band = 1; band < 6; band++) {
            [path appendPath:[UIBezierPath bezierPathWithRect:CGRectMake(0, y, width, band * 0.9)]];
            y += height * 0.12;
        }
    } else if (_theme == USDThemeFilm) { // the holes along both edges
        solid = YES;
        for (CGFloat x = width - 12; x > 0; x -= 12) {
            for (NSNumber *y in @[@4, @(height - 9)])
                [path appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x - 3.5, y.doubleValue, 7, 5) cornerRadius:1.5]];
        }
    } else {
        // Tape and wood are marked from the edge, like real ones.
        BOOL edge = _theme == USDThemeTape || _theme == USDThemeWood;
        if (edge) line = 1.5;
        for (CGFloat x = width - 20; x > 12; x -= edge ? 8 : 11, i++) {
            CGFloat half = i % 5 == 0 ? 6 : 3, length = i % 5 == 0 ? height * 0.4 : height * 0.2;
            [path moveToPoint:CGPointMake(x, edge ? 0 : mid - half)];
            [path addLineToPoint:CGPointMake(x, edge ? length : mid + half)];
        }
    }
    CAShapeLayer *layer = [CAShapeLayer layer];
    layer.path = path.CGPath;
    layer.fillColor = solid ? color.CGColor : nil;
    layer.strokeColor = solid ? nil : color.CGColor;
    layer.lineWidth = line;
    layer.lineCap = kCALineCapRound;
    return layer;
}

- (CALayer *)grain {
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    for (NSInteger i = 1; i < 6; i++) {
        CGFloat y = height * i / 6, bend = i % 2 ? 3 : -3;
        [path moveToPoint:CGPointMake(0, y)];
        [path addCurveToPoint:CGPointMake(width, y) controlPoint1:CGPointMake(width * 0.3, y + bend) controlPoint2:CGPointMake(width * 0.7, y - bend)];
    }
    CAShapeLayer *layer = [CAShapeLayer layer];
    layer.path = path.CGPath;
    layer.fillColor = nil;
    layer.strokeColor = hex(0x7A4A1E, 0.28).CGColor;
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
        [self colorThumb:cancelling ? UIColor.systemGrayColor : self->_color];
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
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    CGFloat half = (_thumb.bounds.size.width + height - _thumb.bounds.size.height) / 2; // a small knob keeps its distance
    _thumbX = MIN(width - half, MAX(half, x));
    _thumb.center = CGPointMake(_thumbX, height / 2);
    _fill.frame = CGRectMake(_thumbX, 0, width - _thumbX, height);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fillArt.position = CGPointMake(-_thumbX, 0);
    [CATransaction commit];
    // The pet runs on the top edge, just ahead of the thumb, where no finger covers it.
    CGFloat lead = _thumbX - _thumb.bounds.size.width / 2 - 2, wide = _pet.bounds.size.width / 2;
    [_pet goTo:CGPointMake(MIN(width - wide, MAX(wide, lead)), 1 - _pet.bounds.size.height / 2)];
    [self placeLabel];
}

- (void)showCount:(NSUInteger)count {
    if (count > _shown) [_pet eat];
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
