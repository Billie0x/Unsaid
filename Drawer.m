#import "Drawer.h"

static const CGFloat kRow = 52, kTitle = 46;

@implementation USDDrawer {
    UIView *_card;
    void (^_pick)(NSUInteger);
    BOOL _closing;
}

+ (instancetype)showIn:(UIWindow *)window texts:(NSArray<NSString *> *)texts bottom:(CGFloat)bottom
                accent:(UIColor *)accent pick:(void (^)(NSUInteger row))pick {
    USDDrawer *drawer = [[self alloc] initWithFrame:window.bounds];
    drawer->_pick = [pick copy];
    drawer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    drawer.layer.zPosition = 10002;
    [drawer buildWith:texts bottom:bottom safe:window.safeAreaInsets accent:accent];
    [window addSubview:drawer];
    [drawer open];
    return drawer;
}

- (void)buildWith:(NSArray<NSString *> *)texts bottom:(CGFloat)bottom safe:(UIEdgeInsets)safe accent:(UIColor *)accent {
    // A tap beside the card closes it.
    UIButton *outside = [UIButton buttonWithType:UIButtonTypeCustom];
    outside.frame = self.bounds;
    outside.autoresizingMask = self.autoresizingMask;
    outside.accessibilityLabel = @"Close Trash Drawer";
    [outside addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:outside];

    CGFloat width = MIN(420, self.bounds.size.width - safe.left - safe.right - 20);
    CGFloat room = bottom - 8 - safe.top - 8 - kTitle;
    CGFloat list = texts.count ? MIN(texts.count * kRow, MAX(kRow, MIN(room, kRow * 5.5))) : kRow; // half a row shows there is more
    CGFloat height = kTitle + list + 6;
    _card = [[UIView alloc] initWithFrame:CGRectMake(self.bounds.size.width - safe.right - 10 - width, bottom - 8 - height, width, height)];
    _card.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
    _card.layer.shadowColor = UIColor.blackColor.CGColor;
    _card.layer.shadowOpacity = 0.28;
    _card.layer.shadowRadius = 22;
    _card.layer.shadowOffset = CGSizeMake(0, 8);
    [self addSubview:_card];
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterial]];
    blur.frame = _card.bounds;
    blur.layer.cornerRadius = 24;
    blur.layer.cornerCurve = kCACornerCurveContinuous;
    blur.clipsToBounds = YES;
    [_card addSubview:blur];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"trash.fill"]];
    icon.tintColor = accent;
    icon.contentMode = UIViewContentModeCenter;
    icon.frame = CGRectMake(14, 4, 26, kTitle - 4);
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(46, 4, width - 60, kTitle - 4)];
    title.text = @"Trash Drawer";
    title.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    [blur.contentView addSubview:icon];
    [blur.contentView addSubview:title];

    if (!texts.count) {
        title.text = @"Nothing Here Yet";
        UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(16, kTitle - 6, width - 32, kRow)];
        hint.text = @"Text you delete in this app shows up here until you leave it.";
        hint.font = [UIFont systemFontOfSize:14];
        hint.textColor = UIColor.secondaryLabelColor;
        hint.numberOfLines = 2;
        [blur.contentView addSubview:hint];
        return;
    }
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, kTitle, width, list)];
    scroll.contentSize = CGSizeMake(width, texts.count * kRow);
    scroll.alwaysBounceVertical = NO;
    [blur.contentView addSubview:scroll];
    [texts enumerateObjectsUsingBlock:^(NSString *text, NSUInteger i, BOOL *stop) {
        [scroll addSubview:[self rowFor:text at:i width:width accent:accent]];
    }];
}

- (UIButton *)rowFor:(NSString *)text at:(NSUInteger)i width:(CGFloat)width accent:(UIColor *)accent {
    UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
    row.frame = CGRectMake(8, i * kRow + 2, width - 16, kRow - 4);
    row.tag = i;
    row.layer.cornerRadius = 14;
    row.layer.cornerCurve = kCACornerCurveContinuous;
    row.backgroundColor = UIColor.tertiarySystemFillColor;
    NSString *line = [[[text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "]
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, width - 16 - 14 - 84, kRow - 4)];
    label.text = line.length ? [line substringToIndex:MIN(line.length, 200)] : @"Space";
    label.textColor = line.length ? UIColor.labelColor : UIColor.secondaryLabelColor;
    label.font = [UIFont systemFontOfSize:16];
    [row addSubview:label];
    __block NSUInteger letters = 0;
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByComposedCharacterSequences | NSStringEnumerationSubstringNotRequired
                          usingBlock:^(NSString *s, NSRange a, NSRange b, BOOL *stop) { letters++; }];
    UILabel *count = [[UILabel alloc] initWithFrame:CGRectMake(width - 16 - 80, 0, 42, kRow - 4)];
    count.text = @(letters).stringValue;
    count.textAlignment = NSTextAlignmentRight;
    count.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    count.textColor = UIColor.secondaryLabelColor;
    [row addSubview:count];
    UIImageView *arrow = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.uturn.backward"]];
    arrow.tintColor = accent;
    arrow.contentMode = UIViewContentModeCenter;
    arrow.frame = CGRectMake(width - 16 - 36, 0, 30, kRow - 4);
    [row addSubview:arrow];
    row.accessibilityLabel = label.text;
    row.accessibilityHint = @"Puts this text back at the cursor";
    [row addTarget:self action:@selector(picked:) forControlEvents:UIControlEventTouchUpInside];
    return row;
}

- (void)picked:(UIButton *)row {
    if (_closing) return;
    void (^pick)(NSUInteger) = _pick;
    [self close];
    if (pick) pick(row.tag);
}

// It grows out of the corner where backspace is.
- (void)open {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    CGSize size = _card.bounds.size;
    _card.alpha = 0;
    _card.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.3, 0.3), CGAffineTransformMakeTranslation(size.width * 0.35, size.height * 0.35));
    [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.74 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_card.alpha = 1;
        self->_card.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)close {
    if (_closing) return;
    _closing = YES;
    _pick = nil;
    self.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_card.alpha = 0;
        self->_card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    } completion:^(BOOL done) { [self removeFromSuperview]; }];
}

@end
