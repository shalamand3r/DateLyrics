#import "DateLyricsPreviewView.h"
#import "DateLyricsPreviewSlot.h"
#import "DateLyricsPreviewSample.h"
#import "../DateLyricsAdlibs.h"
#import "../DateLyricsBreakPicture.h"
#import "../DateLyricsSungLine.h"
#import <QuartzCore/QuartzCore.h>

// same constants and curve the tweak uses for its marquee, so what the preview scrolls like is
// what the lock screen scrolls like.
static const NSTimeInterval kPVMarqueeHoldPad   = 0.15;
static const CGFloat        kPVMarqueeMaxSpeed  = 90.0;
static const NSTimeInterval kPVMarqueeMinScroll = 0.60;

// the tweak starts the next line this long before its timestamp so the transition can settle
// (kdatelyricslinetransitionlead), and slides by the date label's real height (26.33 pt measured
// from the stock label on device). matching both keeps the preview's motion identical.
static const CGFloat        kPVLabelHeight = 26.333;

// how many frames a paused song has to stand still before the view slows down. the glide is over by then.
static const NSInteger kPVPausedFrames = 20;

/// the current time the way the lock screen shows it: no am/pm, no leading zero in 12-hour mode.
static NSString *PVClockString(void) {
    static NSDateFormatter *formatter = nil;
    static NSString *currentLocaleID = nil;
    NSString *localeID = NSLocale.currentLocale.localeIdentifier;
    if (!formatter || ![currentLocaleID isEqualToString:localeID]) {
        NSString *template = [NSDateFormatter dateFormatFromTemplate:@"j:mm" options:0 locale:NSLocale.currentLocale] ?: @"h:mm";
        template = [template stringByReplacingOccurrencesOfString:@"a" withString:@""];
        template = [template stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        formatter = [NSDateFormatter new];
        formatter.locale = NSLocale.currentLocale;
        formatter.dateFormat = template;
        currentLocaleID = localeID;
    }
    return [formatter stringFromDate:[NSDate date]];
}

static CGFloat PVWidth(NSString *text, UIFont *font) {
    if (text.length == 0 || !font) return 0.0;
    return ceil([text sizeWithAttributes:@{NSFontAttributeName: font}].width);
}

/// where a line that is too wide is broken: between two real words and after the space, each piece
/// as long as fits. nil when the line fits or a single word is too wide.
/// keep in step with datelyricscomputesegments in the tweak.
static NSArray<NSValue *> *PVPieces(NSString *text, UIFont *font, CGFloat width) {
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    // a piece ends without its space, which would put it off centre.
    NSRange (^piece)(NSUInteger, NSUInteger) = ^NSRange(NSUInteger start, NSUInteger end) {
        while (end > start && [whitespace characterIsMember:[text characterAtIndex:end - 1]]) end--;
        return NSMakeRange(start, end - start);
    };
    BOOL (^fits)(NSRange) = ^BOOL(NSRange range) {
        return PVWidth([text substringWithRange:range], font) <= width;
    };
    if (fits(piece(0, text.length))) return nil;

    NSMutableArray<NSNumber *> *breaks = [NSMutableArray array];
    __block NSUInteger previousEnd = NSNotFound;
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByWords
                          usingBlock:^(__unused NSString *word, NSRange range, __unused NSRange enclosing, __unused BOOL *stop) {
        if (previousEnd != NSNotFound) {
            NSRange space = [text rangeOfCharacterFromSet:whitespace options:NSBackwardsSearch
                                                    range:NSMakeRange(previousEnd, range.location - previousEnd)];
            [breaks addObject:@(space.location == NSNotFound ? range.location : NSMaxRange(space))];
        }
        previousEnd = NSMaxRange(range);
    }];
    [breaks addObject:@(text.length)];

    NSMutableArray<NSValue *> *pieces = [NSMutableArray array];
    NSUInteger start = 0, fit = 0;
    for (NSNumber *next in breaks) {
        NSUInteger end = next.unsignedIntegerValue;
        if (!fits(piece(start, end))) {
            if (fit <= start) return nil;
            [pieces addObject:[NSValue valueWithRange:piece(start, fit)]];
            start = fit;
            if (!fits(piece(start, end))) return nil;
        }
        fit = end;
    }
    [pieces addObject:[NSValue valueWithRange:piece(start, text.length)]];
    return pieces;
}

/// the characters inside complete brackets, brackets included. an unmatched one hides nothing.
/// keep in step with datelyricsbracketedranges in the tweak.
static NSMutableIndexSet *PVBracketed(NSString *text) {
    NSMutableIndexSet *inside = [NSMutableIndexSet indexSet];
    NSMutableArray<NSNumber *> *open = [NSMutableArray array];
    for (NSUInteger i = 0; i < text.length; i++) {
        // the second half of each list is the full-width form used in chinese, japanese and korean.
        unichar c = [text characterAtIndex:i];
        BOOL opens = c == '(' || c == '[' || c == 0xFF08 || c == 0xFF3B;
        BOOL closes = c == ')' || c == ']' || c == 0xFF09 || c == 0xFF3D;
        if (opens) [open addObject:@(i)];
        if (!closes || open.count == 0) continue;
        NSUInteger start = open.lastObject.unsignedIntegerValue;
        unichar opener = [text characterAtIndex:start];
        if ((c == ')' || c == 0xFF09) != (opener == '(' || opener == 0xFF08)) {
            [open removeAllObjects];
            continue;
        }
        [open removeLastObject];
        if (open.count == 0) [inside addIndexesInRange:NSMakeRange(start, i - start + 1)];
    }
    return inside;
}

/// the letters of the ad-libs of a line, which are background words and everything in brackets.
static NSIndexSet *PVAdlibLetters(NSArray<NSDictionary *> *words, NSMutableString *source, NSMutableArray<NSValue *> *ranges) {
    for (NSDictionary *w in words) {
        [source appendString:w[@"sep"] ?: @" "];
        [ranges addObject:[NSValue valueWithRange:NSMakeRange(source.length, [w[@"text"] length])]];
        [source appendString:w[@"text"] ?: @""];
    }
    NSMutableIndexSet *hidden = PVBracketed(source);
    for (NSUInteger i = 0; i < words.count; i++)
        if ([words[i][@"bg"] boolValue]) [hidden addIndexesInRange:ranges[i].rangeValue];
    return hidden;
}

/// nothing in the file says when each word of this line is sung.
static BOOL PVOnlyLineTimed(NSDictionary *line) {
    return [[line[@"words"] firstObject][@"begin"] doubleValue] < 0.0;
}

/// a line without its ad-libs. nil when nothing else is left: the tweak then keeps the line before it.
static NSDictionary *PVLineWithoutAdlibs(NSDictionary *line) {
    NSArray<NSDictionary *> *words = line[@"words"];
    NSMutableString *source = [NSMutableString string];
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
    NSIndexSet *hidden = PVAdlibLetters(words, source, ranges);
    if (hidden.count == 0) return line;

    NSString *(^visible)(NSRange) = ^NSString *(NSRange range) {
        NSMutableString *kept = [NSMutableString string];
        for (NSUInteger i = range.location; i < NSMaxRange(range); i++)
            if (![hidden containsIndex:i]) [kept appendFormat:@"%C", [source characterAtIndex:i]];
        [kept replaceOccurrencesOfString:@"\\s+" withString:@" " options:NSRegularExpressionSearch range:NSMakeRange(0, kept.length)];
        return kept;
    };
    NSMutableArray<NSDictionary *> *shown = [NSMutableArray array];
    NSUInteger keptEnd = 0;
    for (NSUInteger i = 0; i < words.count; i++) {
        NSRange range = ranges[i].rangeValue;
        NSString *text = [visible(range) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (text.length == 0) continue;
        NSMutableDictionary *word = [words[i] mutableCopy];
        word[@"text"] = text;
        word[@"sep"] = visible(NSMakeRange(keptEnd, range.location - keptEnd));
        keptEnd = NSMaxRange(range);
        [shown addObject:word];
    }
    if (shown.count == 0) return nil;

    NSMutableDictionary *result = [line mutableCopy];
    result[@"words"] = shown;
    if (!PVOnlyLineTimed(line)) {   // word timing: the line is as long as what is left
        result[@"begin"] = shown.firstObject[@"begin"];
        result[@"end"] = shown.lastObject[@"end"];
    }
    return result;
}

/// ad-libs that stay in their line are in brackets, see datelyricsinlineadlibline.
static NSDictionary *PVInlineAdlibs(NSDictionary *line) {
    if (PVOnlyLineTimed(line)) return line;
    NSArray *bare = DateLyricsBracketAdlibs(line[@"words"], PVAdlibLetters(line[@"words"], [NSMutableString string], [NSMutableArray array]));
    if (bare == line[@"words"] || !bare.count) return line;
    NSMutableDictionary *shown = [line mutableCopy];
    shown[@"words"] = bare;
    return shown;
}

/// takes ad-libs out of their lines where the tweak does, see datelyricsaddadliblines there.
static NSArray<NSDictionary *> *PVLinesWithAdlibLines(NSArray<NSDictionary *> *lines, NSArray<NSDictionary *> **smallOut) {
    NSMutableArray<NSDictionary *> *written = [NSMutableArray array], *shown = [NSMutableArray array];
    for (NSDictionary *line in lines) {
        NSArray *words = [line[@"break"] boolValue] || PVOnlyLineTimed(line) ? @[] : line[@"words"];
        [written addObject:@{@"begin": line[@"begin"], @"end": line[@"end"], @"words": words,
                             @"hidden": PVAdlibLetters(words, [NSMutableString string], [NSMutableArray array])}];
    }
    NSDictionary<NSString *, NSArray *> *places = DateLyricsPlaceAdlibs(written);
    [lines enumerateObjectsUsingBlock:^(NSDictionary *line, NSUInteger index, __unused BOOL *stop) {
        NSDictionary *change = places[@"lines"][index];
        if (change[@"gone"]) return;
        NSMutableDictionary *kept = [line mutableCopy];
        for (NSString *key in change) kept[key] = change[key];
        [shown addObject:kept];
    }];
    for (NSDictionary *piece in places[@"own"]) {
        NSMutableDictionary *line = [piece mutableCopy];
        line[@"adlib"] = @YES;
        [shown addObject:line];
    }
    [shown sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *x, NSDictionary *y) { return [x[@"begin"] compare:y[@"begin"]]; }];
    *smallOut = places[@"small"];
    return shown;
}

/// the bright copy of a moving line, seen as far as each voice has been sung.
static UIView *PVSungFill(DateLyricsSungLine *sung) {
    UIView *fills = [[UIView alloc] initWithFrame:sung.bounds];
    for (DateLyricsSungVoice *voice in sung.voices) {
        UIView *fill = [[UIView alloc] initWithFrame:voice.brightFrame];
        CAGradientLayer *mask = [CAGradientLayer layer];
        mask.startPoint = CGPointMake(0.0, 0.5);
        mask.endPoint = CGPointMake(1.0, 0.5);
        mask.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor, (id)UIColor.clearColor.CGColor];
        mask.frame = voice.lightFrame;
        fill.layer.mask = mask;
        [fills addSubview:fill];
    }
    [sung addSubview:fills];
    return fills;
}

static void PVSing(DateLyricsSungLine *sung, UIView *fills, UIFont *font, UIColor *color, double t, BOOL moving) {
    if (![sung.color isEqual:color]) {
        sung.color = color;
        for (UIView *fill in fills.subviews) fill.backgroundColor = DateLyricsColorOver(color, YES);
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [sung.voices enumerateObjectsUsingBlock:^(DateLyricsSungVoice *voice, NSUInteger i, __unused BOOL *stop) {
        CGFloat width = MAX(1.0, CGRectGetWidth(voice.lightFrame)), head = DateLyricsSungHeadAt(voice.units, voice.heads, t);
        CGFloat edge = MIN(1.0, head / width), soft = MIN(edge, MAX(0.0, (head - DateLyricsSungFeather(font)) / width));
        ((CAGradientLayer *)fills.subviews[i].layer.mask).locations = @[@0.0, @(soft), @(edge), @1.0];
    }];
    [CATransaction commit];
    [sung singAt:t moving:moving jump:NO];
}

/// an ad-lib under the main line, as on the lock screen.
@interface PVSmallLine : UILabel
@property (nonatomic, strong) NSDictionary *piece;
@property (nonatomic, copy) NSString *above; // the main line when it was last drawn
@property (nonatomic, assign) BOOL lowercase;
@end

@implementation PVSmallLine {
    DateLyricsSungLine *_sung;
    UIView *_fill;
}

- (void)singAt:(double)t font:(UIFont *)mainFont color:(UIColor *)color lights:(BOOL)lights moving:(BOOL)moving {
    NSMutableString *all = [NSMutableString string];
    NSMutableArray<NSDictionary *> *parts = [NSMutableArray array];
    for (NSDictionary *word in self.piece[@"words"]) {
        [all appendString:word[@"sep"] ?: @""];
        NSString *letters = self.lowercase ? [word[@"text"] lowercaseString] : word[@"text"];
        [parts addObject:@{@"loc": @(all.length), @"len": @(letters.length), @"begin": word[@"begin"], @"end": word[@"end"]}];
        [all appendString:letters];
    }
    CGFloat width = CGRectGetWidth(self.bounds);
    UIFont *font = [mainFont fontWithSize:mainFont.pointSize * DateLyricsAdlibSize / DateLyricsAdlibShrink];
    CGFloat wide = PVWidth(all, font) + 1.0;
    if (wide > width) font = [font fontWithSize:font.pointSize * MAX(0.8, width / wide)];
    NSArray<NSDictionary *> *units = DateLyricsSungUnits(all, parts);
    NSArray<NSValue *> *pieces = PVPieces(all, font, width);
    NSRange shown = NSMakeRange(0, all.length);
    if (pieces.count > 1) {
        shown = pieces.firstObject.rangeValue;
        for (NSDictionary *part in parts) for (NSValue *piece in pieces)
            if ([part[@"begin"] doubleValue] <= t && NSLocationInRange([part[@"loc"] unsignedIntegerValue], piece.rangeValue)) shown = piece.rangeValue;
        units = DateLyricsSungUnitsInRange(units, shown);
    }
    color = [color colorWithAlphaComponent:CGColorGetAlpha(color.CGColor) * DateLyricsAdlibAlpha];
    NSString *text = [all substringWithRange:shown];
    self.textAlignment = NSTextAlignmentCenter;
    if (lights && (!_sung || ![_sung showsText:text font:font units:units inLabel:self])) {
        [_sung removeFromSuperview];
        _sung = [[DateLyricsSungLine alloc] initWithLabel:self text:text font:font units:units];
        _fill = nil;
        if (_sung) {
            _fill = PVSungFill(_sung);
            [self addSubview:_sung];
            [_sung singAt:t moving:moving jump:YES];
        }
    } else if (!lights) {
        [_sung removeFromSuperview];
        _sung = nil;
    }
    if (_sung) PVSing(_sung, _fill, font, color, t, moving);
    BOOL whole = !_sung; // letters that cannot be filled, like arabic ones, light up word by word
    NSMutableAttributedString *drawn = [[NSMutableAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: font,
        NSForegroundColorAttributeName: _sung ? UIColor.clearColor : whole ? DateLyricsUnsungColor(color) : color}];
    if (whole) for (NSDictionary *part in parts) {
        NSRange range = NSIntersectionRange(NSMakeRange([part[@"loc"] unsignedIntegerValue], [part[@"len"] unsignedIntegerValue]), shown);
        if (range.length && [part[@"begin"] doubleValue] <= t)
            [drawn addAttribute:NSForegroundColorAttributeName value:color range:NSMakeRange(range.location - shown.location, range.length)];
    }
    self.attributedText = drawn;
}

@end

@class DateLyricsPreviewView;

@interface DateLyricsPreviewView ()
- (void)pv_tick;
@end

// cadisplaylink retains its target; route through a weak box so the view can still dealloc.
@interface PVWeakTarget : NSObject
@property (nonatomic, weak) DateLyricsPreviewView *view;
- (void)tick:(CADisplayLink *)link;
@end

@implementation PVWeakTarget
- (void)tick:(CADisplayLink *)link { [self.view pv_tick]; }
@end

@implementation DateLyricsPreviewView {
    BOOL _card;
    UILabel *_clock;
    CFTimeInterval _lastClockCheck;
    BOOL _off;                     // the tweak is off: no lyrics here either
    DateLyricsPreviewSlot *_slot; // what the lock screen shows then
    BOOL _slotShown;              // it has taken the place of the lyrics
    BOOL _slotLeaves;             // and goes away again right now
    NSUInteger _switches;
    UIView *_viewport;
    UIView *_host;
    // playback-clock smoothing (mirrors the tweak's pause glide / hold / resume ramp).
    double _dispT, _lastSrcT;
    CFTimeInterval _lastTickNow, _modeStart;
    NSInteger _clockMode, _stillFrames;   // 0 follow, 1 glide/paused, 2 hold, 3 ramp
    double _glideBase;
    BOOL _smallStays; // it goes on while the main line changes
    UIView *_outgoing;
    UILabel *_content;
    CALayer *_picture;   // instead of words while nobody sings
    NSMutableArray<UILabel *> *_overlays;
    NSMutableArray<CAGradientLayer *> *_masks;
    NSArray<NSNumber *> *_activeIndices;

    CADisplayLink *_link;
    PVWeakTarget *_target;
    CFTimeInterval _t0;
    double _lastT;
    NSInteger _token;
    CGSize _lastSize;

    NSString *_curKey;
    NSString *_stateKey;
    NSInteger _segLine;
    NSInteger _segMono;
    NSDictionary *_model;
    double _ahead;        // how much the light of this line runs ahead of the song
    double _nextChange;   // nothing on screen changes before this song time

    // the lines that are shown, without ad-libs when those are off.
    NSArray<NSDictionary *> *_shownLines;
    // the current line under the current settings, worked out once per line.
    NSArray<NSDictionary *> *_words;
    NSString *_text;
    NSArray<NSValue *> *_ranges, *_pieces;
    BOOL _wordTimed;

    UIFont *_font;
    CGFloat _textWidth;
    CGFloat _avail;
    CGFloat _overflow;
    BOOL _marquee;
    BOOL _fallback;
    NSArray<NSValue *> *_wordRects;
    DateLyricsSungLine *_sung; // smooth highlight, moving as on the lock screen
    UIView *_sungFill;
    NSArray<NSDictionary *> *_smallLines;
    PVSmallLine *_small; // the ad-lib under the line
}

#pragma mark - Setup

- (instancetype)initWithFrame:(CGRect)frame card:(BOOL)card {
    // a negative width (a caller computing "container width - inset" before the container has been
    // laid out) makes uikit shift the view's bounds origin to compensate, and that offset stays
    // after the frame becomes valid, pushing all content sideways. never accept one.
    frame.size.width = MAX(frame.size.width, 0.0);
    frame.size.height = MAX(frame.size.height, 0.0);
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _card = card;
    _overlays = [NSMutableArray array];
    _masks = [NSMutableArray array];
    _segLine = -1;
    _loopDuration = 42.0;
    _settings = @{};
    _font = [self resolveFont];
    // set once, so both previews show the same moment of the sample when one takes over from the other.
    _t0 = CACurrentMediaTime();

    // text only: no card, no gradient, no border. the lyric and clock sit directly on the page
    // in the system label colour, so they follow light and dark mode on their own.
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = NO;
    if (card) {
        // a native-looking card: the same rounded surface the settings rows use, so the preview
        // reads as its own element without any gradient or border.
        self.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
        self.layer.cornerRadius = 16.0;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
    }
    self.userInteractionEnabled = NO;
    _textColor = UIColor.labelColor;
    self.isAccessibilityElement = NO;

    if (card) {
        _clock = [UILabel new];
        _clock.text = PVClockString();
        _clock.textAlignment = NSTextAlignmentCenter;
        _clock.textColor = [UIColor.labelColor colorWithAlphaComponent:0.92];
        _clock.font = [UIFont systemFontOfSize:96.0 weight:UIFontWeightBold];
        _clock.adjustsFontSizeToFitWidth = YES;
        _clock.minimumScaleFactor = 0.5;
        [self addSubview:_clock];
    }

    _viewport = [UIView new];
    // clip sideways only (the marquee must not spill), but let lines slide freely above and below
    // during a transition, as they do on the lock screen. a mask taller than the slot does this.
    _viewport.clipsToBounds = NO;
    _viewport.layer.mask = [CALayer layer];
    _viewport.layer.mask.backgroundColor = UIColor.blackColor.CGColor;
    [self addSubview:_viewport];

    _host = [UIView new];
    [_viewport addSubview:_host];

    _content = [UILabel new];
    _content.numberOfLines = 1;
    _content.backgroundColor = UIColor.clearColor;
    [_host addSubview:_content];
    return self;
}

- (void)dealloc {
    [_link invalidate];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.origin.x != 0.0 || self.bounds.origin.y != 0.0) {
        CGRect fixed = self.bounds;
        fixed.origin = CGPointZero;
        self.bounds = fixed;
    }
    CGFloat W = CGRectGetWidth(self.bounds), H = CGRectGetHeight(self.bounds);
    if (_card) {
        // the lyric slot is as wide as the lock screen's date view (336 pt on a 390 pt screen:
        // screen width minus 54), so line splitting and the marquee trigger at the same widths.
        // the lock screen stays upright, so a sideways page does not make it wider.
        CGSize screen = [UIScreen mainScreen].bounds.size;
        CGFloat slot = MIN(MIN(screen.width, screen.height) - 54.0, W - 22.0);
        slot = MAX(slot, 1.0);
        _viewport.frame = CGRectMake(floor((W - slot) * 0.5), 14.0, slot, kPVLabelHeight);
        // only the top half of the clock shows, fading out toward the card's bottom edge.
        CGFloat clockH = ceil(_clock.font.lineHeight);
        _clock.frame = CGRectMake(0.0, 31.0, W, clockH);
        CGFloat visible = MAX(H - 31.0, 1.0);
        CAGradientLayer *fade = [CAGradientLayer layer];
        fade.frame = _clock.bounds;
        fade.colors = @[(id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
        fade.startPoint = CGPointMake(0.5, 0.0);
        fade.endPoint = CGPointMake(0.5, 1.0);
        fade.locations = @[@(MIN(0.45 * visible / clockH, 0.99)), @(MIN(visible / clockH, 1.0))];
        _clock.layer.mask = fade;
    } else {
        _viewport.frame = CGRectMake(0.0, 0.0, MAX(W, 1.0), H);
    }
    _host.frame = _viewport.bounds;
    _slot.bounds = _viewport.bounds; // not its frame: it may be on its way out
    _slot.center = _viewport.center;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _viewport.layer.mask.frame = CGRectMake(0.0, -40.0, CGRectGetWidth(_viewport.bounds), CGRectGetHeight(_viewport.bounds) + 80.0);
    [CATransaction commit];

    if (!CGSizeEqualToSize(_lastSize, self.bounds.size)) {
        _lastSize = self.bounds.size;
        [self finishTransitionNow];
        [self redraw];
    }
}

#pragma mark - Public

- (void)setTimeProvider:(double (^)(void))timeProvider {
    _timeProvider = [timeProvider copy];
    _clockMode = 0; _lastSrcT = -1.0; _stillFrames = 0;
    [self finishTransitionNow];
    _curKey = nil;
    _segLine = -1;
}

- (void)setLines:(NSArray<NSDictionary *> *)lines {
    _lines = [lines copy];
    NSDictionary *last = _lines.lastObject;
    double end = [last[@"end"] doubleValue];
    if (end > 1.0) _loopDuration = end + 1.0;
    [self updateShownLines];
    [self redraw];
}

- (void)start {
    if (_link) return;
    _target = [PVWeakTarget new];
    _target.view = self;
    _link = [CADisplayLink displayLinkWithTarget:_target selector:@selector(tick:)];
    _link.preferredFramesPerSecond = 60;
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    if (_slotShown) _link.preferredFramesPerSecond = 1;
    // the song went on while this view was stopped. so may have the lock screen.
    [self redraw];
    if (_off) [_slot refresh];
}

- (void)stop {
    [_link invalidate];
    _link = nil;
    _target = nil;
    [self finishTransitionNow];
}

- (void)applySettings:(NSDictionary *)settings {
    _settings = [settings copy] ?: @{};
    _font = [self resolveFont];
    [self updateShownLines];
    [self finishTransitionNow];
    [self redraw];
    BOOL off = _card && ![self flag:@"Enabled" fallback:YES];
    if (off != _off) [self setOff:off];
}

/// without the tweak the lock screen has its date or its widget there, so this has too.
- (void)setOff:(BOOL)off {
    _off = off;
    NSUInteger switches = ++_switches;
    if (!off) {
        double wait = [self waitForNextLine];
        if (wait <= 0.0) { [self showSlot:NO]; return; }
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            DateLyricsPreviewView *strongSelf = weakSelf;
            if (strongSelf && switches == strongSelf->_switches) [strongSelf showSlot:NO];
        });
        return;
    }
    if (_slotLeaves) [self finishTransitionNow];
    if (!_slot) {
        _slot = [[DateLyricsPreviewSlot alloc] initWithFrame:_viewport.frame];
        _slot.alpha = 0.0;
        [self addSubview:_slot];
        __weak typeof(self) weakSelf = self;
        _slot.ready = ^{
            DateLyricsPreviewView *strongSelf = weakSelf;
            if (strongSelf && strongSelf->_off) [strongSelf showSlot:YES];
        };
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(lockScreenMayHaveChanged)
            name:UIApplicationDidBecomeActiveNotification object:nil];
    }
    // the lyrics go on until it is there. if nobody saw them yet, they do not show up at all.
    if (!_link || !self.window) [self showSlot:YES];
    if (_link) [_slot refresh];
}

/// a line that is about to be over does not come back for a moment. the next one takes the place instead.
- (double)waitForNextLine {
    if (!_slotShown || !_link || !self.window || _shownLines.count == 0) return 0.0;
    _curKey = nil;
    _segLine = -1;
    double t = [self currentTime];
    _model = [self modelAtTime:t];
    double room = [self roomAt:t];
    return room < 0.7 ? MAX(0.0, room) + 0.04 : 0.0;
}

/// the date or the widget comes and goes with the line change of the lyrics, as on the lock screen.
- (void)showSlot:(BOOL)shown {
    if (shown == _slotShown) {
        if (!shown) [_slot clear]; // it was not there yet
        return;
    }
    BOOL moves = _link && self.window;
    UIView *leaving = nil;
    if (shown) {
        [self showSmallLine:nil animated:moves at:_lastT];
        _smallStays = NO;
        if (moves) leaving = [self captureOutgoing];
    }
    if (!leaving) [self finishTransitionNow];
    _slotShown = _slot.shown = shown;
    _host.hidden = shown;
    _link.preferredFramesPerSecond = shown ? 1 : 60; // only the clock goes on
    if (shown) {
        _slot.alpha = 1.0;
        if (leaving) [self changeFrom:leaving to:_slot room:HUGE_VAL];
        return;
    }
    [self redraw];
    if (!moves) { [_slot clear]; return; }
    _slot.alpha = 1.0;
    _slotLeaves = YES;
    _smallStays = NO;
    if (_small) DateLyricsSmallLineArrives(_small);
    [self changeFrom:_slot to:_host room:[self roomAt:_lastT]];
}

- (void)lockScreenMayHaveChanged {
    if (_off && _link) [_slot refresh];
}

#pragma mark - Settings helpers

- (BOOL)flag:(NSString *)key fallback:(BOOL)fallback {
    id v = _settings[key];
    return v ? [v boolValue] : fallback;
}

/// ad-libs can have lines of their own, stay in their line or be left out. so can breaks.
- (void)updateShownLines {
    NSInteger style = _settings[@"AdlibStyle"] ? [_settings[@"AdlibStyle"] integerValue] : DateLyricsAdlibsSecondary;
    BOOL adlibs = style != DateLyricsAdlibsOff;
    NSArray<NSDictionary *> *small = nil;
    BOOL dots = [self flag:@"BreakDots" fallback:YES];
    NSMutableArray<NSDictionary *> *shown = [NSMutableArray array];
    for (NSDictionary *line in style == DateLyricsAdlibsSecondary ? PVLinesWithAdlibLines(_lines, &small) : _lines) {
        if (line[@"break"]) { if (dots) [shown addObject:line]; continue; } // the sample has its own
        NSDictionary *kept = style == DateLyricsAdlibsInLine ? PVInlineAdlibs(line) : adlibs ? line : PVLineWithoutAdlibs(line);
        if (kept) [shown addObject:kept];
    }
    _shownLines = dots ? DateLyricsPreviewLinesWithBreaks(shown) : shown;
    _smallLines = small;
}

- (UIFont *)resolveFont {
    // the real date label is 26.33 pt tall, which only a 22 pt system font produces. the header
    // preview is drawn a little larger (24 pt) for readability, so long lines may wrap or scroll
    // marginally earlier than on the lock screen. the compact nav version is a smaller stand-in.
    CGFloat size = _card ? 22.0 : 18.0;
    UIFont *font = [UIFont systemFontOfSize:size weight:UIFontWeightSemibold];
    if ([self flag:@"UseCustomFont" fallback:NO]) {
        NSString *name = _settings[@"CustomFontName"];
        if ([name isKindOfClass:NSString.class] && name.length > 0) {
            UIFont *custom = [UIFont fontWithName:name size:size];
            if (custom) font = custom;
        }
    }
    return font;
}

#pragma mark - Time -> what to show

/// live mode only. pausing does not freeze the fill and marquee dead: they coast to a stop over
/// 0.20 s (ease-out). on resume they wait until the real clock has caught up to where they
/// stopped, then ramp back to full speed over 0.18 s, exactly as the lock screen does.
- (double)smoothedClock:(double)src now:(CFTimeInterval)now {
    static const double kGlide = 0.20, kRamp = 0.18;
    double dt = now - _lastTickNow;
    _lastTickNow = now;
    if (dt <= 0.0 || dt > 0.25 || _lastSrcT < 0.0) { _dispT = src; _lastSrcT = src; _clockMode = 0; _stillFrames = 0; return src; }
    BOOL moving = (src - _lastSrcT) > 0.0004;
    BOOL jumped = fabs(src - _lastSrcT) > 0.5;   // scrub or track change
    _lastSrcT = src;
    _stillFrames = moving ? 0 : _stillFrames + 1;
    if (jumped) { _clockMode = 0; _dispT = src; return src; }

    switch (_clockMode) {
        case 0:
            _dispT = src;
            if (_stillFrames >= 2) { _clockMode = 1; _modeStart = now; _glideBase = _dispT; }
            break;
        case 1: {
            if (moving) { _clockMode = 2; break; }
            double tau = MIN((now - _modeStart) / kGlide, 1.0);
            _dispT = _glideBase + kGlide * (tau - tau * tau * 0.5);
            break;
        }
        case 2:
            // held: the display is a little ahead of the restarted clock. wait for it.
            if (!moving && _stillFrames >= 2) { _clockMode = 1; _modeStart = now; _glideBase = _dispT; break; }
            if (src >= _dispT - 0.5 * kRamp) { _clockMode = 3; _modeStart = now; }
            break;
        case 3: {
            if (!moving && _stillFrames >= 2) { _clockMode = 1; _modeStart = now; _glideBase = _dispT; break; }
            double u = (now - _modeStart) / kRamp;
            if (u >= 1.0) { _clockMode = 0; _dispT = src; break; }
            _dispT += dt * u;
            break;
        }
    }
    return _dispT;
}

/// live mode follows the song that is actually playing; otherwise loop the built-in sample.
- (double)currentTime {
    CFTimeInterval now = CACurrentMediaTime();
    return _timeProvider ? [self smoothedClock:_timeProvider() now:now] : fmod(now - _t0, MAX(_loopDuration, 8.0));
}

- (void)pv_tick {
    double t = [self currentTime];
    if (_clock && CACurrentMediaTime() - _lastClockCheck > 1.0) {
        _lastClockCheck = CACurrentMediaTime();
        NSString *now = PVClockString();
        if (![now isEqualToString:_clock.text]) _clock.text = now;
        if (_off) [_slot updateDate];
    }
    if (_slotShown) return;

    // while the song is paused or nothing moves, only look often enough to notice a play or a seek.
    // full speed is back shortly before the next change, so that one is still on time.
    BOOL idle = _curKey && (t == _lastT || (t > _lastT && t < _nextChange));
    NSInteger rate = idle && (_stillFrames > kPVPausedFrames || _nextChange - t > 0.3) ? 10 : 60;
    if (_link.preferredFramesPerSecond != rate) _link.preferredFramesPerSecond = rate;
    if (!idle) [self renderAtTime:t animated:YES];
    else [_sung singAt:t + kDateLyricsSungHeadstart moving:_stillFrames < 2 jump:NO]; // a pause also holds a word that is ending
}

/// joins the words of a line and breaks it into pieces when split long lines applies.
- (void)layOutLine:(NSDictionary *)line {
    BOOL lower = [self flag:@"ForceLowercase" fallback:NO];
    NSMutableString *text = [NSMutableString string];
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
    _words = line[@"words"];
    for (NSDictionary *w in _words) {
        NSString *word = w[@"text"] ?: @"";
        if (lower) word = word.lowercaseString;
        // real scores carry each word's own separator (a syllable continues a word with none).
        // an opening bracket or quote can stand before the first word too.
        if (text.length > 0) [text appendString:(w[@"sep"] ?: @" ")];
        else if (w[@"sep"]) [text appendString:[w[@"sep"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]];
        [ranges addObject:[NSValue valueWithRange:NSMakeRange(text.length, word.length)]];
        [text appendString:word];
    }
    _text = text;
    _ranges = ranges;
    _wordTimed = [_words.firstObject[@"begin"] doubleValue] >= 0.0;
    // without word timing nothing says which piece is being sung, so the tweak does not split either.
    NSArray<NSValue *> *pieces = _wordTimed && [self flag:@"SplitLongLines" fallback:NO] ? PVPieces(text, _font, _avail) : nil;
    _pieces = pieces ?: @[[NSValue valueWithRange:NSMakeRange(0, text.length)]];
    _model = nil;
}

/// resolves the line and (when split long lines applies) the piece shown at time t.
/// mirrors the tweak's per-line planning.
- (NSDictionary *)modelAtTime:(double)t {
    NSArray<NSDictionary *> *lines = _shownLines;
    // the tweak advances the line slightly early (the transition needs time to settle) while the
    // syllable fill stays on the true clock; do the same.
    NSInteger L = 0;
    _nextChange = HUGE_VAL;
    for (NSInteger i = 0; i < (NSInteger)lines.count; i++) {
        double begin = [lines[i][@"begin"] doubleValue];
        double lead = t < begin ? [self leadForLine:i] : 0.0;
        if (t + lead < begin) { _nextChange = begin - lead; break; }
        // two lines can begin together, such as a line and its translation. the first one is shown.
        if (begin > [lines[L][@"begin"] doubleValue]) L = i;
    }
    if (L != _segLine) {
        _segLine = L;
        _segMono = 0;
        [self layOutLine:lines[L]];
        // the last words are lit in time when the line leaves before they are sung. this also picks its last piece.
        double end = 0.0, leave = [self leaveOfLine:L end:&end], begin = [lines[L][@"begin"] doubleValue];
        if (_wordTimed && DateLyricsSungHurries(begin, end, leave)) {
            NSMutableArray<NSDictionary *> *hurried = [NSMutableArray arrayWithCapacity:_words.count];
            for (NSDictionary *word in _words) {
                NSMutableDictionary *entry = [word mutableCopy];
                entry[@"sungBegin"] = word[@"begin"]; entry[@"sungEnd"] = word[@"end"];
                for (NSString *key in @[@"begin", @"end"]) entry[key] = @(DateLyricsSungHurry([word[key] doubleValue], begin, end, leave));
                [hurried addObject:entry];
            }
            _words = hurried;
        }
    }

    NSInteger active = -1;
    for (NSInteger i = 0; i < (NSInteger)_words.count; i++) {
        double begin = [_words[i][@"begin"] doubleValue] - _ahead;
        if (t >= begin) active = i; else _nextChange = MIN(_nextChange, begin);
        if (t >= begin && t < begin + _ahead) _nextChange = MIN(_nextChange, begin + _ahead); // the plain highlight does not run ahead
    }
    // never back to an earlier piece of the same line, also not in a gap between words.
    if (active >= 0) {
        for (NSInteger s = _segMono; s < (NSInteger)_pieces.count; s++) {
            if (NSIntersectionRange(_pieces[s].rangeValue, _ranges[active].rangeValue).length > 0) { _segMono = s; break; }
        }
    }
    if (_model && [_model[@"seg"] integerValue] == _segMono) return _model;

    NSRange piece = _pieces[_segMono].rangeValue;
    NSMutableArray<NSDictionary *> *words = [NSMutableArray array];
    for (NSUInteger i = 0; i < _words.count; i++) {
        NSRange r = NSIntersectionRange(_ranges[i].rangeValue, piece);
        if (r.length == 0) continue;
        [words addObject:@{
            @"range": [NSValue valueWithRange:NSMakeRange(r.location - piece.location, r.length)],
            @"begin": _words[i][@"begin"] ?: @0,
            @"end": _words[i][@"end"] ?: @0,
            @"sungBegin": _words[i][@"sungBegin"] ?: _words[i][@"begin"] ?: @0,
            @"sungEnd": _words[i][@"sungEnd"] ?: _words[i][@"end"] ?: @0,
            @"bg": _words[i][@"bg"] ?: @NO,
        }];
    }
    return @{
        @"line": @(L),
        @"seg": @(_segMono),
        @"text": [_text substringWithRange:piece],
        @"words": words,
        @"lineBegin": lines[L][@"begin"] ?: @0,
        @"lineEnd": lines[L][@"end"] ?: @0,
        @"split": @(_pieces.count > 1),
        @"break": lines[L][@"break"] ?: @NO,
        @"adlib": lines[L][@"adlib"] ?: @NO,
    };
}

/// when a line makes way for the next one, by the clock its words are lit with. never when nothing moves.
- (double)leaveOfLine:(NSInteger)index end:(double *)sungEnd {
    double begin = [_shownLines[index][@"begin"] doubleValue], end = begin;
    BOOL ahead = !DateLyricsSungKeepsStill(_text) &&
        self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionLeftToRight;
    for (NSDictionary *word in _shownLines[index][@"words"]) end = MAX(end, [word[@"end"] doubleValue]);
    if (!DateLyricsSungVoices(_shownLines[index][@"words"])) ahead = NO; // not sung in order
    *sungEnd = end;
    _ahead = ahead ? kDateLyricsSungHeadstart : 0.0;
    NSInteger next = index + 1;
    while (next < (NSInteger)_shownLines.count && [_shownLines[next][@"begin"] doubleValue] <= begin) next++;
    if (next >= (NSInteger)_shownLines.count) return HUGE_VAL;
    return [_shownLines[next][@"begin"] doubleValue] - [self leadForLine:next] + _ahead;
}

/// how long before its own time a line comes in, as on the lock screen.
- (double)leadForLine:(NSInteger)index {
    double next = [_shownLines[index][@"begin"] doubleValue], begin = -HUGE_VAL, end = -HUGE_VAL;
    if (index > 0) {
        NSDictionary *line = _shownLines[index - 1];
        if ([line[@"break"] boolValue] || [_shownLines[index][@"break"] boolValue]) return 0.05;
        begin = end = [line[@"begin"] doubleValue];
        for (NSDictionary *word in line[@"words"]) end = MAX(end, [word[@"end"] doubleValue]);
        if (end <= begin) end = [line[@"end"] doubleValue] > begin ? MIN([line[@"end"] doubleValue], next) : next;
    }
    return DateLyricsLineLead(begin, end, next, DateLyricsLineChangeLength(MAX(0.0, next - end)));
}

#pragma mark - Rendering

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    // the small line has a color that does not change by itself.
    if (_small && [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous]) [self redraw];
}

/// draws the current moment from scratch and without a transition: the line, its pieces or the
/// settings they were worked out with have changed.
- (void)redraw {
    _curKey = nil;
    _segLine = -1;
    [self showSmallLine:nil animated:NO at:0.0];
    [self renderAtTime:[self currentTime] animated:NO];
}

- (void)renderAtTime:(double)t animated:(BOOL)animated {
    // without lines the last frame stays: the next song is still being read.
    if (_slotShown || _lines.count == 0 || CGRectGetWidth(_viewport.bounds) < 10.0) return;
    _lastT = t;
    if (_shownLines.count == 0) {
        // nothing but ad-libs, and those are hidden. the lock screen has no lyric to show either.
        [self finishTransitionNow];
        _curKey = @"";
        _nextChange = HUGE_VAL;
        _content.attributedText = nil;
        [self showSmallLine:nil animated:NO at:t];
        _picture.hidden = YES;
        for (UILabel *overlay in _overlays) overlay.hidden = YES;
        return;
    }
    _avail = CGRectGetWidth(_viewport.bounds);

    NSDictionary *model = [self modelAtTime:t];
    NSString *key = [NSString stringWithFormat:@"%@|%@", model[@"line"], model[@"seg"]];

    // an ad-lib comes and goes in its own time, whatever the main line does.
    NSDictionary *small = [self smallLineAtTime:t model:model];
    _smallStays = small && _small.piece == small;
    if (!_curKey || ![key isEqualToString:_curKey]) {
        BOOL animate = animated && _curKey != nil;
        UIView *snapshot = nil;
        if (animate) snapshot = [self captureOutgoing]; else [self finishTransitionNow];
        _curKey = key;
        _stateKey = nil;
        _model = model;
        [self rebuildContent];
        if (animate) [self changeFrom:snapshot to:_host room:[self roomAt:t]];
    }
    _model = model;
    [self updateAppearanceAtTime:t];
    [self showSmallLine:small animated:animated at:t];
}

- (NSDictionary *)smallLineAtTime:(double)t model:(NSDictionary *)model {
    // a line that came in early brings its own along, but one that is still being sung stays.
    double lineTime = MAX(t, [model[@"lineBegin"] doubleValue]);
    NSDictionary *last = nil;
    for (NSDictionary *piece in _smallLines) {
        double begin = [piece[@"begin"] doubleValue], first = [[piece[@"words"] firstObject][@"begin"] doubleValue];
        if (begin > lineTime) { _nextChange = MIN(_nextChange, begin); break; }
        if (last && t < [last[@"sung"] doubleValue] && t < first) { _nextChange = t; break; }
        last = piece;
    }
    if (!last || [model[@"break"] boolValue]) return nil;
    return lineTime < [last[@"end"] doubleValue] || t < [last[@"sung"] doubleValue] ? last : nil;
}

- (void)showSmallLine:(NSDictionary *)piece animated:(BOOL)animated at:(double)t {
    BOOL same = _small && _small.piece == piece, comes = piece && !same;
    if (_small && !same) {
        PVSmallLine *old = _small;
        BOOL alone = [old.above isEqual:_curKey];
        _small = nil;
        if (animated) DateLyricsSmallLineLeaves(old, alone, _font.lineHeight, ^(__unused BOOL finished) { [old removeFromSuperview]; });
        else [old removeFromSuperview];
    }
    DateLyricsMakeRoom(_viewport.layer, CGPointMake(CGRectGetMidX(_viewport.bounds), CGRectGetMidY(_viewport.bounds)),
                       piece ? round(_font.lineHeight * DateLyricsAdlibLift) : 0.0, piece ? DateLyricsAdlibShrink : 1.0, animated);
    if (!piece) return;
    if (comes) {
        _small = [PVSmallLine new];
        _small.piece = piece;
        // it keeps its own size while the place gets smaller.
        CGFloat height = _font.lineHeight * DateLyricsAdlibSize / DateLyricsAdlibShrink;
        _small.bounds = CGRectMake(0.0, 0.0, _avail / DateLyricsAdlibShrink, ceil(height));
        _small.center = CGPointMake(CGRectGetMidX(_viewport.bounds), CGRectGetMidY(_viewport.bounds) + _font.lineHeight * DateLyricsAdlibBelow / DateLyricsAdlibShrink + height / 2.0);
        [_viewport addSubview:_small];
    }
    _small.above = _curKey;
    BOOL lights = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionLeftToRight;
    UIColor *color = [_textColor ?: UIColor.labelColor resolvedColorWithTraitCollection:self.traitCollection];
    _small.lowercase = [self flag:@"ForceLowercase" fallback:NO];
    [UIView performWithoutAnimation:^{ [self->_small singAt:t + kDateLyricsSungHeadstart font:self->_font color:color lights:lights moving:self->_stillFrames < 2]; }];
    if (t < [piece[@"sung"] doubleValue] && t + 0.3 > [[piece[@"words"] firstObject][@"begin"] doubleValue]) _nextChange = t;
    else if (t < [piece[@"sung"] doubleValue]) _nextChange = MIN(_nextChange, [[piece[@"words"] firstObject][@"begin"] doubleValue] - 0.3);
    if (isfinite([piece[@"end"] doubleValue])) _nextChange = MIN(_nextChange, MAX(t, [piece[@"end"] doubleValue]));
    if (!comes || !animated) return;
    DateLyricsSmallLineArrives(_small);
}

/// lays out the content for the current line/segment: width, overflow mode, glyph rects.
- (void)rebuildContent {
    NSString *text = _model[@"text"];
    CGFloat h = CGRectGetHeight(_viewport.bounds);

    _textWidth = PVWidth(text, _font) + 1.0;
    _overflow = MAX(0.0, _textWidth - _avail);
    BOOL overflowing = _textWidth > _avail + 0.5;
    _marquee = overflowing && ![_model[@"split"] boolValue];
    // a part that is still too long: the tweak cuts the end off.
    _fallback = overflowing && !_marquee;

    if (_fallback) {
        _content.frame = CGRectMake(0.0, 0.0, _avail, h);
        _content.textAlignment = NSTextAlignmentCenter;
        _content.lineBreakMode = NSLineBreakByTruncatingTail;
    } else {
        _content.frame = CGRectMake(0.0, 0.0, _textWidth, h);
        _content.textAlignment = NSTextAlignmentLeft;
        _content.lineBreakMode = NSLineBreakByClipping;
    }

    // per-word glyph rectangles, for the gradient fill windows.
    NSMutableArray<NSValue *> *rects = nil;
    if (text.length > 0) {
        NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
        style.alignment = _content.textAlignment;
        style.lineBreakMode = _content.lineBreakMode;
        NSTextStorage *storage = [[NSTextStorage alloc] initWithString:text attributes:@{NSFontAttributeName: _font, NSParagraphStyleAttributeName: style}];
        NSLayoutManager *layout = [NSLayoutManager new];
        NSTextContainer *container = [[NSTextContainer alloc] initWithSize:CGSizeMake(_fallback ? _avail : 10000.0, h)];
        container.lineFragmentPadding = 0.0;
        container.lineBreakMode = _content.lineBreakMode;
        container.maximumNumberOfLines = 1;
        [layout addTextContainer:container];
        [storage addLayoutManager:layout];
        rects = [NSMutableArray array];
        for (NSDictionary *w in _model[@"words"]) {
            NSRange r = [w[@"range"] rangeValue];
            NSRange glyphs = [layout glyphRangeForCharacterRange:r actualCharacterRange:NULL];
            CGRect rect = [layout boundingRectForGlyphRange:glyphs inTextContainer:container];
            [rects addObject:[NSValue valueWithCGRect:rect]];
        }
    }
    _wordRects = rects;
    [_sung removeFromSuperview];
    _sung = nil;
    for (UILabel *overlay in _overlays) overlay.hidden = YES;
    _activeIndices = @[];
}

/// the same drawing as on the lock screen, held at the moment of the song.
- (void)drawBreakAtTime:(double)t {
    if (!_picture) {
        _picture = [CALayer layer];
        [_host.layer addSublayer:_picture];
    }
    double begin = [_model[@"lineBegin"] doubleValue];
    UIColor *color = [_textColor ?: UIColor.labelColor resolvedColorWithTraitCollection:self.traitCollection];
    DateLyricsBreakBuild(_picture, [_settings[@"BreakStyle"] integerValue], _font.pointSize, color, [_model[@"lineEnd"] doubleValue] - begin);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _picture.hidden = NO;
    [CATransaction commit];
    DateLyricsBreakPlace(_picture, CGPointMake(CGRectGetMidX(_host.bounds), CGRectGetMidY(_host.bounds)), CGRectGetWidth(_host.bounds));
    BOOL calm = UIAccessibilityIsReduceMotionEnabled() || NSProcessInfo.processInfo.lowPowerModeEnabled;
    DateLyricsBreakPlay(_picture, t - begin, 0.0, calm, NO);
    _content.attributedText = nil;
    _nextChange = t; // it always moves
}

/// the same moving line as on the lock screen. NO for lines it is not made for.
- (BOOL)singAtTime:(double)t color:(UIColor *)color {
    if (!_sung) {
        NSMutableArray *parts = [NSMutableArray array];
        for (NSDictionary *word in _model[@"words"]) {
            NSRange range = [word[@"range"] rangeValue];
            [parts addObject:@{@"loc": @(range.location), @"len": @(range.length), @"begin": word[@"sungBegin"], @"end": word[@"sungEnd"], @"bg": word[@"bg"]}];
        }
        NSArray *voices = DateLyricsSungVoices(parts);
        if (!voices) return NO;
        NSArray *units = DateLyricsSungUnits(_model[@"text"], voices);
        NSInteger index = [_model[@"line"] integerValue];
        double end = 0.0, leave = [self leaveOfLine:index end:&end];
        units = DateLyricsSungUnitsLeaving(units, [_shownLines[index][@"begin"] doubleValue], end, leave);
        _sung = [[DateLyricsSungLine alloc] initWithLabel:_content text:_model[@"text"] font:_font units:units];
        if (!_sung) return NO;
        _sungFill = PVSungFill(_sung);
        [_content addSubview:_sung];
        [_sung singAt:t + kDateLyricsSungHeadstart moving:_stillFrames < 2 jump:YES];
    }
    t += kDateLyricsSungHeadstart;
    PVSing(_sung, _sungFill, _font, color, t, _stillFrames < 2);
    for (NSDictionary *unit in _sung.units) {
        double begin = [unit[@"begin"] doubleValue];
        if (begin > t) _nextChange = MIN(_nextChange, begin - kDateLyricsSungHeadstart);
    }
    return YES;
}

- (void)updateAppearanceAtTime:(double)t {
    if ([_model[@"break"] boolValue]) { [self drawBreakAtTime:t]; return; }
    if (_picture && !_picture.hidden) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _picture.hidden = YES;
        [CATransaction commit];
    }
    NSString *text = _model[@"text"];
    NSArray<NSDictionary *> *words = _model[@"words"];
    BOOL progressive = _wordRects.count == words.count &&
                       self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionLeftToRight;

    UIColor *bright = _textColor ?: UIColor.labelColor;
    if ([_model[@"adlib"] boolValue]) bright = [bright colorWithAlphaComponent:DateLyricsAdlibAlpha];
    UIColor *dim = DateLyricsUnsungColor(bright), *over = DateLyricsColorOver(bright, YES);
    BOOL sung = progressive && !_fallback && [self singAtTime:t color:bright];
    if (!sung && _sung) {
        [_sung removeFromSuperview];
        _sung = nil;
    }
    if (sung) bright = dim = UIColor.clearColor; // its letters are drawn by the moving line

    // the expensive part (attributed strings, overlay text) only changes when a word starts or
    // ends; between those moments only the gradient edge and marquee offset move.
    NSMutableString *state = [NSMutableString stringWithFormat:@"%d%d%d|", progressive, _fallback, sung];
    NSMutableArray<NSNumber *> *active = [NSMutableArray array];
    for (NSUInteger i = 0; i < words.count; i++) {
        double b = [words[i][@"begin"] doubleValue], e = [words[i][@"end"] doubleValue];
        if (sung) {
            if (b <= t + kDateLyricsSungHeadstart && e > t) [active addObject:@(i)];
        } else if (progressive) {
            if (e <= t) [state appendString:@"c"];
            else if (b <= t) { [state appendString:@"a"]; [active addObject:@(i)]; }
            else [state appendString:@"-"];
        } else {
            [state appendString:(b <= t ? @"b" : @"-")];
        }
    }

    if (![state isEqualToString:_stateKey]) {
        _stateKey = state;
        NSMutableAttributedString *attr = [[NSMutableAttributedString alloc]
            initWithString:text attributes:@{NSFontAttributeName: _font,
                                             NSForegroundColorAttributeName: dim}];
        for (NSDictionary *w in words) {
            double b = [w[@"begin"] doubleValue], e = [w[@"end"] doubleValue];
            BOOL lit = progressive ? (e <= t) : (b <= t);
            if (lit) {
                NSRange r = [w[@"range"] rangeValue];
                if (NSMaxRange(r) <= attr.length) [attr addAttribute:NSForegroundColorAttributeName value:bright range:r];
            }
        }
        _content.attributedText = attr;

        while (_overlays.count < active.count) {
            UILabel *overlay = [UILabel new];
            overlay.numberOfLines = 1;
            overlay.backgroundColor = UIColor.clearColor;
            overlay.userInteractionEnabled = NO;
            CAGradientLayer *mask = [CAGradientLayer layer];
            mask.startPoint = CGPointMake(0.0, 0.5);
            mask.endPoint = CGPointMake(1.0, 0.5);
            mask.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor,
                            (id)UIColor.clearColor.CGColor, (id)UIColor.clearColor.CGColor];
            mask.locations = @[@0.0, @0.0, @0.0, @1.0];
            mask.actions = @{@"locations": NSNull.null, @"bounds": NSNull.null, @"position": NSNull.null};
            overlay.layer.mask = mask;
            [_content addSubview:overlay];
            [_overlays addObject:overlay];
            [_masks addObject:mask];
        }
        for (NSUInteger k = 0; k < _overlays.count; k++) {
            UILabel *overlay = _overlays[k];
            if (sung || k >= active.count) { overlay.hidden = YES; continue; }
            NSRange r = [words[active[k].unsignedIntegerValue][@"range"] rangeValue];
            NSMutableAttributedString *oa = [[NSMutableAttributedString alloc]
                initWithString:text attributes:@{NSFontAttributeName: _font,
                                                 NSForegroundColorAttributeName: UIColor.clearColor}];
            if (NSMaxRange(r) <= oa.length) [oa addAttribute:NSForegroundColorAttributeName value:over range:r];
            overlay.attributedText = oa;
            overlay.textAlignment = _content.textAlignment;
            overlay.lineBreakMode = _content.lineBreakMode;
            overlay.frame = _content.bounds;
            _masks[k].frame = overlay.bounds;
            overlay.hidden = NO;
        }
    }
    _activeIndices = [active copy];

    // gradient fill: a feathered window sweeping across the active word, as in the tweak.
    if (progressive && !sung) {
        CGFloat width = MAX(CGRectGetWidth(_content.bounds), 1.0);
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        for (NSUInteger k = 0; k < _activeIndices.count && k < _masks.count; k++) {
            NSUInteger wi = _activeIndices[k].unsignedIntegerValue;
            CGRect glyph = _wordRects[wi].CGRectValue;
            double b = [words[wi][@"begin"] doubleValue], e = [words[wi][@"end"] doubleValue];
            double fraction = e > b ? MIN(MAX((t - b) / (e - b), 0.0), 1.0) : 1.0;
            CGFloat start = MIN(MAX(CGRectGetMinX(glyph) / width, 0.0), 1.0);
            CGFloat span = MIN(MAX(CGRectGetWidth(glyph) / width, 0.0), 1.0 - start);
            CGFloat feather = MIN(8.0 / width, MAX(1.0 / width, span * 0.5));
            CGFloat edge = MIN(1.0, start + (span + feather) * fraction);
            CGFloat soft = MAX(0.0, edge - feather);
            _masks[k].locations = @[@0.0, @(soft), @(edge), @1.0];
        }
        [CATransaction commit];
    }

    // position: centred if it fits, otherwise the marquee's hold + smoothstep scroll.
    CGFloat x = 0.0;
    BOOL moving = _activeIndices.count > 0;
    if (_marquee) {
        double lineBegin = [_model[@"lineBegin"] doubleValue], lineEnd = [_model[@"lineEnd"] doubleValue];
        double timeline = MAX(lineEnd - lineBegin, 0.001);
        NSInteger next = [_model[@"line"] integerValue] + 1;
        if (next < (NSInteger)_shownLines.count)
            timeline = MAX(0.001, MIN(timeline, [_shownLines[next][@"begin"] doubleValue] - [self leadForLine:next] - lineBegin));
        // without word timing a line lasts until the next one. do not spread its scroll over a long break.
        if (!_wordTimed) timeline = MIN(timeline, MAX(4.0, text.length / 8.0));
        double phase = t - lineBegin;
        NSTimeInterval desired = kDateLyricsFadeLength + kPVMarqueeHoldPad;
        NSTimeInterval needScroll = MAX(kPVMarqueeMinScroll, _overflow / kPVMarqueeMaxSpeed);
        NSTimeInterval maxHold = timeline - needScroll;
        NSTimeInterval hold = maxHold <= 0.0 ? 0.0 : MIN(desired, maxHold);
        double scroll = MAX(timeline - hold, 0.001);
        if (phase <= hold) x = 0.0;
        else if (phase >= timeline) x = -_overflow;
        else {
            double u = (phase - hold) / scroll;
            x = -_overflow * (u * u * (3.0 - 2.0 * u));
            moving = YES;
        }
        if (phase <= hold) _nextChange = MIN(_nextChange, lineBegin + hold);
    } else if (!_fallback) {
        x = (_avail - _textWidth) * 0.5;
    }
    CGRect f = _content.frame;
    if (fabs(f.origin.x - x) > 0.01) { f.origin.x = x; _content.frame = f; }
    if (moving) _nextChange = t;
}

#pragma mark - Transitions

- (void)finishTransitionNow {
    [_host.layer removeAllAnimations];
    _host.transform = CGAffineTransformIdentity;
    _host.alpha = 1.0;
    if (_outgoing) {
        [_outgoing.layer removeAllAnimations];
        [_outgoing removeFromSuperview];
        _outgoing = nil;
    }
    if (_slot) {
        [_slot.layer removeAllAnimations];
        _slot.layer.filters = nil;
        _slot.transform = CGAffineTransformIdentity;
        _slot.alpha = _slotShown ? 1.0 : 0.0;
        if (_slotLeaves) [_slot clear];
        _slotLeaves = NO;
    }
    _token++;
}

/// freezes what is on screen as the outgoing line (finishing any transition in flight first).
- (UIView *)captureOutgoing {
    [self finishTransitionNow];
    UIView *snapshot = [_host snapshotViewAfterScreenUpdates:NO];
    if (!snapshot) return nil;
    snapshot.frame = _host.frame;
    snapshot.userInteractionEnabled = NO;
    [_viewport insertSubview:snapshot belowSubview:_host];
    _outgoing = snapshot;
    return snapshot;
}

/// how long a change may take until the next line comes. none comes while the song stands still.
- (double)roomAt:(double)t {
    NSInteger next = [_model[@"line"] integerValue] + 1;
    if (_stillFrames >= 2 || next >= (NSInteger)_shownLines.count) return HUGE_VAL;
    return [_shownLines[next][@"begin"] doubleValue] - [self leadForLine:next] - t - 0.02;
}

/// the same line change as on the lock screen. only forward: the preview never scrubs backwards.
- (void)changeFrom:(UIView *)out to:(UIView *)in room:(double)room {
    NSInteger token = ++_token;
    // the tweak moves by the date label's own height, ~26.3 pt.
    CGFloat way = kPVLabelHeight * (_smallStays ? DateLyricsAdlibWay : 1.0);
    NSTimeInterval d = DateLyricsPlayLineChange(out, in, way, _font.pointSize, 0.0, room, NO, NO);

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((d + 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        DateLyricsPreviewView *strongSelf = weakSelf;
        if (strongSelf && strongSelf->_token == token) [strongSelf finishTransitionNow];
    });
}

@end
