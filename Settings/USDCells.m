// The rows of the settings page that iOS has no ready-made cell for.
// Everything sits in contentView: iOS 26 takes accessory views away again.
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSTableCell.h>
#import "USDSettings.h"

#pragma mark - How marked text looks

@interface USDStyleTile : UIControl
@property (nonatomic) USDStyle style;
@end

@implementation USDStyleTile {
    UILabel *_sample, *_name;
}

- (instancetype)initWithStyle:(USDStyle)style name:(NSString *)name {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _style = style;
    self.layer.cornerRadius = 14;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 2;
    _sample = [UILabel new];
    _name = [UILabel new];
    _name.text = name;
    for (UILabel *l in @[_sample, _name]) {
        l.textAlignment = NSTextAlignmentCenter;
        l.adjustsFontSizeToFitWidth = YES;
        l.minimumScaleFactor = 0.7;
        [self addSubview:l];
    }
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = name;
    [self refresh];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _sample.frame = CGRectMake(6, 10, size.width - 12, size.height - 42);
    _name.frame = CGRectMake(4, size.height - 27, size.width - 8, 18);
}

- (void)refresh {
    USDPrefs prefs = USDStoredPrefs();
    BOOL chosen = prefs.style == _style;
    UIColor *accent = USDAccentColor(prefs);
    prefs.style = _style;
    _sample.attributedText = USDMarked(@"so long", NSMakeRange(3, 4), prefs, [UIFont systemFontOfSize:20 weight:UIFontWeightMedium], UIColor.labelColor);
    _name.font = [UIFont systemFontOfSize:13 weight:chosen ? UIFontWeightSemibold : UIFontWeightRegular];
    _name.textColor = chosen ? accent : UIColor.secondaryLabelColor;
    self.backgroundColor = chosen ? [accent colorWithAlphaComponent:0.13] : UIColor.tertiarySystemFillColor;
    self.layer.borderColor = (chosen ? accent : UIColor.clearColor).CGColor;
    self.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
}

@end

@interface USDStyleCell : PSTableCell
@end

@implementation USDStyleCell {
    NSArray<USDStyleTile *> *_tiles;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _tiles = @[[[USDStyleTile alloc] initWithStyle:USDStyleHighlight name:@"Highlight"],
               [[USDStyleTile alloc] initWithStyle:USDStyleStrike name:@"Strike"],
               [[USDStyleTile alloc] initWithStyle:USDStyleSelection name:@"Selection"]];
    for (USDStyleTile *tile in _tiles) {
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:tile];
    }
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:USDSettingsChanged object:nil];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    const CGFloat edge = 12, gap = 8;
    CGFloat w = (size.width - 2 * edge - (_tiles.count - 1) * gap) / _tiles.count;
    [_tiles enumerateObjectsUsingBlock:^(USDStyleTile *tile, NSUInteger i, BOOL *stop) {
        tile.frame = CGRectMake(edge + i * (w + gap), edge, w, size.height - 2 * edge);
        [self.contentView bringSubviewToFront:tile]; // above the cell's own empty label
    }];
}

- (void)tapped:(USDStyleTile *)tile {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    USDSave(@"style", @(tile.style));
}

- (void)refresh { for (USDStyleTile *tile in _tiles) [tile refresh]; }

@end

#pragma mark - Tiles to choose from

@interface USDTile : UIControl
@property (nonatomic, readonly) NSInteger value;
@property (nonatomic, readonly) UIImageView *symbol;
@property (nonatomic, readonly) UILabel *name;
@property (nonatomic, strong) UIView *preview; // takes the place of the symbol
@property (nonatomic) NSInteger look;          // the color the preview was drawn in
@end

// One character stands in where iOS has no fitting symbol.
static UIImage *tileImage(NSString *name) {
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold];
    UIImage *image = name.length > 1 ? [UIImage systemImageNamed:name withConfiguration:config] : nil;
    if (image || !name.length) return image;
    NSDictionary *look = @{NSFontAttributeName: [UIFont systemFontOfSize:24 weight:UIFontWeightHeavy]};
    CGSize size = [name sizeWithAttributes:look];
    return [[[[UIGraphicsImageRenderer alloc] initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [name drawAtPoint:CGPointZero withAttributes:look];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@implementation USDTile

- (instancetype)initWithValue:(NSInteger)value name:(NSString *)name symbol:(NSString *)symbol {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _value = value;
    self.layer.cornerRadius = 14;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 2;
    _symbol = [[UIImageView alloc] initWithImage:tileImage(symbol)];
    _symbol.contentMode = UIViewContentModeCenter;
    _name = [UILabel new];
    _name.text = name;
    _name.textAlignment = NSTextAlignmentCenter;
    _name.adjustsFontSizeToFitWidth = YES;
    _name.minimumScaleFactor = 0.7;
    [self addSubview:_symbol];
    [self addSubview:_name];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = name;
    return self;
}

- (void)setPreview:(UIView *)preview {
    [_preview removeFromSuperview];
    _preview = preview;
    preview.userInteractionEnabled = NO;
    [self addSubview:preview];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _symbol.frame = CGRectMake(6, 9, size.width - 12, size.height - 38);
    _name.frame = CGRectMake(4, size.height - 26, size.width - 8, 18);
    if (_preview.bounds.size.width > 0) {
        CGFloat scale = (size.width - 16) / _preview.bounds.size.width;
        _preview.transform = CGAffineTransformMakeScale(scale, scale);
        _preview.center = CGPointMake(size.width / 2, (size.height - 24) / 2 + 2);
    }
}

- (void)showChosen:(BOOL)chosen accent:(UIColor *)accent {
    _symbol.tintColor = chosen ? accent : UIColor.labelColor;
    _name.font = [UIFont systemFontOfSize:13 weight:chosen ? UIFontWeightSemibold : UIFontWeightRegular];
    _name.textColor = chosen ? accent : UIColor.secondaryLabelColor;
    self.backgroundColor = chosen ? [accent colorWithAlphaComponent:0.13] : UIColor.tertiarySystemFillColor;
    self.layer.borderColor = (chosen ? accent : UIColor.clearColor).CGColor;
    self.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
}

// The symbol goes the way removed text will, then comes back.
- (void)play:(USDEffect)effect {
    UIWindow *window = self.window;
    CGRect area = [self convertRect:CGRectInset(_symbol.frame, MAX(0, _symbol.frame.size.width / 2 - 24), 0) toView:nil];
    CGPoint target = CGPointMake(CGRectGetMaxX(window.bounds) - 26, CGRectGetMaxY(window.bounds) - 40);
    USDPlayRemoval(window, @[[NSValue valueWithCGRect:area]], effect, USDAccent(), target, 1);
    _symbol.alpha = 0;
    _symbol.transform = CGAffineTransformMakeScale(0.4, 0.4);
    [UIView animateWithDuration:0.45 delay:0.6 usingSpringWithDamping:0.6 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_symbol.alpha = 1;
        self->_symbol.transform = CGAffineTransformIdentity;
    } completion:nil];
}

@end

// A drag that starts on a tile still slides the row.
@interface USDSlidingRow : UIScrollView
@end

@implementation USDSlidingRow
- (BOOL)touchesShouldCancelInContentView:(UIView *)view { return YES; }
@end

// Subclasses say what there is to choose.
@interface USDTilesCell : PSTableCell
- (NSArray<NSArray *> *)options; // value, name, symbol
- (NSString *)key;
- (NSInteger)chosenIn:(USDPrefs)prefs;
- (BOOL)usableIn:(USDPrefs)prefs;
- (void)decorate:(USDTile *)tile prefs:(USDPrefs)prefs;
- (void)chose:(USDTile *)tile;
- (NSUInteger)across; // tiles in a row
- (CGFloat)spare;     // room to leave free under the tiles
- (BOOL)slides;       // one long row to slide through
- (void)refresh;
@end

@implementation USDTilesCell {
    NSArray<USDTile *> *_tiles;
    USDSlidingRow *_row;
    BOOL _placed;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    if (self.slides) {
        _row = [USDSlidingRow new];
        _row.showsHorizontalScrollIndicator = NO;
        _row.alwaysBounceHorizontal = YES;
        [self.contentView addSubview:_row];
    }
    NSMutableArray *tiles = [NSMutableArray new];
    for (NSArray *option in self.options) {
        USDTile *tile = [[USDTile alloc] initWithValue:[option[0] integerValue] name:option[1] symbol:option[2]];
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [_row ?: self.contentView addSubview:tile];
        [tiles addObject:tile];
    }
    _tiles = tiles;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:USDSettingsChanged object:nil];
    [self refresh];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    const CGFloat edge = 12, gap = 8;
    if (_row) {
        CGFloat w = floor((size.width - edge - 3 * gap) / 3.5); // half a tile peeks out, so it is clear there are more
        _row.frame = self.contentView.bounds;
        _row.contentSize = CGSizeMake(2 * edge + _tiles.count * (w + gap) - gap, size.height);
        [_tiles enumerateObjectsUsingBlock:^(USDTile *tile, NSUInteger i, BOOL *stop) {
            tile.frame = CGRectMake(edge + i * (w + gap), edge, w, size.height - 2 * edge);
        }];
        [self.contentView bringSubviewToFront:_row];
        if (!_placed && size.width > 0) {
            _placed = YES;
            [self showChosen:NO];
        }
        return;
    }
    const NSUInteger across = self.across;
    NSUInteger count = _tiles.count, rows = (count + across - 1) / across;
    CGFloat w = (size.width - 2 * edge - (across - 1) * gap) / across, h = (size.height - self.spare - 2 * edge - (rows - 1) * gap) / rows;
    [_tiles enumerateObjectsUsingBlock:^(USDTile *tile, NSUInteger i, BOOL *stop) {
        tile.frame = CGRectMake(edge + (i % across) * (w + gap), edge + (i / across) * (h + gap), w, h);
        [self.contentView bringSubviewToFront:tile]; // above the cell's own empty label
    }];
}

// Brings the chosen tile to the middle of a sliding row.
- (void)showChosen:(BOOL)animated {
    NSInteger chosen = [self chosenIn:USDStoredPrefs()];
    for (USDTile *tile in _tiles) {
        if (tile.value != chosen) continue;
        CGFloat most = MAX(0, _row.contentSize.width - _row.bounds.size.width);
        [_row setContentOffset:CGPointMake(MIN(most, MAX(0, tile.center.x - _row.bounds.size.width / 2)), 0) animated:animated];
    }
}

- (void)tapped:(USDTile *)tile {
    if (USDStoredPrefs().haptics) [[UISelectionFeedbackGenerator new] selectionChanged];
    USDSave(self.key, @(tile.value));
    [self showChosen:YES];
    [self chose:tile];
}

- (void)refresh {
    USDPrefs prefs = USDStoredPrefs();
    BOOL usable = [self usableIn:prefs];
    for (USDTile *tile in _tiles) {
        [tile showChosen:tile.value == [self chosenIn:prefs] accent:USDAccentColor(prefs)];
        [self decorate:tile prefs:prefs];
        tile.alpha = usable ? 1 : 0.4;
        tile.enabled = usable;
    }
}

- (NSArray<NSArray *> *)options { return @[]; }
- (NSString *)key { return @""; }
- (NSInteger)chosenIn:(USDPrefs)prefs { return 0; }
- (BOOL)usableIn:(USDPrefs)prefs { return YES; }
- (void)decorate:(USDTile *)tile prefs:(USDPrefs)prefs {}
- (void)chose:(USDTile *)tile {}
- (NSUInteger)across { return 4; }
- (CGFloat)spare { return 0; }
- (BOOL)slides { return NO; }

@end

// The wide button under the animations. It rolls, then plays whatever came up.
@interface USDDice : USDTile
@end

@implementation USDDice {
    NSUInteger _roll;
}

- (instancetype)init {
    if (!(self = [super initWithValue:USDEffectSurprise name:@"Surprise Me" symbol:@"die.face.5.fill"])) return nil;
    self.accessibilityHint = @"Plays a different animation each time";
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat text = [self.name sizeThatFits:size].width, left = (size.width - text - 38) / 2;
    self.symbol.bounds = CGRectMake(0, 0, 30, 30);
    self.symbol.center = CGPointMake(left + 15, size.height / 2);
    self.name.frame = CGRectMake(left + 38, 0, text + 2, size.height);
}

- (void)showChosen:(BOOL)chosen accent:(UIColor *)accent {
    [super showChosen:chosen accent:accent];
    self.name.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    self.name.textColor = chosen ? accent : UIColor.labelColor;
    [self setNeedsLayout];
}

- (void)face:(NSUInteger)dots {
    self.symbol.image = tileImage([NSString stringWithFormat:@"die.face.%lu.fill", (unsigned long)dots]);
}

- (void)rollThen:(void (^)(void))landed {
    NSUInteger roll = ++_roll;
    const NSUInteger turns = 7;
    for (NSUInteger i = 1; i <= turns; i++) {
        // Slower and slower, like a real one.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.03 * i + 0.006 * i * i) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (roll != self->_roll) return; // tapped again
            [self face:1 + arc4random_uniform(6)];
            if (i == turns) landed();
        });
    }
    CAKeyframeAnimation *spin = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    spin.values = @[@0, @(M_PI * 1.6), @(M_PI * 2.12), @(M_PI * 2)];
    CAKeyframeAnimation *hop = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.y"];
    hop.values = @[@0, @-13, @0, @-4, @0];
    CAAnimationGroup *both = [CAAnimationGroup animation];
    both.animations = @[spin, hop];
    both.duration = 0.5;
    [self.symbol.layer addAnimation:both forKey:@"roll"];
}

@end

@interface USDEffectCell : USDTilesCell
@end

@implementation USDEffectCell {
    USDDice *_dice;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    _dice = [USDDice new];
    [_dice addTarget:self action:@selector(rolled) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_dice];
    [self refresh];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    _dice.frame = CGRectMake(12, size.height - 12 - 50, size.width - 24, 50);
    [self.contentView bringSubviewToFront:_dice];
}

- (void)refresh {
    [super refresh];
    USDPrefs prefs = USDStoredPrefs();
    [_dice showChosen:prefs.effect == USDEffectSurprise accent:USDAccentColor(prefs)];
    _dice.enabled = prefs.crumble;
    _dice.alpha = prefs.crumble ? 1 : 0.4;
}

- (void)rolled {
    USDSave(self.key, @(USDEffectSurprise));
    USDPrefs prefs = USDStoredPrefs();
    if (prefs.haptics) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    __weak typeof(self) weakSelf = self;
    [_dice rollThen:^{ [weakSelf chose:self->_dice]; }];
}

- (NSUInteger)across { return 5; }
- (CGFloat)spare { return 58; }

- (NSArray<NSArray *> *)options {
    return @[@[@(USDEffectDust), @"Dust", @"sparkles"], @[@(USDEffectVacuum), @"Vacuum", @"tornado"],
             @[@(USDEffectShatter), @"Shatter", @"square.grid.3x3.fill"], @[@(USDEffectBurn), @"Burn", @"flame.fill"],
             @[@(USDEffectConfetti), @"Confetti", @"gift.fill"], @[@(USDEffectBlackHole), @"Black Hole", @"largecircle.fill.circle"],
             @[@(USDEffectGlitch), @"Glitch", @"waveform.path.ecg"], @[@(USDEffectMelt), @"Melt", @"drop.fill"],
             @[@(USDEffectInk), @"Ink", @"paintbrush.pointed.fill"], @[@(USDEffectPixelate), @"Pixelate", @"checkerboard.rectangle"]];
}

- (NSString *)key { return @"effect"; }
- (NSInteger)chosenIn:(USDPrefs)prefs { return prefs.effect; }
- (BOOL)usableIn:(USDPrefs)prefs { return prefs.crumble; }

- (void)chose:(USDTile *)tile {
    USDEffect effect = USDPickEffect((USDEffect)tile.value);
    USDPlayRemoved(USDStoredPrefs(), effect);
    [tile play:effect];
}

@end

@interface USDPackCell : USDTilesCell
@end

@implementation USDPackCell

- (NSArray<NSArray *> *)options {
    return @[@[@(USDPackNatural), @"Natural", @"leaf.fill"], @[@(USDPackKeyboard), @"Keyboard", @"keyboard"],
             @[@(USDPackRetro), @"Retro", @"gamecontroller.fill"], @[@(USDPackSamurai), @"Samurai", @"侍"]];
}

- (NSString *)key { return @"pack"; }
- (NSInteger)chosenIn:(USDPrefs)prefs { return prefs.pack; }
- (BOOL)usableIn:(USDPrefs)prefs { return prefs.sounds; }

// Two ticks, then the hit, the way a short drag sounds.
- (void)chose:(USDTile *)tile {
    USDPrefs prefs = USDStoredPrefs();
    USDEffect effect = USDPickEffect(prefs.effect);
    USDPlay(USDSoundTick, prefs.pack);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.13 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ USDPlay(USDSoundTick, prefs.pack); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.32 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ USDPlayRemoved(prefs, effect); });
}

@end

@interface USDThemeCell : USDTilesCell
@end

@implementation USDThemeCell

- (NSArray<NSArray *> *)options {
    NSArray *names = @[@"Classic", @"Glass", @"Neon", @"Minimal", @"Wave", @"Dots", @"Rainbow", @"Candy", @"Tape", @"Wood", @"Katana", @"Pixel",
                       @"Galaxy", @"Lava", @"Ice", @"Piano", @"Circuit", @"Bamboo", @"Sunset", @"Film"];
    NSMutableArray *options = [NSMutableArray new];
    for (NSUInteger i = 0; i < USDThemeCount; i++) [options addObject:@[@(i), names[i], @""]];
    return options;
}

- (BOOL)slides { return YES; }
- (NSString *)key { return @"theme"; }
- (NSInteger)chosenIn:(USDPrefs)prefs { return prefs.theme; }

// Each tile holds a small real ruler.
- (void)decorate:(USDTile *)tile prefs:(USDPrefs)prefs {
    NSInteger look = (NSInteger)prefs.color << 24 | prefs.custom;
    if (tile.preview && tile.look == look) return;
    tile.look = look;
    prefs.theme = (USDTheme)tile.value;
    prefs.pet = USDPetNone;
    USDRulerView *ruler = [[USDRulerView alloc] initWithFrame:CGRectMake(0, 0, 128, 44) thumbSize:CGSizeMake(48, 44) prefs:prefs];
    ruler.thumbX = 66;
    tile.preview = ruler;
}

@end

@interface USDPetCell : USDTilesCell
@end

@implementation USDPetCell

- (NSArray<NSArray *> *)options {
    return @[@[@(USDPetNone), @"Off", @"nosign"], @[@(USDPetCat), @"Cat", @""], @[@(USDPetGhost), @"Ghost", @""], @[@(USDPetSamurai), @"Samurai", @""]];
}

- (NSString *)key { return @"pet"; }
- (NSInteger)chosenIn:(USDPrefs)prefs { return prefs.pet; }

// The samurai wears the picked color.
- (void)decorate:(USDTile *)tile prefs:(USDPrefs)prefs {
    NSInteger look = (NSInteger)prefs.color << 24 | prefs.custom;
    if (tile.value == USDPetNone || (tile.preview && tile.look == look)) return;
    tile.look = look;
    USDPetView *pet = [[USDPetView alloc] initWithPet:(USDPet)tile.value accent:USDAccentColor(prefs)];
    UIView *stand = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 56, 34)];
    pet.center = CGPointMake(28, 34 - pet.bounds.size.height / 2);
    [stand addSubview:pet];
    tile.preview = stand;
}

@end

#pragma mark - Counter
@interface USDCounterCell : PSTableCell
@end

@implementation USDCounterCell {
    NSArray<UILabel *> *_numbers, *_names;
    int _token;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    NSMutableArray *numbers = [NSMutableArray new], *names = [NSMutableArray new];
    UIFont *bold = [UIFont systemFontOfSize:26 weight:UIFontWeightBold];
    UIFontDescriptor *rounded = [bold.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    for (NSString *name in @[@"Letters", @"Words", @"Swipes"]) {
        UILabel *n = [UILabel new], *l = [UILabel new];
        n.font = rounded ? [UIFont fontWithDescriptor:rounded size:26] : bold;
        l.font = [UIFont systemFontOfSize:13];
        l.textColor = UIColor.secondaryLabelColor;
        l.text = name;
        for (UILabel *v in @[n, l]) {
            v.textAlignment = NSTextAlignmentCenter;
            v.adjustsFontSizeToFitWidth = YES;
            v.minimumScaleFactor = 0.5;
            [self.contentView addSubview:v];
        }
        [numbers addObject:n];
        [names addObject:l];
    }
    _numbers = numbers;
    _names = names;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:USDSettingsChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:UIApplicationWillEnterForegroundNotification object:nil];
    __weak typeof(self) weakSelf = self;
    _token = NOTIFY_TOKEN_INVALID;
    notify_register_dispatch(USD_NOTE_STAT, &_token, dispatch_get_main_queue(), ^(int t) {
        // SpringBoard hears this at the same moment; give it time to save.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weakSelf refresh]; });
    });
    [self refresh];
    return self;
}

- (void)dealloc {
    if (_token != NOTIFY_TOKEN_INVALID) notify_cancel(_token);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat w = (size.width - 24) / _numbers.count;
    for (NSUInteger i = 0; i < _numbers.count; i++) {
        _numbers[i].frame = CGRectMake(12 + i * w + 4, size.height / 2 - 25, w - 8, 32);
        _names[i].frame = CGRectMake(12 + i * w + 4, size.height / 2 + 7, w - 8, 18);
        [self.contentView bringSubviewToFront:_numbers[i]];
        [self.contentView bringSubviewToFront:_names[i]];
    }
}

- (void)refresh {
    CFPreferencesAppSynchronize(CFSTR(USD_DOMAIN));
    NSArray *keys = @[@"totalLetters", @"totalWords", @"totalSwipes"];
    UIColor *accent = USDAccent();
    [keys enumerateObjectsUsingBlock:^(NSString *key, NSUInteger i, BOOL *stop) {
        NSInteger value = USDReadInt((__bridge CFStringRef)key, 0);
        self->_numbers[i].text = [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterDecimalStyle];
        self->_numbers[i].textColor = accent;
    }];
}

@end

#pragma mark - Color
// Five ready-made colors, then a rainbow dot that opens the iOS color picker.
@interface USDColorCell : PSTableCell <UIColorPickerViewControllerDelegate>
@end

@implementation USDColorCell {
    NSArray<UIButton *> *_dots;
    UIButton *_wheel;
    UIView *_picked;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    NSMutableArray *dots = [NSMutableArray new];
    NSArray *names = @[@"Red", @"Blue", @"Purple", @"Orange", @"Green"];
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightBold];
    for (NSUInteger i = 0; i < names.count; i++) {
        UIButton *dot = [UIButton buttonWithType:UIButtonTypeCustom];
        USDPrefs prefs = USDDefaultPrefs();
        prefs.color = (uint8_t)i;
        dot.tag = i;
        dot.backgroundColor = USDAccentColor(prefs);
        dot.tintColor = UIColor.whiteColor;
        dot.layer.cornerRadius = 18;
        [dot setImage:[UIImage systemImageNamed:@"checkmark" withConfiguration:config] forState:UIControlStateSelected];
        dot.accessibilityLabel = names[i];
        [dot addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:dot];
        [dots addObject:dot];
    }
    _wheel = [UIButton buttonWithType:UIButtonTypeCustom];
    _wheel.tag = USD_COLOR_CUSTOM;
    _wheel.layer.cornerRadius = 18;
    _wheel.clipsToBounds = YES;
    _wheel.accessibilityLabel = @"Custom color";
    CAGradientLayer *rainbow = [CAGradientLayer layer];
    rainbow.type = kCAGradientLayerConic;
    rainbow.startPoint = CGPointMake(0.5, 0.5);
    rainbow.endPoint = CGPointMake(0.5, 0);
    rainbow.frame = CGRectMake(0, 0, 36, 36);
    NSMutableArray *hues = [NSMutableArray new];
    for (NSInteger i = 0; i <= 12; i++) [hues addObject:(id)[UIColor colorWithHue:i / 12.0 saturation:0.85 brightness:1 alpha:1].CGColor];
    rainbow.colors = hues;
    [_wheel.layer addSublayer:rainbow];
    _picked = [[UIView alloc] initWithFrame:CGRectMake(5, 5, 26, 26)];
    _picked.layer.cornerRadius = 13;
    _picked.userInteractionEnabled = NO;
    [_wheel addSubview:_picked];
    [_wheel setImage:[UIImage systemImageNamed:@"plus" withConfiguration:config] forState:UIControlStateNormal];
    [_wheel setImage:[UIImage systemImageNamed:@"checkmark" withConfiguration:config] forState:UIControlStateSelected];
    [_wheel addTarget:self action:@selector(pickColor) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_wheel];
    [dots addObject:_wheel];
    _dots = dots;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:USDSettingsChanged object:nil];
    [self refresh];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat step = (size.width - 24) / _dots.count;
    [_dots enumerateObjectsUsingBlock:^(UIButton *dot, NSUInteger i, BOOL *stop) {
        dot.bounds = CGRectMake(0, 0, 36, 36);
        dot.center = CGPointMake(12 + step * (i + 0.5), size.height / 2);
        [self.contentView bringSubviewToFront:dot];
    }];
}

- (void)pickColor {
    if (USDStoredPrefs().haptics) [[UISelectionFeedbackGenerator new] selectionChanged];
    if (USDReadInt(CFSTR("customColor"), -1) >= 0) USDSave(@"color", @(USD_COLOR_CUSTOM)); // back to the last pick
    UIResponder *owner = self;
    while (owner && ![owner isKindOfClass:UIViewController.class]) owner = owner.nextResponder;
    UIColorPickerViewController *picker = [UIColorPickerViewController new];
    picker.title = @"Color";
    picker.supportsAlpha = NO;
    picker.selectedColor = [USDAccent() resolvedColorWithTraitCollection:self.traitCollection];
    picker.delegate = self;
    [(UIViewController *)owner presentViewController:picker animated:YES completion:nil];
}

- (void)colorPickerViewController:(UIColorPickerViewController *)picker didSelectColor:(UIColor *)color continuously:(BOOL)continuously {
    if (continuously) return; // wait until the finger rests
    CGFloat c[3] = {0}, alpha;
    [color getRed:&c[0] green:&c[1] blue:&c[2] alpha:&alpha];
    NSInteger rgb = 0;
    for (int i = 0; i < 3; i++) rgb = rgb << 8 | lround(MIN(1, MAX(0, c[i])) * 255);
    USDSave(@"customColor", @(rgb));
    USDSave(@"color", @(USD_COLOR_CUSTOM));
}

- (void)tapped:(UIButton *)dot {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    USDSave(@"color", @(dot.tag));
}

- (void)refresh {
    USDPrefs prefs = USDStoredPrefs();
    uint8_t color = prefs.color;
    // Once a color was picked, the dot shows it inside the rainbow ring.
    BOOL known = USDReadInt(CFSTR("customColor"), -1) >= 0;
    prefs.color = USD_COLOR_CUSTOM;
    UIColor *own = USDAccentColor(prefs);
    _picked.hidden = !known;
    _picked.backgroundColor = own;
    _wheel.tintColor = known ? (color == USD_COLOR_CUSTOM ? USDColorOn(own) : UIColor.clearColor) : UIColor.whiteColor;
    [_wheel bringSubviewToFront:_wheel.imageView];
    for (UIButton *dot in _dots) {
        dot.selected = dot.tag == color;
        dot.transform = dot.selected ? CGAffineTransformMakeScale(1.12, 1.12) : CGAffineTransformIdentity;
    }
}

@end

#pragma mark - Speed

// Stored as points of travel per character, so a faster slider means a lower number.
static const NSInteger kSlowest = 14, kFastest = 3;

@interface USDSpeedCell : PSTableCell
@end

@implementation USDSpeedCell {
    UISlider *_slider;
    UIImageView *_slow, *_fast;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _slider = [UISlider new];
    _slider.minimumValue = 0;
    _slider.maximumValue = kSlowest - kFastest;
    _slider.accessibilityLabel = @"Speed";
    [_slider addTarget:self action:@selector(moved) forControlEvents:UIControlEventValueChanged];
    _slow = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"tortoise.fill"]];
    _fast = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"hare.fill"]];
    for (UIImageView *v in @[_slow, _fast]) {
        v.contentMode = UIViewContentModeCenter;
        v.tintColor = UIColor.secondaryLabelColor;
        [self.contentView addSubview:v];
    }
    [self.contentView addSubview:_slider];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:USDSettingsChanged object:nil];
    [self refresh];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    _slow.frame = CGRectMake(12, 0, 34, size.height);
    _fast.frame = CGRectMake(size.width - 46, 0, 34, size.height);
    _slider.frame = CGRectMake(56, 0, size.width - 112, size.height);
    for (UIView *v in @[_slow, _fast, _slider]) [self.contentView bringSubviewToFront:v];
}

- (void)refresh {
    USDPrefs prefs = USDStoredPrefs();
    _slider.minimumTrackTintColor = USDAccentColor(prefs);
    if (!_slider.isTracking) _slider.value = kSlowest - prefs.sensitivity;
}

- (void)moved {
    NSInteger value = kSlowest - lroundf(_slider.value);
    if (value == USDStoredPrefs().sensitivity) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    USDSave(@"sensitivity", @(value));
}

@end
