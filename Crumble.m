#import "Crumble.h"

static CGFloat between(CGFloat a, CGFloat b) {
    return a + (b - a) * (arc4random_uniform(10001) / 10000.0);
}

void USDCrumble(UIWindow *window, NSArray<NSValue *> *rects, UIColor *accent) {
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

    UITraitCollection *traits = window.traitCollection;
    NSArray<UIColor *> *colors = @[[accent resolvedColorWithTraitCollection:traits],
                                   [UIColor.labelColor resolvedColorWithTraitCollection:traits]];
    CALayer *cloud = [CALayer layer];
    cloud.frame = window.bounds;
    cloud.zPosition = 10000;
    [window.layer addSublayer:cloud];

    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [cloud removeFromSuperlayer]; }];
    CGFloat pieces = MIN(220, MAX(28, total * 0.9)); // enough to read as the words, few enough to stay smooth
    for (NSValue *value in seen) {
        CGRect r = value.CGRectValue;
        NSInteger count = MAX(1, lround(pieces * r.size.width / total));
        for (NSInteger i = 0; i < count; i++) {
            CGFloat size = between(1.8, 4.2);
            // Dust starts where the letters were and blows the way the finger came from.
            CGPoint from = CGPointMake(between(CGRectGetMinX(r), CGRectGetMaxX(r)),
                                       CGRectGetMidY(r) + between(-0.32, 0.32) * r.size.height);
            CGPoint to = CGPointMake(from.x + between(14, 74), from.y + between(6, 58));
            CALayer *piece = [CALayer layer];
            piece.bounds = CGRectMake(0, 0, size, size);
            piece.cornerRadius = size * 0.25;
            piece.position = to;
            piece.opacity = 0;
            piece.backgroundColor = colors[arc4random_uniform(3) == 0 ? 1 : 0].CGColor;
            [cloud addSublayer:piece];

            UIBezierPath *path = [UIBezierPath bezierPath];
            [path moveToPoint:from];
            [path addQuadCurveToPoint:to controlPoint:CGPointMake(from.x + between(4, 34), from.y - between(8, 34))];
            CAKeyframeAnimation *fly = [CAKeyframeAnimation animationWithKeyPath:@"position"];
            fly.path = path.CGPath;
            CAKeyframeAnimation *fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
            fade.values = @[@1, @0.9, @0];
            CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            spin.toValue = @(between(-4, 4));
            CABasicAnimation *shrink = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
            shrink.toValue = @0.3;
            CAAnimationGroup *all = [CAAnimationGroup animation];
            all.animations = @[fly, fade, spin, shrink];
            all.duration = between(0.45, 0.9);
            all.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            [piece addAnimation:all forKey:nil];
        }
    }
    [CATransaction commit];
}
