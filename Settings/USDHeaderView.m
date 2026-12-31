#import "USDHeaderView.h"
#import "USDSettings.h"

static NSString *const kSentence = @"Wow that's an amazing keyboard";
static const CGFloat kKeyWidth = 50, kRulerHeight = 44;

static CGFloat petRoom(USDPrefs prefs) {
    return prefs.pet == USDPetNone ? 0 : 22;
}

CGFloat USDHeaderHeight(void) {
    return 252 + petRoom(USDStoredPrefs());
}

static UIImage *picture(Class owner, NSString *name) {
    return [UIImage imageNamed:name inBundle:[NSBundle bundleForClass:owner] compatibleWithTraitCollection:nil];
}

static UILabel *makeLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = font;
    l.textColor = color;
    return l;
}

@interface USDHeaderView () <UIGestureRecognizerDelegate>
@end

@implementation USDHeaderView {
    UIView *_card, *_field;
    CAGradientLayer *_background;
    UIImageView *_logo;
    UILabel *_title, *_subtitle, *_version, *_text, *_hint;
    USDRulerView *_ruler;
    USDPrefs _prefs;
    NSUInteger _marked;
    BOOL _dragging, _refilling;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _card = [UIView new];
    _card.clipsToBounds = YES;
    _card.layer.cornerRadius = 26;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.overrideUserInterfaceStyle = UIUserInterfaceStyleDark; // the card is dark in both modes
    [self addSubview:_card];

    _background = [CAGradientLayer layer];
    _background.startPoint = CGPointZero;
    _background.endPoint = CGPointMake(1, 1);
    [_card.layer addSublayer:_background];

    _logo = [[UIImageView alloc] initWithImage:picture(self.class, @"logo")];
    _logo.layer.cornerRadius = 13;
    _logo.layer.cornerCurve = kCACornerCurveContinuous;
    _logo.clipsToBounds = YES;

    UIFont *heavy = [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy];
    UIFontDescriptor *rounded = [heavy.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    _title = makeLabel(@"Unsaid", rounded ? [UIFont fontWithDescriptor:rounded size:30] : heavy, UIColor.whiteColor);
    _subtitle = makeLabel(@"Slide to take it back.", [UIFont systemFontOfSize:14 weight:UIFontWeightMedium], [UIColor colorWithWhite:1 alpha:0.75]);
    NSString *version = [[NSBundle bundleForClass:self.class] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    _version = makeLabel([@"v" stringByAppendingString:version ?: @"?"], [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _version.textAlignment = NSTextAlignmentCenter;
    _version.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _version.layer.cornerRadius = 12;
    _version.clipsToBounds = YES;

    _field = [UIView new];
    _field.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    _field.layer.cornerRadius = 14;
    _field.layer.cornerCurve = kCACornerCurveContinuous;
    _text = [UILabel new];
    _text.adjustsFontSizeToFitWidth = YES;
    _text.minimumScaleFactor = 0.6;
    [_field addSubview:_text];
    _hint = makeLabel(@"Try it: drag the key to the left", [UIFont systemFontOfSize:12 weight:UIFontWeightMedium], [UIColor colorWithWhite:1 alpha:0.6]);
    _hint.textAlignment = NSTextAlignmentCenter;
    for (UIView *v in @[_logo, _title, _subtitle, _version, _field, _hint]) [_card addSubview:v];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    pan.delegate = self;
    [_card addGestureRecognizer:pan];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:USDSettingsChanged object:nil];
    [self refresh];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _card.frame = CGRectInset(self.bounds, 16, 10);
    CGFloat w = _card.bounds.size.width;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _background.frame = _card.bounds;
    [CATransaction commit];
    _logo.frame = CGRectMake(18, 18, 56, 56);
    _title.frame = CGRectMake(86, 16, w - 86 - 76, 36);
    _subtitle.frame = CGRectMake(86, 52, w - 86 - 18, 20);
    _version.frame = CGRectMake(w - 18 - 54, 22, 54, 24);
    _field.frame = CGRectMake(18, 90, w - 36, 44);
    _text.frame = CGRectInset(_field.bounds, 14, 0);
    _hint.frame = CGRectMake(18, 200 + petRoom(_prefs), w - 36, 18);
    if (_ruler.frame.size.width != w - 36) [self makeRuler];
}

- (void)makeRuler {
    [_ruler removeFromSuperview];
    CGFloat w = _card.bounds.size.width - 36;
    if (w < 100) return;
    _ruler = [[USDRulerView alloc] initWithFrame:CGRectMake(18, 146 + petRoom(_prefs), w, kRulerHeight)
                                       thumbSize:CGSizeMake(kKeyWidth, kRulerHeight) prefs:_prefs];
    _ruler.thumbX = w;
    [_card addSubview:_ruler];
}

- (void)refresh {
    _prefs = USDStoredPrefs();
    UIColor *accent = [USDAccentColor(_prefs) resolvedColorWithTraitCollection:
        [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark]];
    CGFloat h, s, b, a;
    [accent getHue:&h saturation:&s brightness:&b alpha:&a];
    CGFloat vivid = MIN(1, s * 2); // a gray pick gives a gray card
    _background.colors = @[(id)[UIColor colorWithHue:h saturation:0.85 * vivid brightness:0.62 alpha:1].CGColor,
                           (id)[UIColor colorWithHue:h saturation:0.85 * vivid brightness:0.26 alpha:1].CGColor,
                           (id)[UIColor colorWithHue:h saturation:0.6 * vivid brightness:0.09 alpha:1].CGColor];
    [self setNeedsLayout];
    if (_dragging || _refilling) return;
    [self makeRuler];
    [self showMarked:0];
}

- (void)showMarked:(NSUInteger)count {
    _marked = MIN(count, kSentence.length);
    NSRange range = NSMakeRange(kSentence.length - _marked, _marked);
    _text.attributedText = USDMarked(kSentence, range, _prefs, [UIFont systemFontOfSize:17], UIColor.whiteColor);
    [_ruler showCount:_marked];
}

// Up and down still scrolls the page.
- (BOOL)gestureRecognizerShouldBegin:(UIPanGestureRecognizer *)pan {
    if (_refilling || [pan locationInView:_card].y < 136) return NO;
    CGPoint v = [pan velocityInView:_card];
    return v.x < 0 && fabs(v.x) > fabs(v.y);
}

// The marked end of the sentence, in window coordinates. The label may have shrunk to fit.
- (void)crumbleMarked:(USDEffect)effect {
    if (!_prefs.crumble || !_marked) return;
    NSDictionary *font = @{NSFontAttributeName: [UIFont systemFontOfSize:17]};
    CGSize all = [kSentence sizeWithAttributes:font];
    CGFloat kept = [[kSentence substringToIndex:kSentence.length - _marked] sizeWithAttributes:font].width;
    CGFloat scale = MIN(1, _text.bounds.size.width / all.width), height = all.height * scale;
    CGRect rect = CGRectMake(kept * scale, (_text.bounds.size.height - height) / 2, (all.width - kept) * scale, height);
    CGPoint target = [_ruler convertPoint:CGPointMake(_ruler.bounds.size.width - kKeyWidth / 2, kRulerHeight / 2) toView:nil];
    USDPlayRemoval(self.window, @[[NSValue valueWithCGRect:[_text convertRect:rect toView:nil]]], effect, USDAccentColor(_prefs), target,
                   _prefs.combo && _marked > 1 ? USDComboHit() : 1);
}

- (void)dragged:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) _dragging = YES;
    if (pan.state == UIGestureRecognizerStateBegan || pan.state == UIGestureRecognizerStateChanged) {
        CGFloat travel = MAX(0, -[pan translationInView:_card].x);
        _ruler.thumbX = _ruler.bounds.size.width - kKeyWidth / 2 - travel;
        NSUInteger count = MIN(kSentence.length, (NSUInteger)(travel / _prefs.sensitivity));
        if (count == _marked) return;
        if (_prefs.haptics) [[UISelectionFeedbackGenerator new] selectionChanged];
        if (_prefs.sounds) USDPlay(USDSoundTick, _prefs.pack);
        [self showMarked:count];
        return;
    }
    _dragging = NO;
    NSUInteger kept = kSentence.length - (pan.state == UIGestureRecognizerStateEnded ? _marked : 0);
    BOOL removed = kept < kSentence.length;
    if (removed) {
        USDEffect effect = USDPickEffect(_prefs.effect);
        USDPlayRemoved(_prefs, effect);
        [self crumbleMarked:effect];
    }
    if (removed && _prefs.haptics) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    _text.attributedText = USDMarked([kSentence substringToIndex:kept], NSMakeRange(0, 0), _prefs, [UIFont systemFontOfSize:17], UIColor.whiteColor);
    [_ruler showCount:0];
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:0 animations:^{
        self->_ruler.thumbX = self->_ruler.bounds.size.width;
    } completion:nil];
    if (!removed) return;
    _refilling = YES; // the sentence comes back for another try
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_refilling = NO;
        [UIView transitionWithView:self->_text duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{ [self refresh]; } completion:nil];
    });
}

@end

@implementation USDCreditView {
    UIImageView *_avatar;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _avatar = [[UIImageView alloc] initWithImage:picture(self.class, @"avatar")];
    _avatar.contentMode = UIViewContentModeScaleAspectFill;
    _avatar.clipsToBounds = YES;
    _avatar.layer.cornerRadius = 24;
    _avatar.layer.borderWidth = 2;
    [_avatar.widthAnchor constraintEqualToConstant:48].active = YES;
    [_avatar.heightAnchor constraintEqualToConstant:48].active = YES;
    UILabel *name = makeLabel(@"Made By Billie", [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold], UIColor.labelColor);

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_avatar, name]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:row];
    [row.centerXAnchor constraintEqualToAnchor:self.centerXAnchor].active = YES;
    [row.centerYAnchor constraintEqualToAnchor:self.centerYAnchor].active = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:USDSettingsChanged object:nil];
    [self refresh];
    return self;
}

- (void)refresh { _avatar.layer.borderColor = USDAccent().CGColor; }

@end
