#import "Pet.h"

static const CGFloat kPixel = 2;                // points for each pixel of a pet
static const NSTimeInterval kBedtime = 1.1;     // still for this long: asleep
static const CFTimeInterval kBiteGap = 0.09;    // faster bites would only blur

typedef NS_ENUM(NSInteger, USDPetFrame) { USDPetRun, USDPetRunToo, USDPetBite, USDPetSleep, USDPetFrames };

// They all look to the left, the way the thumb goes.
// SPRITES BEGIN
static const char *const kCat[USDPetFrames][12] = {
    {
        ".k....k.........",
        "kok..kok.....kk.",
        "kookkook....kook",
        "kooooookkkkk.kok",
        "kokookooooooookk",
        "kokookooooooook.",
        "kpokkopoooooook.",
        "koooooooooooook.",
        ".kkkkoooooooook.",
        "..kokkok.kokkok.",
        "..kk..kk.kk..kk.",
    }, {
        ".k....k......kk.",
        "kok..kok....kook",
        "kookkook....kok.",
        "kooooookkkkk.kok",
        "kokookooooooookk",
        "kokookooooooook.",
        "kpokkopoooooook.",
        "koooooooooooook.",
        ".kkkkoooooooook.",
        "...kokk...kokk..",
        "....kk.....kk...",
    }, {
        ".k....k.........",
        "kok..kok.....kk.",
        "kookkook....kook",
        "kooooookkkkk.kok",
        "kokookooooooookk",
        "kokookooooooook.",
        "kkkkkkooooooook.",
        "ktttkoooooooook.",
        "kkkkkoooooooook.",
        "..kokkok.kokkok.",
        "..kk..kk.kk..kk.",
    }, {
        "................",
        "................",
        ".k....k.........",
        "kok..kok........",
        "kookkookkkkkk...",
        "koooooooooooook.",
        "koooooooooooook.",
        "kkkokkkooookkkkk",
        "kpokkopoookooook",
        "koooooooookkkkok",
        ".kkkkkkkkkkkkkk.",
    },
};

static const char *const kGhost[USDPetFrames][13] = {
    {
        "...kkkkkk...",
        "..kwwwwwwk..",
        ".kwwwwwwwwk.",
        "kwkkwwkkwwwk",
        "kwkkwwkkwwwk",
        "kpwwwwwwpwwk",
        "kwwwkkwwwwwk",
        "kwwwwwwwwwwk",
        "kwwwwwwwwwvk",
        "kwwwwwwwwvvk",
        "kwkwwkkwwkvk",
        ".k.kk..kk.k.",
    }, {
        "...kkkkkk...",
        "..kwwwwwwk..",
        ".kwwwwwwwwk.",
        "kwkkwwkkwwwk",
        "kwkkwwkkwwwk",
        "kpwwwwwwpwwk",
        "kwwwkkwwwwwk",
        "kwwwwwwwwwwk",
        "kwwwwwwwwwvk",
        "kwwwwwwwwvvk",
        "kwwkkwwkkwvk",
        ".kk..kk..kk.",
    }, {
        "...kkkkkk...",
        "..kwwwwwwk..",
        ".kwwwwwwwwk.",
        "kwkkwwkkwwwk",
        "kwkkwwkkwwwk",
        "kwwwwwwwwwwk",
        "kwkkkkwwwwwk",
        "kwkttkwwwwwk",
        "kwkkkkwwwwvk",
        "kwwwwwwwwvvk",
        "kwkwwkkwwkvk",
        ".k.kk..kk.k.",
    }, {
        "............",
        "............",
        "...kkkkkk...",
        "..kwwwwwwk..",
        ".kwwwwwwwwk.",
        "kwwwwwwwwwwk",
        "kkkkwkkkwwwk",
        "kpwwwwwwpwwk",
        "kwwwkkwwwwvk",
        "kwwwwwwwwvvk",
        "kwwwwwwwvvvk",
        ".kkkkkkkkkk.",
    },
};

static const char *const kSamurai[USDPetFrames][16] = {
    {
        "...g.....g......",
        "...gg...gg......",
        "....gkkkg.......",
        "...krrrrrk......",
        "..krrrrrrrk.....",
        ".kkkkkkkkkkk....",
        "..kssssssrrk....",
        "..kskssksrrk....",
        "..kskssksrrk....",
        "..kssssssrk.....",
        "bbbbgkkkkkkk....",
        "....krrgrrrk....",
        "....kgggggk.....",
        "....kdkkkdk.....",
        "...kk.....kk....",
    }, {
        "...g.....g......",
        "...gg...gg......",
        "....gkkkg.......",
        "...krrrrrk......",
        "..krrrrrrrk.....",
        ".kkkkkkkkkkk....",
        "..kssssssrrk....",
        "..kskssksrrk....",
        "..kskssksrrk....",
        "..kssssssrk.....",
        "bbbbgkkkkkkk....",
        "....krrgrrrk....",
        "....kgggggk.....",
        ".....kdkdk......",
        ".....kk.kk......",
    }, {
        "b..g.....g......",
        "bb.gg...gg......",
        ".bb.gkkkg.......",
        ".bbkrrrrrk......",
        "..krrrrrrrk.....",
        ".kkkkkkkkkkk....",
        "..kssssssrrk....",
        "..kskssksrrk....",
        "..kskssksrrk....",
        "..kskkkssrk.....",
        "...gkkkkkkkk....",
        "....krrgrrrk....",
        "....kgggggk.....",
        "....kdkkkdk.....",
        "...kk.....kk....",
    }, {
        "................",
        "................",
        "...g.....g......",
        "...gg...gg......",
        "....gkkkg.......",
        "...krrrrrk......",
        "..krrrrrrrk.....",
        ".kkkkkkkkkkk....",
        "..kssssssrrk....",
        "..kkkskkkrrk....",
        "..kssssssrrk....",
        "..kskkkssrk.....",
        "...kkkkkkkkk....",
        "..krrrgrrrrrk...",
        "..kkkkkkkkkkk...",
    },
};
// SPRITES END

static uint32_t pixelColor(char c) {
    switch (c) {
        case 'k': return 0x1B1420; // outline
        case 'w': return 0xFFFFFF;
        case 'v': return 0xCFD3EE; // the ghost's shadow
        case 'o': return 0xFF9F43;
        case 'p': return 0xFF8FA3;
        case 't': return 0xE5484D; // mouth
        case 'g': return 0xF2C14E;
        case 's': return 0xFFD9B3;
        case 'b': return 0xE8EDF4; // blade
        case 'd': return 0x3A3F55;
        case 'm': return 0x8E5BE8; // the boss
        default: return 0;
    }
}

UIImage *USDPixelImage(const char *const *rows, UIColor *accent) {
    NSInteger high = 0, wide = strlen(rows[0]);
    while (rows[high]) high++;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 1;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(wide, high) format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        for (NSInteger y = 0; y < high; y++) for (NSInteger x = 0; x < wide; x++) {
            char c = rows[y][x];
            if (c == '.') continue;
            uint32_t rgb = pixelColor(c);
            [c == 'r' ? accent : [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1] setFill];
            UIRectFill(CGRectMake(x, y, 1, 1));
        }
    }];
}

@implementation USDPetView {
    NSArray<UIImage *> *_frames;
    CGFloat _walked, _lastX;
    BOOL _placed;
    CFTimeInterval _ate;
}

- (instancetype)initWithPet:(USDPet)pet accent:(UIColor *)accent {
    NSMutableArray<UIImage *> *frames = [NSMutableArray new];
    for (NSInteger i = 0; i < USDPetFrames; i++)
        [frames addObject:USDPixelImage(pet == USDPetGhost ? kGhost[i] : pet == USDPetSamurai ? kSamurai[i] : kCat[i], accent)];
    CGSize size = frames[0].size;
    if (!(self = [super initWithFrame:CGRectMake(0, 0, size.width * kPixel, size.height * kPixel)])) return nil;
    _frames = frames;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    self.layer.magnificationFilter = kCAFilterNearest; // keep the pixels sharp
    self.layer.shadowOpacity = 0.25;
    self.layer.shadowRadius = 2;
    self.layer.shadowOffset = CGSizeMake(0, 1);
    [self show:USDPetRun];
    return self;
}

- (void)show:(USDPetFrame)frame {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.layer.contents = (__bridge id)_frames[frame].CGImage;
    [CATransaction commit];
}

- (void)goTo:(CGPoint)center {
    CGFloat dx = _placed ? center.x - _lastX : 0;
    BOOL first = !_placed;
    _placed = YES;
    _lastX = center.x;
    self.center = center;
    if (first) [self wake];
    if (fabs(dx) < 0.5) return;
    [self wake];
    _walked += fabs(dx);
    if (fabs(dx) > 1) self.transform = dx > 0 ? CGAffineTransformMakeScale(-1, 1) : CGAffineTransformIdentity;
    if (CACurrentMediaTime() - _ate > kBiteGap) [self show:(NSInteger)(_walked / 7) % 2 ? USDPetRunToo : USDPetRun];
}

- (void)later:(SEL)what after:(NSTimeInterval)delay {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:what object:nil];
    [self performSelector:what withObject:nil afterDelay:delay inModes:@[NSRunLoopCommonModes]];
}

- (void)wake {
    if (_asleep) [self show:USDPetRun];
    _asleep = NO;
    [self later:@selector(doze) after:kBedtime];
}

- (void)doze {
    if (!self.window) return;
    _asleep = YES;
    [self show:USDPetSleep];
    [self snore];
}

- (void)snore {
    if (!_asleep || !self.window) return;
    UILabel *z = [self letter:@"z" size:12 color:UIColor.whiteColor];
    z.layer.shadowOpacity = 0.6; // readable on a light keyboard too
    z.layer.shadowRadius = 1.5;
    z.layer.shadowOffset = CGSizeZero;
    CGPoint from = CGPointMake(self.bounds.size.width * 0.35, self.bounds.size.height * 0.2);
    z.center = from;
    z.alpha = 0;
    [UIView animateWithDuration:0.4 animations:^{ z.alpha = 1; }];
    [UIView animateWithDuration:1.5 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        z.center = CGPointMake(from.x - 10, from.y - 20);
        z.transform = CGAffineTransformMakeScale(1.5, 1.5);
    } completion:nil];
    [UIView animateWithDuration:0.5 delay:1 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ z.alpha = 0; }
                     completion:^(BOOL done) { [z removeFromSuperview]; }];
    [self later:@selector(snore) after:1.2];
}

- (UILabel *)letter:(NSString *)text size:(CGFloat)size color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:UIFontWeightHeavy];
    label.textColor = color;
    [label sizeToFit];
    [self addSubview:label];
    return label;
}

// The keyboard does not know what was typed, so the crumbs are any letters.
- (void)eat {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _ate < kBiteGap) return;
    _ate = now;
    [self wake];
    [self show:USDPetBite];
    [self later:@selector(swallow) after:0.13];
    UILabel *crumb = [self letter:[NSString stringWithFormat:@"%c", 'a' + arc4random_uniform(26)] size:13 color:UIColor.labelColor];
    CGFloat y = self.bounds.size.height * 0.62;
    crumb.center = CGPointMake(-16, y - 6);
    [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        crumb.center = CGPointMake(6, y);
        crumb.transform = CGAffineTransformMakeScale(0.3, 0.3);
    } completion:^(BOOL done) { [crumb removeFromSuperview]; }];
}

- (void)swallow {
    if (!_asleep) [self show:USDPetRun];
}

- (void)willMoveToWindow:(UIWindow *)window {
    [super willMoveToWindow:window];
    if (!window) [NSObject cancelPreviousPerformRequestsWithTarget:self];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && _placed) [self wake];
}

@end
