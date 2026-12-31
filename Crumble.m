#import "Crumble.h"

static CGFloat between(CGFloat a, CGFloat b) {
    return a + (b - a) * (arc4random_uniform(10001) / 10000.0);
}

// Moves one piece along a curve while it fades. The layer is left where it ends, invisible.
static void fly(CALayer *piece, CGPoint from, CGPoint bend, CGPoint to, CGFloat scale, CGFloat turn,
                NSArray *fades, CFTimeInterval duration, CFTimeInterval delay, CAMediaTimingFunctionName timing) {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:from];
    [path addQuadCurveToPoint:to controlPoint:bend];
    CAKeyframeAnimation *move = [CAKeyframeAnimation animationWithKeyPath:@"position"];
    move.path = path.CGPath;
    CAKeyframeAnimation *fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    fade.values = fades;
    CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    spin.fromValue = @0;
    spin.toValue = @(turn);
    CABasicAnimation *resize = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    resize.fromValue = @1;
    resize.toValue = @(scale);
    CAAnimationGroup *all = [CAAnimationGroup animation];
    all.animations = @[move, fade, spin, resize];
    all.duration = duration;
    all.beginTime = [piece convertTime:CACurrentMediaTime() fromLayer:nil] + delay;
    all.fillMode = kCAFillModeBackwards;
    all.timingFunction = [CAMediaTimingFunction functionWithName:timing];
    piece.position = to;
    piece.opacity = 0;
    [piece addAnimation:all forKey:nil];
}

// Small loose bits: dust, embers or confetti.
static void addBits(CALayer *cloud, CGRect r, NSInteger count, USDEffect effect, NSArray<UIColor *> *colors) {
    for (NSInteger i = 0; i < count; i++) {
        CGPoint from = CGPointMake(between(CGRectGetMinX(r), CGRectGetMaxX(r)),
                                   CGRectGetMidY(r) + between(-0.32, 0.32) * r.size.height);
        CALayer *bit = [CALayer layer];
        bit.backgroundColor = colors[arc4random_uniform((uint32_t)colors.count)].CGColor;
        [cloud addSublayer:bit];
        CGFloat size = between(1.8, 4.2);
        bit.bounds = CGRectMake(0, 0, size, size);
        bit.cornerRadius = size * 0.25;
        if (effect == USDEffectBurn) {
            bit.cornerRadius = size / 2;
            CGPoint to = CGPointMake(from.x + between(-22, 22), from.y - between(26, 92));
            fly(bit, from, CGPointMake(from.x + between(-26, 26), from.y - between(10, 40)), to, 0.2, 0,
                @[@1, @0.7, @1, @0.5, @0], between(0.5, 1.05), between(0, 0.18), kCAMediaTimingFunctionEaseOut);
        } else if (effect == USDEffectConfetti) {
            bit.bounds = CGRectMake(0, 0, between(3, 5), between(5, 9));
            bit.cornerRadius = 1;
            CGFloat side = between(-60, 60);
            fly(bit, from, CGPointMake(from.x + side * 0.6, from.y - between(50, 120)), CGPointMake(from.x + side, from.y + between(20, 100)),
                0.8, between(-9, 9), @[@1, @1, @1, @0], between(0.7, 1.15), 0, kCAMediaTimingFunctionEaseOut);
        } else {
            // Dust blows back the way the finger came from.
            fly(bit, from, CGPointMake(from.x + between(4, 34), from.y - between(8, 34)), CGPointMake(from.x + between(14, 74), from.y + between(6, 58)),
                0.3, between(-4, 4), @[@1, @0.9, @0], between(0.45, 0.9), 0, kCAMediaTimingFunctionEaseOut);
        }
    }
}

// Cuts a picture of the text into tiles and moves those.
static BOOL addTiles(UIWindow *window, UIView *stage, CGRect r, CGSize tile, USDEffect effect, CGPoint target) {
    NSInteger across = MAX(1, lround(r.size.width / tile.width)), down = MAX(1, lround(r.size.height / tile.height));
    CGFloat w = r.size.width / across, h = r.size.height / down;
    for (NSInteger x = 0; x < across; x++) for (NSInteger y = 0; y < down; y++) {
        CGRect part = CGRectMake(r.origin.x + x * w, r.origin.y + y * h, w, h);
        UIView *piece = [window resizableSnapshotViewFromRect:part afterScreenUpdates:NO withCapInsets:UIEdgeInsetsZero];
        if (!piece) return NO;
        piece.frame = part;
        [stage addSubview:piece];
        CGPoint from = CGPointMake(CGRectGetMidX(part), CGRectGetMidY(part));
        if (effect == USDEffectVacuum) {
            // The end nearest the cursor goes first, the rest follows like a string.
            CFTimeInterval delay = (across - 1 - x) * MIN(0.022, 0.3 / across);
            fly(piece.layer, from, CGPointMake(from.x + (target.x - from.x) * 0.55, from.y - 34), target, 0.08, between(0.4, 1.6),
                @[@1, @1, @0.9, @0.4], 0.42, delay, kCAMediaTimingFunctionEaseIn);
        } else {
            CGPoint to = CGPointMake(from.x + between(-34, 34), from.y + between(60, 150));
            fly(piece.layer, from, CGPointMake(from.x + between(-14, 14), from.y - between(6, 30)), to, 0.7, between(-2.4, 2.4),
                @[@1, @1, @0.7, @0], between(0.5, 0.85), between(0, 0.06), kCAMediaTimingFunctionEaseIn);
        }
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
    USDEffect pick = (USDEffect)arc4random_uniform(USDEffectSurprise);
    if (pick == last) pick = (USDEffect)((pick + 1) % USDEffectSurprise);
    return last = pick;
}

void USDPlayRemoval(UIWindow *window, NSArray<NSValue *> *rects, USDEffect effect, UIColor *accent, CGPoint target) {
    if (!window || UIAccessibilityIsReduceMotionEnabled()) return;
    NSMutableArray<NSValue *> *seen = [NSMutableArray new];
    CGFloat total = 0;
    for (NSValue *value in rects) {
        CGRect r = CGRectIntersection(value.CGRectValue, window.bounds);
        if (CGRectIsEmpty(r)) continue;
        [seen addObject:[NSValue valueWithCGRect:r]];
        total += r.size.width;
    }
    if (total < 1) return;
    effect = USDPickEffect(effect);

    // Pictures show the last frame drawn, so they cannot contain the new stage.
    UIView *stage = makeStage(window);
    [window addSubview:stage];
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [stage removeFromSuperview]; }];
    if (effect == USDEffectVacuum || effect == USDEffectShatter) {
        // Pictures cost more than dots, so a long removal gets larger tiles.
        BOOL done = YES;
        for (NSValue *value in seen) {
            CGRect r = value.CGRectValue;
            CGSize tile = effect == USDEffectVacuum ? CGSizeMake(MAX(16, total / 40), r.size.height)
                                                    : CGSizeMake(MAX(13, total / 28), r.size.height / 2);
            done = done && addTiles(window, stage, r, tile, effect, target);
        }
        if (!done) {
            for (UIView *piece in stage.subviews) [piece removeFromSuperview];
            effect = USDEffectDust;
        }
    }
    if (effect != USDEffectVacuum && effect != USDEffectShatter) {
        UITraitCollection *traits = window.traitCollection;
        NSArray<UIColor *> *colors;
        if (effect == USDEffectBurn) colors = @[UIColor.systemOrangeColor, UIColor.systemYellowColor, UIColor.systemRedColor, UIColor.systemOrangeColor];
        else if (effect == USDEffectConfetti) colors = @[UIColor.systemRedColor, UIColor.systemBlueColor, UIColor.systemGreenColor,
                                                         UIColor.systemYellowColor, UIColor.systemPinkColor, UIColor.systemPurpleColor];
        else colors = @[[accent resolvedColorWithTraitCollection:traits], [accent resolvedColorWithTraitCollection:traits],
                        [UIColor.labelColor resolvedColorWithTraitCollection:traits]];
        // Enough to read as the words, few enough to stay smooth.
        CGFloat pieces = effect == USDEffectConfetti ? MIN(110, MAX(18, total * 0.4)) : MIN(220, MAX(28, total * 0.9));
        for (NSValue *value in seen) {
            CGRect r = value.CGRectValue;
            addBits(stage.layer, r, MAX(1, lround(pieces * r.size.width / total)), effect, colors);
        }
    }
    [CATransaction commit];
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
