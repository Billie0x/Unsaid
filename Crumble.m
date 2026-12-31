#import "Crumble.h"

static CGFloat between(CGFloat a, CGFloat b) {
    return a + (b - a) * (arc4random_uniform(10001) / 10000.0);
}

static CAKeyframeAnimation *frames(NSString *path, NSArray *values, BOOL jump) {
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:path];
    a.values = values;
    if (jump) a.calculationMode = kCAAnimationDiscrete;
    return a;
}

// Runs the parts together and leaves the layer invisible.
static void run(CALayer *layer, NSArray<CAAnimation *> *parts, CFTimeInterval duration, CFTimeInterval delay, CAMediaTimingFunctionName timing) {
    CAAnimationGroup *all = [CAAnimationGroup animation];
    all.animations = parts;
    all.duration = duration;
    all.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil] + delay;
    all.fillMode = kCAFillModeBackwards;
    all.timingFunction = [CAMediaTimingFunction functionWithName:timing];
    layer.opacity = 0;
    [layer addAnimation:all forKey:nil];
}

// Moves one piece along a curve while it fades.
static void fly(CALayer *piece, CGPoint from, CGPoint bend, CGPoint to, CGFloat scale, CGFloat turn,
                NSArray *fades, CFTimeInterval duration, CFTimeInterval delay, CAMediaTimingFunctionName timing) {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:from];
    [path addQuadCurveToPoint:to controlPoint:bend];
    CAKeyframeAnimation *move = [CAKeyframeAnimation animationWithKeyPath:@"position"];
    move.path = path.CGPath;
    piece.position = to;
    run(piece, @[move, frames(@"opacity", fades, NO), frames(@"transform.rotation.z", @[@0, @(turn)], NO),
                 frames(@"transform.scale", @[@1, @(scale)], NO)], duration, delay, timing);
}

// Small loose bits: dust, embers, confetti, ink drops or pixels. More power throws them further.
static void addBits(CALayer *cloud, CGRect r, NSInteger count, USDEffect effect, NSArray<UIColor *> *colors, CGFloat power) {
    for (NSInteger i = 0; i < count; i++) {
        CGPoint from = CGPointMake(between(CGRectGetMinX(r), CGRectGetMaxX(r)),
                                   CGRectGetMidY(r) + between(-0.32, 0.32) * r.size.height);
        CALayer *bit = [CALayer layer];
        bit.backgroundColor = colors[arc4random_uniform((uint32_t)colors.count)].CGColor;
        [cloud addSublayer:bit];
        CGFloat size = between(1.8, 4.2) * (0.7 + 0.3 * power);
        bit.bounds = CGRectMake(0, 0, size, size);
        bit.cornerRadius = size * 0.25;
        CGPoint (^off)(CGFloat, CGFloat) = ^(CGFloat x, CGFloat y) { return CGPointMake(from.x + x * power, from.y + y * power); };
        if (effect == USDEffectBurn) {
            bit.cornerRadius = size / 2;
            fly(bit, from, off(between(-26, 26), -between(10, 40)), off(between(-22, 22), -between(26, 92)), 0.2, 0,
                @[@1, @0.7, @1, @0.5, @0], between(0.5, 1.05), between(0, 0.18), kCAMediaTimingFunctionEaseOut);
        } else if (effect == USDEffectConfetti) {
            bit.bounds = CGRectMake(0, 0, between(3, 5), between(5, 9));
            bit.cornerRadius = 1;
            CGFloat side = between(-60, 60);
            fly(bit, from, off(side * 0.6, -between(50, 120)), off(side, between(20, 100)),
                0.8, between(-9, 9), @[@1, @1, @1, @0], between(0.7, 1.15), 0, kCAMediaTimingFunctionEaseOut);
        } else if (effect == USDEffectInk) {
            bit.cornerRadius = size / 2;
            CGFloat angle = between(0, 2 * M_PI), far = between(14, 58);
            CGPoint to = off(cos(angle) * far, sin(angle) * far * 0.8 + 8);
            fly(bit, from, CGPointMake((from.x + to.x) / 2, (from.y + to.y) / 2 - 8), to, 1.3, 0,
                @[@1, @1, @1, @0], between(0.45, 0.9), 0, kCAMediaTimingFunctionEaseOut);
        } else if (effect == USDEffectPixelate) {
            bit.bounds = CGRectMake(0, 0, 5, 5);
            bit.cornerRadius = 0;
            CGPoint to = off(between(-5, 5) * 6, between(1, 8) * 6);
            fly(bit, from, CGPointMake(from.x, to.y), to, 1, 0, @[@0, @0, @1, @1, @0], between(0.6, 0.95), 0, kCAMediaTimingFunctionLinear);
        } else {
            // Dust blows back the way the finger came from.
            fly(bit, from, off(between(4, 34), -between(8, 34)), off(between(14, 74), between(6, 58)),
                0.3, between(-4, 4), @[@1, @0.9, @0], between(0.45, 0.9), 0, kCAMediaTimingFunctionEaseOut);
        }
    }
}

// Cuts a picture of the text into tiles and moves those.
static BOOL addTiles(UIWindow *window, UIView *stage, CGRect r, CGSize tile, USDEffect effect, CGPoint target, CGFloat power) {
    NSInteger across = MAX(1, lround(r.size.width / tile.width)), down = MAX(1, lround(r.size.height / tile.height));
    CGFloat w = r.size.width / across, h = r.size.height / down;
    for (NSInteger x = 0; x < across; x++) for (NSInteger y = 0; y < down; y++) {
        CGRect part = CGRectMake(r.origin.x + x * w, r.origin.y + y * h, w, h);
        UIView *piece = [window resizableSnapshotViewFromRect:part afterScreenUpdates:NO withCapInsets:UIEdgeInsetsZero];
        if (!piece) return NO;
        piece.frame = part;
        [stage addSubview:piece];
        CGPoint from = CGPointMake(CGRectGetMidX(part), CGRectGetMidY(part));
        CALayer *layer = piece.layer;
        switch (effect) {
            case USDEffectVacuum: {
                // The end nearest the cursor goes first, the rest follows like a string.
                CFTimeInterval delay = (across - 1 - x) * MIN(0.022, 0.3 / across);
                fly(layer, from, CGPointMake(from.x + (target.x - from.x) * 0.55, from.y - 34 * power), target, 0.08, between(0.4, 1.6),
                    @[@1, @1, @0.9, @0.4], 0.42, delay, kCAMediaTimingFunctionEaseIn);
                break;
            }
            case USDEffectBlackHole: {
                // Every piece bends the same way round, which reads as a whirl.
                CGFloat dx = target.x - from.x, dy = target.y - from.y, far = hypot(dx, dy);
                CGPoint bend = CGPointMake(from.x + dx * 0.5 - dy * 0.9 - 12, from.y + dy * 0.5 + dx * 0.55 * power);
                fly(layer, from, bend, target, 0.04, between(3, 6), @[@1, @1, @1, @0.8], 0.5, 0.12 + MIN(0.25, far / 900),
                    kCAMediaTimingFunctionEaseIn);
                break;
            }
            case USDEffectGlitch: {
                NSMutableArray *moves = [NSMutableArray new], *fades = [NSMutableArray new];
                for (NSInteger i = 0; i < 9; i++) {
                    BOOL calm = arc4random_uniform(3) == 0;
                    [moves addObject:@(from.x + (calm ? 0 : between(-20, 20) * power))];
                    [fades addObject:@(i < 5 || arc4random_uniform(3) ? 1 : 0)];
                }
                run(layer, @[frames(@"position.x", moves, YES), frames(@"opacity", fades, YES)], 0.48, 0, kCAMediaTimingFunctionLinear);
                break;
            }
            case USDEffectMelt: {
                layer.anchorPoint = CGPointMake(0.5, 0);
                CGFloat top = part.origin.y, drop = between(14, 62) * power;
                layer.position = CGPointMake(from.x, top);
                run(layer, @[frames(@"position.y", @[@(top), @(top + drop * 0.25), @(top + drop)], NO),
                             frames(@"transform.scale.y", @[@1, @(between(1.3, 1.9)), @(between(1.8, 3.2))], NO),
                             frames(@"transform.scale.x", @[@1, @0.9, @0.55], NO),
                             frames(@"opacity", @[@1, @1, @0.75, @0], NO)], between(0.6, 0.95), between(0, 0.2), kCAMediaTimingFunctionEaseIn);
                break;
            }
            default: {
                CGPoint to = CGPointMake(from.x + between(-34, 34) * power, from.y + between(60, 150) * power);
                fly(layer, from, CGPointMake(from.x + between(-14, 14), from.y - between(6, 30) * power), to, 0.7, between(-2.4, 2.4),
                    @[@1, @1, @0.7, @0], between(0.5, 0.85), between(0, 0.06), kCAMediaTimingFunctionEaseIn);
            }
        }
    }
    return YES;
}

// The hole itself: a black disc with a burning rim.
static void addHole(CALayer *stage, CGPoint center, UIColor *accent, CGFloat power) {
    CALayer *hole = [CALayer layer];
    CGFloat size = 34 * power;
    hole.bounds = CGRectMake(0, 0, size, size);
    hole.position = center;
    hole.cornerRadius = size / 2;
    hole.backgroundColor = UIColor.blackColor.CGColor;
    hole.borderWidth = 2.5;
    hole.borderColor = accent.CGColor;
    hole.shadowColor = accent.CGColor;
    hole.shadowOpacity = 1;
    hole.shadowRadius = 12;
    hole.shadowOffset = CGSizeZero;
    [stage addSublayer:hole];
    run(hole, @[frames(@"transform.scale", @[@0.05, @1, @1.1, @1.25, @0.01], NO), frames(@"opacity", @[@1, @1], NO)], 0.92, 0,
        kCAMediaTimingFunctionEaseInEaseOut);
}

// Colored bars that flash beside the torn text.
static void addTears(CALayer *stage, CGRect r, CGFloat power) {
    NSArray<UIColor *> *colors = @[UIColor.cyanColor, UIColor.magentaColor, UIColor.whiteColor];
    for (NSInteger i = 0; i < 7; i++) {
        CALayer *bar = [CALayer layer];
        bar.backgroundColor = [colors[i % 3] colorWithAlphaComponent:0.75].CGColor;
        bar.bounds = CGRectMake(0, 0, between(0.12, 0.5) * r.size.width, between(1.5, 4));
        bar.position = CGPointMake(between(CGRectGetMinX(r), CGRectGetMaxX(r)), between(CGRectGetMinY(r), CGRectGetMaxY(r)));
        [stage addSublayer:bar];
        NSMutableArray *moves = [NSMutableArray new], *fades = [NSMutableArray new];
        for (NSInteger k = 0; k < 9; k++) {
            [moves addObject:@(bar.position.x + between(-26, 26) * power)];
            [fades addObject:@(arc4random_uniform(2))];
        }
        run(bar, @[frames(@"position.x", moves, YES), frames(@"opacity", fades, YES)], 0.48, 0, kCAMediaTimingFunctionLinear);
    }
}

// Blots that soak through the words, some with a drip.
static void addBlots(CALayer *stage, CGRect r, NSInteger count, UIColor *ink, CGFloat power) {
    for (NSInteger i = 0; i < count; i++) {
        CGFloat size = r.size.height * between(0.45, 0.95) * (0.75 + 0.25 * power);
        CGPoint at = CGPointMake(r.origin.x + r.size.width * (i + between(0.2, 0.8)) / count, CGRectGetMidY(r) + between(-0.2, 0.2) * r.size.height);
        BOOL drip = arc4random_uniform(3) == 0;
        for (NSInteger part = 0; part < (drip ? 2 : 1); part++) {
            CALayer *blot = [CALayer layer];
            blot.backgroundColor = ink.CGColor;
            blot.bounds = part ? CGRectMake(0, 0, size * 0.2, size * between(1, 2) * power) : CGRectMake(0, 0, size, size * between(0.8, 1));
            blot.cornerRadius = MIN(blot.bounds.size.width, blot.bounds.size.height) / 2;
            blot.anchorPoint = CGPointMake(0.5, part ? 0 : 0.5);
            blot.position = at;
            [stage addSublayer:blot];
            NSArray *grow = part ? @[@0.05, @0.3, @0.8, @1, @1] : @[@0.1, @1.15, @1, @1.05, @1.1];
            run(blot, @[frames(part ? @"transform.scale.y" : @"transform.scale", grow, NO), frames(@"opacity", @[@0.95, @0.95, @0.9, @0.5, @0], NO)],
                between(0.75, 1), between(0, 0.12), kCAMediaTimingFunctionEaseOut);
        }
    }
}

// Shows the text in ever larger blocks.
static BOOL addPixels(UIWindow *window, CALayer *stage, NSArray<NSValue *> *rects) {
    CGRect all = CGRectNull;
    for (NSValue *value in rects) all = CGRectUnion(all, value.CGRectValue);
    all = CGRectIntegral(all);
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 1;
    __block BOOL drawn = NO;
    CGRect whole = CGRectMake(-all.origin.x, -all.origin.y, window.bounds.size.width, window.bounds.size.height);
    // One picture for every line: drawing the window is the slow part.
    UIImage *picture = [[[UIGraphicsImageRenderer alloc] initWithSize:all.size format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        drawn = [window drawViewHierarchyInRect:whole afterScreenUpdates:NO];
    }];
    if (!drawn) return NO;
    for (NSValue *value in rects) {
        CGRect r = value.CGRectValue;
        NSMutableArray *steps = [NSMutableArray new];
        for (NSNumber *cell in @[@2, @4, @7, @11]) {
            CGSize size = CGSizeMake(MAX(1, round(r.size.width / cell.doubleValue)), MAX(1, round(r.size.height / cell.doubleValue)));
            UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
                CGFloat x = size.width / r.size.width, y = size.height / r.size.height;
                [picture drawInRect:CGRectMake((all.origin.x - r.origin.x) * x, (all.origin.y - r.origin.y) * y, all.size.width * x, all.size.height * y)];
            }];
            [steps addObject:(__bridge id)small.CGImage];
        }
        CALayer *blocks = [CALayer layer];
        blocks.frame = r;
        blocks.magnificationFilter = kCAFilterNearest;
        [stage addSublayer:blocks];
        run(blocks, @[frames(@"contents", steps, YES), frames(@"opacity", @[@1, @1, @1, @1, @0.5, @0], NO)], 0.62, 0, kCAMediaTimingFunctionLinear);
    }
    return YES;
}

static UIView *makeStage(UIWindow *window) {
    UIView *stage = [[UIView alloc] initWithFrame:window.bounds];
    stage.userInteractionEnabled = NO;
    stage.accessibilityElementsHidden = YES;
    stage.layer.zPosition = 10000;
    return stage;
}

USDEffect USDPickEffect(USDEffect effect) {
    static USDEffect last = USDEffectSurprise;
    if (effect != USDEffectSurprise) return effect;
    USDEffect pick;
    do pick = (USDEffect)arc4random_uniform(USDEffectCount); while (pick == USDEffectSurprise || pick == last);
    return last = pick;
}

#pragma mark - Combo

static NSUInteger gCombo;
static CFTimeInterval gComboTime;

NSUInteger USDComboHit(void) {
    CFTimeInterval now = CACurrentMediaTime();
    gCombo = USDComboAfter(gCombo, now - gComboTime);
    gComboTime = now;
    return gCombo;
}

void USDComboReset(void) {
    gCombo = 0;
    gComboTime = 0;
}

static void showCombo(UIWindow *window, CGRect last, NSUInteger combo, UIColor *accent) {
    static __weak UILabel *old;
    [old removeFromSuperview];
    UILabel *badge = [UILabel new];
    old = badge;
    CGFloat size = MIN(58, 26 + combo * 4);
    UIFont *heavy = [UIFont systemFontOfSize:size weight:UIFontWeightBlack];
    UIFontDescriptor *rounded = [heavy.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    badge.font = rounded ? [UIFont fontWithDescriptor:rounded size:size] : heavy;
    badge.text = [NSString stringWithFormat:@"x%lu", (unsigned long)combo];
    badge.textColor = accent;
    badge.layer.shadowColor = accent.CGColor;
    badge.layer.shadowOpacity = 0.7;
    badge.layer.shadowRadius = 4 + MIN(combo, 10);
    badge.layer.shadowOffset = CGSizeZero;
    badge.layer.zPosition = 10001;
    badge.userInteractionEnabled = NO;
    badge.accessibilityElementsHidden = YES;
    [badge sizeToFit];
    CGFloat halfW = badge.bounds.size.width / 2 + 14, halfH = badge.bounds.size.height / 2;
    CGFloat y = CGRectGetMinY(last) - halfH - 6, top = window.safeAreaInsets.top + halfH;
    if (y < top) y = CGRectGetMaxY(last) + halfH + 6; // no room above the text
    badge.center = CGPointMake(MIN(window.bounds.size.width - halfW, MAX(halfW, CGRectGetMaxX(last))), y);
    [window addSubview:badge];
    CGAffineTransform tilt = CGAffineTransformMakeRotation(-0.12);
    badge.transform = CGAffineTransformScale(tilt, 0.2, 0.2);
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.42 initialSpringVelocity:0 options:0
                     animations:^{ badge.transform = tilt; } completion:nil];
    [UIView animateWithDuration:0.35 delay:0.75 options:UIViewAnimationOptionCurveEaseIn animations:^{
        badge.alpha = 0;
        badge.center = CGPointMake(badge.center.x, badge.center.y - 22);
    } completion:^(BOOL done) { [badge removeFromSuperview]; }];
}

#pragma mark - Play

void USDPlayRemoval(UIWindow *window, NSArray<NSValue *> *rects, USDEffect effect, UIColor *accent, CGPoint target, NSUInteger combo) {
    if (!window || UIAccessibilityIsReduceMotionEnabled()) return;
    NSMutableArray<NSValue *> *seen = [NSMutableArray new];
    CGFloat total = 0;
    CGRect all = CGRectNull;
    for (NSValue *value in rects) {
        CGRect r = CGRectIntersection(value.CGRectValue, window.bounds);
        if (CGRectIsEmpty(r)) continue;
        [seen addObject:[NSValue valueWithCGRect:r]];
        total += r.size.width;
        all = CGRectUnion(all, r);
    }
    if (total < 1) return;
    effect = USDPickEffect(effect);
    accent = [accent resolvedColorWithTraitCollection:window.traitCollection];
    CGFloat power = 1 + MIN(MAX(combo, 1) - 1, 8) * 0.15;

    // Pictures show the last frame drawn, so they cannot contain the new stage.
    UIView *stage = makeStage(window);
    [window addSubview:stage];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [CATransaction setCompletionBlock:^{ [stage removeFromSuperview]; }];

    // Pictures cost more than dots, so a long removal gets larger tiles.
    CGFloat tile = 0, rows = 1;
    if (effect == USDEffectVacuum) tile = MAX(16, total / 40);
    else if (effect == USDEffectShatter) tile = MAX(13, total / 28), rows = 2;
    else if (effect == USDEffectBlackHole) tile = MAX(14, total / 28), rows = 2;
    else if (effect == USDEffectMelt) tile = MAX(7, total / 56);
    else if (effect == USDEffectGlitch) tile = 10000, rows = seen.count > 6 ? 3 : 6;
    BOOL done = YES;
    if (effect == USDEffectBlackHole) {
        target = CGPointMake(CGRectGetMidX(all), CGRectGetMidY(all));
        addHole(stage.layer, target, accent, power);
    }
    if (tile > 0) {
        for (NSValue *value in seen) {
            CGRect r = value.CGRectValue;
            done = done && addTiles(window, stage, r, CGSizeMake(tile, r.size.height / rows), effect, target, power);
            if (done && effect == USDEffectGlitch) addTears(stage.layer, r, power);
        }
    } else if (effect == USDEffectPixelate) {
        done = addPixels(window, stage.layer, seen);
    }
    if (!done) {
        for (CALayer *layer in [stage.layer.sublayers copy]) [layer removeFromSuperlayer];
        effect = USDEffectDust;
        tile = 0;
    }
    if (tile == 0) {
        UIColor *text = [UIColor.labelColor resolvedColorWithTraitCollection:window.traitCollection];
        NSArray<UIColor *> *colors = @[accent, accent, text];
        if (effect == USDEffectBurn) colors = @[UIColor.systemOrangeColor, UIColor.systemYellowColor, UIColor.systemRedColor, UIColor.systemOrangeColor];
        else if (effect == USDEffectConfetti) colors = @[UIColor.systemRedColor, UIColor.systemBlueColor, UIColor.systemGreenColor,
                                                         UIColor.systemYellowColor, UIColor.systemPinkColor, UIColor.systemPurpleColor];
        else if (effect == USDEffectInk) colors = @[accent];
        // Enough to read as the words, few enough to stay smooth.
        CGFloat pieces = effect == USDEffectConfetti ? MIN(110, MAX(18, total * 0.4))
                       : effect == USDEffectInk || effect == USDEffectPixelate ? MIN(90, MAX(16, total * 0.3)) : MIN(220, MAX(28, total * 0.9));
        pieces = MIN(300, pieces * power);
        for (NSValue *value in seen) {
            CGRect r = value.CGRectValue;
            CGFloat share = r.size.width / total;
            if (effect == USDEffectInk) addBlots(stage.layer, r, MAX(1, lround(MIN(34, total / 13) * share)), accent, power);
            addBits(stage.layer, r, MAX(1, lround(pieces * share)), effect, colors, power);
        }
    }
    [CATransaction commit];
    if (combo > 1) showCombo(window, seen.lastObject.CGRectValue, combo, accent);
}

void USDPlayRestore(UIWindow *window, NSArray<NSValue *> *rects, UIColor *accent) {
    if (!window || !rects.count || UIAccessibilityIsReduceMotionEnabled()) return;
    UIView *stage = makeStage(window);
    [window addSubview:stage];
    [rects enumerateObjectsUsingBlock:^(NSValue *value, NSUInteger i, BOOL *stop) {
        UIView *glow = [[UIView alloc] initWithFrame:CGRectInset(value.CGRectValue, -3, -1)];
        glow.backgroundColor = accent;
        glow.alpha = 0.5;
        glow.layer.cornerRadius = 6;
        glow.transform = CGAffineTransformMakeScale(0.9, 1.25);
        [stage addSubview:glow];
        [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0 options:0
                         animations:^{ glow.transform = CGAffineTransformIdentity; } completion:nil];
    }];
    [UIView animateWithDuration:0.45 delay:0.2 options:UIViewAnimationOptionCurveEaseIn
                     animations:^{ stage.alpha = 0; } completion:^(BOOL done) { [stage removeFromSuperview]; }];
}
