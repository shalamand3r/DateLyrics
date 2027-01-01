// a line that is being sung, moving the way lyrics do in apple music. the letters never change
// colour: they are cut out of a dim and a bright layer, and the bright one slides along behind them.
// every syllable springs up a little as it starts. a word that is held for long also grows, letter
// by letter, and glows. used on the lock screen and by the preview in settings.
#pragma once
#import <UIKit/UIKit.h>
#import "DateLyricsPreferences.h"

// apple's own distances, for its letters of 34 points. smaller letters move less.
static const CGFloat kDateLyricsSungLetterSize = 34.0;
static const CGFloat kDateLyricsSungLift = 2.0;
static const CGFloat kDateLyricsSungFeather = 30.0;
static const CGFloat kDateLyricsSungGlowRadius = 5.0;
static const CGFloat kDateLyricsSungGlow = 0.4;
static const CGFloat kDateLyricsSungGrowth = 0.14;
static const CGFloat kDateLyricsSungDim = 0.35;
static const double kDateLyricsSungHeadstart = 0.1; // it all runs this much ahead of the song

#pragma mark - springs

/// 0 to 1 without swinging past it. `period` is about how long that takes.
static double DateLyricsSungReach(double t, double period) {
    if (t <= 0.0 || period <= 0.0) return t > 0.0;
    double w = 2.0 * M_PI / period;
    return 1.0 - (1.0 + w * t) * exp(-w * t);
}

/// 1 to 0 on the slow spring that also lifts the syllables: mass 1, stiffness 14, damping 7.
static double DateLyricsSungFall(double t) {
    if (t <= 0.0) return 1.0;
    double decay = 3.5, swing = sqrt(14.0 - decay * decay);
    return exp(-decay * t) * (cos(swing * t) + decay / swing * sin(swing * t));
}

/// right-to-left letters join and run the other way, and emoji have their own colours. such lines
/// keep the plain highlight.
static BOOL DateLyricsSungKeepsStill(NSString *text) {
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if ((c >= 0x0590 && c <= 0x08FF) || (c >= 0xFB1D && c <= 0xFDFF) || (c >= 0xFE70 && c <= 0xFEFC)) return YES;
        if (c == 0xFE0F || (c >= 0xD83C && c <= 0xD83E)) return YES;
    }
    return NO;
}

/// how much a word is held: none up to one second, all of it from two. short words only.
static double DateLyricsSungHeld(NSString *text, NSRange word, double duration) {
    if (word.length > 7 || duration <= 1.0) return 0.0;
    for (NSUInteger i = word.location; i < NSMaxRange(word) && i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        // chinese and japanese are not sung letter by letter.
        if ((c >= 0x3040 && c <= 0x30FF) || (c >= 0x3400 && c <= 0x9FFF) || (c >= 0xF900 && c <= 0xFAFF)) return 0.0;
    }
    return MIN(duration, 2.0) - 1.0;
}

static double DateLyricsSungGlowAt(double t, double duration, double held) {
    double full = kDateLyricsSungGlow * held, period = MIN(duration, 3.0);
    return t < duration ? full * DateLyricsSungReach(t, period)
                        : full * DateLyricsSungReach(duration, period) * DateLyricsSungFall(t - duration);
}

/// where one letter of a held word is. the letters start one after another and settle the same way.
typedef struct { double grown, lifted; } DateLyricsSungLetter;
static double DateLyricsSungLetterDelay(NSUInteger index, NSUInteger count, double duration) {
    return (index + 1) * MIN(0.4 * duration / count, 0.4);
}
static DateLyricsSungLetter DateLyricsSungLetterAt(double t, NSUInteger index, NSUInteger count, double duration) {
    double period = MIN(duration, 3.0), since = t - DateLyricsSungLetterDelay(index, count, duration);
    double up = DateLyricsSungReach(since, period);
    return (DateLyricsSungLetter){up - DateLyricsSungReach(since - 2.0 * duration / count, period), up};
}

#pragma mark - syllables

/// finds the voices of a line: an ad-lib can be sung at the same time as the words next to it. every run
/// of words or ad-libs (`bg`) is a voice with a light of its own. nil when one of them is not sung in order.
static NSArray<NSDictionary *> *DateLyricsSungVoices(NSArray<NSDictionary *> *parts) {
    NSMutableArray *found = [NSMutableArray array];
    NSUInteger voice = 0;
    double lastBegin = -1.0, lastEnd = -1.0;
    for (NSDictionary *part in parts) {
        if (found.count && [part[@"bg"] boolValue] != [[found.lastObject objectForKey:@"bg"] boolValue]) { voice++; lastBegin = lastEnd = -1.0; }
        double begin = [part[@"begin"] doubleValue], end = [part[@"end"] doubleValue];
        if (begin < lastBegin || end < begin || begin < lastEnd - 0.05 || end < lastEnd) return nil;
        lastBegin = begin; lastEnd = end;
        NSMutableDictionary *entry = [part mutableCopy];
        entry[@"voice"] = @(voice);
        [found addObject:entry];
    }
    return voice ? found : parts;
}

/// the syllables of a line, each with the word it belongs to. `parts` have loc, len, begin and end, and
/// their voice when there are more.
static NSArray<NSDictionary *> *DateLyricsSungUnits(NSString *text, NSArray<NSDictionary *> *parts) {
    if (DateLyricsSungKeepsStill(text)) return nil;
    NSMutableArray<NSMutableDictionary *> *units = [NSMutableArray array];
    NSCharacterSet *space = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSUInteger end = 0;
    for (NSDictionary *part in parts) {
        NSRange range = NSMakeRange([part[@"loc"] unsignedIntegerValue], [part[@"len"] unsignedIntegerValue]);
        if (range.location > text.length || range.length > text.length - range.location) return nil;
        while (range.length && [space characterIsMember:[text characterAtIndex:range.location]]) { range.location++; range.length--; }
        while (range.length && [space characterIsMember:[text characterAtIndex:NSMaxRange(range) - 1]]) range.length--;
        if (!range.length) continue;
        if (units.count && range.location < end) return nil; // not in order
        BOOL other = units.count && ![units.lastObject[@"voice"] ?: @0 isEqual:part[@"voice"] ?: @0];
        BOOL joined = units.count && range.location == end && !other;
        end = NSMaxRange(range);
        NSMutableDictionary *unit = [@{@"loc": @(range.location), @"len": @(range.length), @"begin": part[@"begin"] ?: @0, @"end": part[@"end"] ?: @0,
                                       @"word": joined ? units.lastObject[@"word"] : @(units.count)} mutableCopy];
        unit[@"voice"] = part[@"voice"];
        [units addObject:unit];
    }
    for (NSUInteger i = 0; i < units.count;) {
        NSUInteger last = i;
        while (last + 1 < units.count && [units[last + 1][@"word"] isEqual:units[i][@"word"]]) last++;
        NSUInteger from = [units[i][@"loc"] unsignedIntegerValue], to = [units[last][@"loc"] unsignedIntegerValue] + [units[last][@"len"] unsignedIntegerValue];
        double begin = [units[i][@"begin"] doubleValue], length = [units[last][@"end"] doubleValue] - begin;
        double held = DateLyricsSungHeld(text, NSMakeRange(from, to - from), length);
        for (NSUInteger k = i; k <= last; k++) {
            units[k][@"wordLetters"] = @(to - from);
            units[k][@"wordBegin"] = @(begin);
            units[k][@"wordDuration"] = @(length);
            units[k][@"held"] = @(held);
            units[k][@"lead"] = @(to - from <= 2 ? 0.5 : [units[k][@"len"] unsignedIntegerValue] < 3 && k + 1 < units.count ? 0.25 : 0.12);
        }
        if (last + 1 < units.count && ![units[last + 1][@"voice"] ?: @0 isEqual:units[last][@"voice"] ?: @0]) units[last][@"lead"] = @1.0;
        i = last + 1;
    }
    if (units.count) units.lastObject[@"lead"] = @1.0;
    return units.count ? [units copy] : nil;
}

/// the part of a line that shows when a long line is split.
static inline NSArray<NSDictionary *> *DateLyricsSungUnitsInRange(NSArray<NSDictionary *> *units, NSRange visible) {
    NSMutableArray *mapped = [NSMutableArray array];
    for (NSDictionary *unit in units) {
        NSRange part = NSIntersectionRange(visible, NSMakeRange([unit[@"loc"] unsignedIntegerValue], [unit[@"len"] unsignedIntegerValue]));
        if (!part.length) continue;
        NSMutableDictionary *entry = [unit mutableCopy];
        entry[@"loc"] = @(part.location - visible.location);
        entry[@"len"] = @(part.length);
        [mapped addObject:entry];
    }
    if (mapped.count) {
        NSMutableDictionary *last = mapped.lastObject;
        last[@"lead"] = @1.0;
    }
    return mapped.count ? mapped : nil;
}

static CGFloat DateLyricsSungFeather(UIFont *font) {
    return kDateLyricsSungFeather * font.pointSize / kDateLyricsSungLetterSize;
}

/// where the front of the light is after each syllable, starting with where it waits before the first
/// one. it runs a little ahead, and its soft edge trails behind over the letters just sung.
static NSArray<NSNumber *> *DateLyricsSungHeads(NSArray<NSDictionary *> *units, UIFont *font, CGRect (^rectFor)(NSRange range)) {
    if (!units.count) return nil;
    NSMutableArray<NSNumber *> *heads = [NSMutableArray array];
    CGFloat feather = DateLyricsSungFeather(font), head = 0.0;
    for (NSUInteger i = 0; i < units.count; i++) {
        NSDictionary *unit = units[i], *next = i + 1 < units.count ? units[i + 1] : nil;
        CGRect rect = rectFor(NSMakeRange([unit[@"loc"] unsignedIntegerValue], [unit[@"len"] unsignedIntegerValue]));
        if (CGRectIsEmpty(rect)) return nil;
        if (i == 0) [heads addObject:@(head = CGRectGetMinX(rect))];
        CGFloat end = CGRectGetMaxX(rect);
        if (next && ![next[@"word"] isEqual:unit[@"word"]])
            end = CGRectGetMinX(rectFor(NSMakeRange([next[@"loc"] unsignedIntegerValue], [next[@"len"] unsignedIntegerValue])));
        head = MAX(head, end + feather * [unit[@"lead"] doubleValue]);
        [heads addObject:@(head)];
    }
    return heads;
}

/// the syllable being sung, or the last one that was. NSNotFound before the first.
static NSUInteger DateLyricsSungIndex(NSArray<NSDictionary *> *units, double t) {
    NSUInteger found = NSNotFound;
    for (NSUInteger i = 0; i < units.count && [units[i][@"begin"] doubleValue] <= t; i++) found = i;
    return found;
}

/// the syllables of each voice, in the order of the letters.
static NSArray<NSArray<NSDictionary *> *> *DateLyricsSungUnitsByVoice(NSArray<NSDictionary *> *units) {
    NSMutableArray<NSMutableArray *> *voices = [NSMutableArray array];
    id last = nil;
    for (NSDictionary *unit in units) {
        id voice = unit[@"voice"] ?: @0;
        if (![voice isEqual:last]) [voices addObject:[NSMutableArray array]];
        [voices.lastObject addObject:unit];
        last = voice;
    }
    return voices;
}

/// the light of the first voice is called like that of a line with only one.
static NSString *DateLyricsSungLane(NSDictionary *unit) {
    NSUInteger voice = [unit[@"voice"] unsignedIntegerValue];
    return voice ? [NSString stringWithFormat:@"voice %lu", (unsigned long)voice] : @"foreground";
}

/// what each voice that has begun is singing, or sang last.
static NSArray<NSDictionary *> *DateLyricsSungSweeps(NSArray<NSDictionary *> *units, double t) {
    NSMutableArray *sweeps = [NSMutableArray array];
    for (NSArray<NSDictionary *> *voice in DateLyricsSungUnitsByVoice(units)) {
        NSUInteger i = DateLyricsSungIndex(voice, t);
        if (i == NSNotFound) continue;
        NSUInteger from = [voice.firstObject[@"loc"] unsignedIntegerValue], to = [voice.lastObject[@"loc"] unsignedIntegerValue] + [voice.lastObject[@"len"] unsignedIntegerValue];
        [sweeps addObject:@{@"loc": voice[i][@"loc"], @"len": voice[i][@"len"], @"begin": voice[i][@"begin"], @"end": voice[i][@"end"],
                            @"lane": DateLyricsSungLane(voice[i]), @"voiceLoc": @(from), @"voiceLen": @(to - from)}];
    }
    return sweeps.count ? [sweeps copy] : nil;
}

/// the same for a part of the line.
static inline NSArray<NSDictionary *> *DateLyricsSungSweepsInUnits(NSArray<NSDictionary *> *sweeps, NSArray<NSDictionary *> *units) {
    double t = -HUGE_VAL;
    for (NSDictionary *sweep in sweeps) t = MAX(t, [sweep[@"begin"] doubleValue]);
    return DateLyricsSungSweeps(units, t);
}

static CGFloat DateLyricsSungHeadAt(NSArray<NSDictionary *> *units, NSArray<NSNumber *> *heads, double t) {
    NSUInteger i = DateLyricsSungIndex(units, t);
    if (i == NSNotFound || i + 1 >= heads.count) return heads.firstObject.doubleValue;
    double begin = [units[i][@"begin"] doubleValue], end = [units[i][@"end"] doubleValue];
    double part = end > begin ? MIN(1.0, MAX(0.0, (t - begin) / (end - begin))) : 1.0;
    return heads[i].doubleValue + (heads[i + 1].doubleValue - heads[i].doubleValue) * part;
}

#pragma mark - drawing

/// letters that are still to be sung.
static UIColor *DateLyricsUnsungColor(UIColor *color) {
    return [color colorWithAlphaComponent:CGColorGetAlpha(color.CGColor) * kDateLyricsSungDim];
}

/// what to draw on top of the same letters, unsung or already lit, so that together they look like this color.
static UIColor *DateLyricsColorOver(UIColor *color, BOOL unsung) {
    CGFloat whole = CGColorGetAlpha(color.CGColor), below = unsung ? whole * kDateLyricsSungDim : whole;
    return whole > 0.99 ? color : [color colorWithAlphaComponent:(whole - below) / (1.0 - below)];
}

/// where a label of one line puts its letters: by its own font, even if they come from another one.
static CGFloat DateLyricsSungBaseline(UIFont *font, CGFloat height, CGFloat pixel) {
    pixel = MAX(1.0, pixel);
    CGFloat line = ceil(font.lineHeight * pixel) / pixel;
    return (round((height - line) / 2.0 * pixel) + round(font.ascender * pixel)) / pixel;
}

/// some letters of the line, drawn exactly where the whole line has them.
@interface DateLyricsSungLetters : UIView
@property (nonatomic, strong) NSTextStorage *storage;
@property (nonatomic, weak) NSLayoutManager *layout;
@property (nonatomic) NSRange glyphs;
@property (nonatomic) CGPoint origin;
@property (nonatomic) CGFloat fromLeft; // in a held word: how far the letter is from the word's start
@property (nonatomic) double begin;
@property (nonatomic) NSUInteger voice;
@property (nonatomic) CGFloat head; // where the light waits before it
@property (nonatomic) BOOL up;
@end

@implementation DateLyricsSungLetters
- (void)drawRect:(__unused CGRect)rect {
    [self.layout drawGlyphsForGlyphRange:self.glyphs atPoint:self.origin];
}
@end

@interface DateLyricsSungWord : UIView
@property (nonatomic) double begin;
@property (nonatomic) double duration;
@property (nonatomic) double held;
@property (nonatomic) BOOL singing;
@property (nonatomic) BOOL still; // shown as it is at one moment, while the song is paused
@property (nonatomic) double shown;
@property (nonatomic) CFTimeInterval began;
@property (nonatomic) CGFloat width;
@end
@implementation DateLyricsSungWord
@end

@interface DateLyricsSungVoice : NSObject
@property (nonatomic, copy) NSString *lane;
@property (nonatomic, copy) NSArray<NSDictionary *> *units;
@property (nonatomic, copy) NSArray<NSNumber *> *heads;
@property (nonatomic) CGRect brightFrame; // for its bright view, which the owner adds and masks
@property (nonatomic) CGRect lightFrame; // for that mask, which is as wide as the label
@end
@implementation DateLyricsSungVoice
@end

@interface DateLyricsSungLine : UIView
@property (nonatomic, copy, readonly) NSArray<NSDictionary *> *units;
@property (nonatomic, copy, readonly) NSArray<DateLyricsSungVoice *> *voices; // mostly one
@property (nonatomic, strong) UIColor *color;
/// nil when the text does not fit the label, which then has to draw it itself.
- (instancetype)initWithLabel:(UILabel *)label text:(NSString *)text font:(UIFont *)font units:(NSArray<NSDictionary *> *)units;
- (BOOL)showsText:(NSString *)text font:(UIFont *)font units:(NSArray<NSDictionary *> *)units inLabel:(UILabel *)label;
/// starts what has begun by now and takes back what has not. `jump` skips the way there. nothing
/// goes on by itself unless the song is `moving`.
- (void)singAt:(double)t moving:(BOOL)moving jump:(BOOL)jump;
/// the line is over: everything sinks back.
- (void)leave;
/// keeps everything as it is on screen, to take the line to another place.
- (void)hold;
/// shown as still letters before, so its movement has to come in first.
- (void)beginStill;
/// into a still picture, or back into the song. it all goes on below while less and less of it shows, or
/// more and more. `light` is where the light of a voice is on the way, and lifts what it reaches.
- (void)turnStill:(BOOL)still at:(double)t rate:(double)rate start:(CFTimeInterval)start takes:(double)takes light:(CGFloat (^)(NSUInteger voice, double part))light;
@end

@implementation DateLyricsSungLine {
    NSString *_text;
    UIFont *_font;
    CGSize _size;
    NSTextAlignment _alignment;
    CGFloat _part, _margin;
    NSMutableArray<DateLyricsSungLetters *> *_syllables;
    NSMutableArray<DateLyricsSungWord *> *_words;
    double _life, _lifeTo, _lifeTakes; // how much of the movement shows: 1 while it is sung, 0 when still
    CFTimeInterval _lifeAt;
}

- (instancetype)initWithLabel:(UILabel *)label text:(NSString *)text font:(UIFont *)font units:(NSArray<NSDictionary *> *)units {
    CGSize size = label.bounds.size;
    if (!units.count || !text.length || !font || size.width < 1.0) return nil;
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.alignment = label.textAlignment;
    style.lineBreakMode = NSLineBreakByClipping;
    NSTextStorage *storage = [[NSTextStorage alloc] initWithString:text attributes:@{NSFontAttributeName: font, NSParagraphStyleAttributeName: style}];
    NSLayoutManager *layout = [NSLayoutManager new];
    layout.usesFontLeading = NO;
    NSTextContainer *container = [[NSTextContainer alloc] initWithSize:CGSizeMake(size.width, 10000.0)];
    container.lineFragmentPadding = 0.0;
    container.maximumNumberOfLines = 1;
    container.lineBreakMode = NSLineBreakByClipping;
    [layout addTextContainer:container];
    [storage addLayoutManager:layout];
    [layout ensureLayoutForTextContainer:container];
    if (ceil([text sizeWithAttributes:@{NSFontAttributeName: font}].width) > size.width + 1.0) return nil;

    CGRect (^place)(NSRange) = ^CGRect(NSRange range) {
        return [layout boundingRectForGlyphRange:[layout glyphRangeForCharacterRange:range actualCharacterRange:NULL] inTextContainer:container];
    };
    NSMutableArray<DateLyricsSungVoice *> *voices = [NSMutableArray array];
    for (NSArray<NSDictionary *> *own in DateLyricsSungUnitsByVoice(units)) {
        DateLyricsSungVoice *voice = [DateLyricsSungVoice new];
        voice.units = own;
        voice.lane = DateLyricsSungLane(own.firstObject);
        voice.heads = DateLyricsSungHeads(own, font, place);
        if (!voice.heads) return nil;
        [voices addObject:voice];
    }

    CGFloat part = font.pointSize / kDateLyricsSungLetterSize;
    // room for the light around the letters, and for letters that have grown.
    CGFloat margin = ceil(font.lineHeight * kDateLyricsSungGrowth + (3.0 * kDateLyricsSungGlowRadius + kDateLyricsSungLift) * part);
    if (!(self = [super initWithFrame:CGRectInset((CGRect){CGPointZero, size}, -margin, -margin)])) return nil;
    _text = [text copy]; _font = font; _size = size; _alignment = label.textAlignment;
    _units = [units copy]; _voices = voices; _part = part; _margin = margin;
    // two voices meet in the middle of the space between them.
    CGFloat left = 0.0;
    for (NSUInteger i = 0; i < voices.count; i++) {
        CGFloat right = size.width;
        if (i + 1 < voices.count) {
            NSDictionary *last = voices[i].units.lastObject;
            CGRect rect = place(NSMakeRange([last[@"loc"] unsignedIntegerValue], [last[@"len"] unsignedIntegerValue]));
            right = MIN(size.width, MAX(left, (CGRectGetMaxX(rect) + voices[i + 1].heads.firstObject.doubleValue) / 2.0));
        }
        voices[i].brightFrame = CGRectMake(margin + left, 0.0, right - left, size.height + 2.0 * margin);
        voices[i].lightFrame = CGRectMake(-left, 0.0, size.width, size.height + 2.0 * margin);
        left = right;
    }
    _syllables = [NSMutableArray array]; _words = [NSMutableArray array];
    _life = _lifeTo = 1.0;
    self.userInteractionEnabled = NO;

    CGPoint line = CGPointMake(margin, margin + DateLyricsSungBaseline(font, size.height, UIScreen.mainScreen.scale) - [layout locationForGlyphAtIndex:0].y);
    // the curls of handwriting reach far out of their letters.
    BOOL curly = (font.fontDescriptor.symbolicTraits & UIFontDescriptorClassMask) == UIFontDescriptorClassScripts;
    CGFloat around = ceil(font.pointSize * (curly ? 1.0 : 0.4));
    UIView *cut = [[UIView alloc] initWithFrame:self.bounds];

    DateLyricsSungLetters *(^letters)(NSRange, UIView *, CGPoint) = ^DateLyricsSungLetters *(NSRange glyphs, UIView *home, CGPoint homeOrigin) {
        CGRect rect = [layout boundingRectForGlyphRange:glyphs inTextContainer:container];
        CGRect frame = CGRectIntegral(CGRectInset(CGRectOffset(rect, line.x, line.y), -around, -around));
        DateLyricsSungLetters *view = [[DateLyricsSungLetters alloc] initWithFrame:CGRectOffset(frame, -homeOrigin.x, -homeOrigin.y)];
        view.opaque = NO;
        view.backgroundColor = UIColor.clearColor;
        view.storage = storage; view.layout = layout; view.glyphs = glyphs;
        view.origin = CGPointMake(line.x - CGRectGetMinX(frame), line.y - CGRectGetMinY(frame));
        [home addSubview:view];
        return view;
    };

    NSMutableIndexSet *drawn = [NSMutableIndexSet indexSet];
    NSUInteger voice = 0, before = 0; // the syllables of the voices before this one
    for (NSUInteger i = 0; i < units.count;) {
        while (i - before >= voices[voice].units.count) before += voices[voice++].units.count;
        NSUInteger last = i;
        while (last + 1 < units.count && [units[last + 1][@"word"] isEqual:units[i][@"word"]]) last++;
        double held = [units[i][@"held"] doubleValue];
        if (held <= 0.0) {
            for (NSUInteger k = i; k <= last; k++) {
                NSRange glyphs = [layout glyphRangeForCharacterRange:NSMakeRange([units[k][@"loc"] unsignedIntegerValue], [units[k][@"len"] unsignedIntegerValue]) actualCharacterRange:NULL];
                if (!glyphs.length || [drawn containsIndex:glyphs.location]) continue; // one glyph can hold two letters
                [drawn addIndexesInRange:glyphs];
                DateLyricsSungLetters *view = letters(glyphs, cut, CGPointZero);
                view.begin = [units[k][@"begin"] doubleValue];
                view.voice = voice;
                view.head = voices[voice].heads[k - before].doubleValue;
                [_syllables addObject:view];
            }
        } else {
            NSUInteger from = [units[i][@"loc"] unsignedIntegerValue], to = [units[last][@"loc"] unsignedIntegerValue] + [units[last][@"len"] unsignedIntegerValue];
            NSRange all = [layout glyphRangeForCharacterRange:NSMakeRange(from, to - from) actualCharacterRange:NULL];
            CGRect rect = CGRectOffset([layout boundingRectForGlyphRange:all inTextContainer:container], line.x, line.y);
            DateLyricsSungWord *word = [[DateLyricsSungWord alloc] initWithFrame:rect];
            word.begin = [units[i][@"wordBegin"] doubleValue];
            word.duration = [units[i][@"wordDuration"] doubleValue];
            word.held = held;
            word.width = CGRectGetWidth(rect);
            word.layer.shadowColor = UIColor.whiteColor.CGColor;
            word.layer.shadowOffset = CGSizeZero;
            word.layer.shadowRadius = kDateLyricsSungGlowRadius * part;
            word.layer.shadowOpacity = 0.0;
            for (NSUInteger at = from; at < to;) {
                NSRange letter = [text rangeOfComposedCharacterSequenceAtIndex:at], real = letter;
                NSRange glyphs = [layout glyphRangeForCharacterRange:letter actualCharacterRange:&real];
                at = MAX(NSMaxRange(letter), NSMaxRange(real));
                if (!glyphs.length || [drawn containsIndex:glyphs.location]) continue;
                [drawn addIndexesInRange:glyphs];
                DateLyricsSungLetters *view = letters(glyphs, word, rect.origin);
                view.fromLeft = CGRectGetMinX([layout boundingRectForGlyphRange:glyphs inTextContainer:container]) + line.x - CGRectGetMinX(rect);
            }
            [cut addSubview:word];
            [_words addObject:word];
        }
        i = last + 1;
    }
    // signs that belong to no syllable stay where they are.
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByComposedCharacterSequences usingBlock:^(NSString *sign, NSRange range, __unused NSRange enclosing, __unused BOOL *stop) {
        if (![sign stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) return;
        NSRange glyphs = [layout glyphRangeForCharacterRange:range actualCharacterRange:NULL];
        if (!glyphs.length || [drawn containsIndex:glyphs.location]) return;
        [drawn addIndexesInRange:glyphs];
        letters(glyphs, cut, CGPointZero);
    }];
    self.maskView = cut;
    return self;
}

- (void)setColor:(UIColor *)color {
    _color = color;
    self.backgroundColor = DateLyricsUnsungColor(color);
}

- (BOOL)showsText:(NSString *)text font:(UIFont *)font units:(NSArray<NSDictionary *> *)units inLabel:(UILabel *)label {
    return CGSizeEqualToSize(_size, label.bounds.size) && _alignment == label.textAlignment && [_text isEqualToString:text] &&
        [_font isEqual:font] && (_units == units || [_units isEqualToArray:units]);
}

- (void)spring:(CALayer *)layer path:(NSString *)path to:(double)to stiffness:(double)stiffness damping:(double)damping jump:(BOOL)jump {
    CALayer *shown = layer.presentationLayer ?: layer;
    double from = [[shown valueForKeyPath:path] doubleValue];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [layer removeAnimationForKey:path];
    [layer setValue:@(to) forKeyPath:path];
    if (!jump && fabs(from - to) > 0.001) {
        CASpringAnimation *spring = [CASpringAnimation animationWithKeyPath:path];
        spring.fromValue = @(from);
        spring.toValue = @(to);
        spring.mass = 1.0;
        spring.stiffness = stiffness;
        spring.damping = damping;
        spring.duration = MIN(3.0, spring.settlingDuration);
        spring.preferredFrameRateRange = CAFrameRateRangeMake(20, 60, 30);
        [layer addAnimation:spring forKey:path];
    }
    [CATransaction commit];
}

- (CATransform3D)transformOf:(DateLyricsSungLetters *)view in:(DateLyricsSungWord *)word index:(NSUInteger)index count:(NSUInteger)count at:(double)t life:(double)life {
    DateLyricsSungLetter letter = DateLyricsSungLetterAt(t, index, count, word.duration);
    CGFloat more = kDateLyricsSungGrowth * word.held * letter.grown * life, height = CGRectGetHeight(word.bounds);
    // the letters move half as far apart as their size alone would push them, and rise a little.
    CGFloat x = more * (view.fromLeft - word.width / 2.0) / 2.0;
    CGFloat y = -more * height * 0.25 - kDateLyricsSungLift * _part * letter.lifted * life;
    return CATransform3DScale(CATransform3DMakeTranslation(x, y, 0.0), 1.0 + more, 1.0 + more, 1.0);
}

- (void)start:(DateLyricsSungWord *)word at:(double)since moving:(BOOL)moving {
    word.singing = YES;
    word.still = !moving;
    word.shown = since;
    word.began = CACurrentMediaTime() - since;
    NSUInteger count = word.subviews.count;
    if (!count) return;
    double settle = DateLyricsSungLetterDelay(count - 1, count, word.duration) + 2.0 * word.duration / count + 1.2 * MIN(word.duration, 3.0);
    double total = MAX(settle, word.duration + 2.0), left = total - since;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    NSUInteger steps = moving && left > 0.05 ? (NSUInteger)MIN(240.0, ceil(left * 30.0)) : 0;
    CAKeyframeAnimation *(^play)(NSString *, id (^)(double)) = ^CAKeyframeAnimation *(NSString *path, id (^value)(double)) {
        NSMutableArray *values = [NSMutableArray arrayWithCapacity:steps + 1];
        for (NSUInteger i = 0; i <= steps; i++) [values addObject:value(since + left * i / steps)];
        CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:path];
        animation.values = values;
        animation.duration = left;
        animation.calculationMode = kCAAnimationLinear;
        animation.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
        return animation;
    };
    [word.subviews enumerateObjectsUsingBlock:^(__kindof UIView *view, NSUInteger index, __unused BOOL *stop) {
        [view.layer removeAllAnimations];
        view.layer.transform = moving ? CATransform3DMakeTranslation(0.0, -kDateLyricsSungLift * self->_part, 0.0) : [self transformOf:view in:word index:index count:count at:since life:1.0];
        if (steps) [view.layer addAnimation:play(@"transform", ^id(double t) {
            return [NSValue valueWithCATransform3D:[self transformOf:view in:word index:index count:count at:t life:1.0]];
        }) forKey:@"transform"];
    }];
    [word.layer removeAllAnimations];
    word.layer.shadowOpacity = moving ? 0.0 : DateLyricsSungGlowAt(since, word.duration, word.held);
    if (steps) [word.layer addAnimation:play(@"shadowOpacity", ^id(double t) {
        return @(DateLyricsSungGlowAt(t, word.duration, word.held));
    }) forKey:@"shadowOpacity"];
    [CATransaction commit];
}

/// back to how it is before it is sung.
- (void)rest:(DateLyricsSungWord *)word in:(double)period {
    word.singing = NO;
    double w = 2.0 * M_PI / period;
    for (UIView *view in word.subviews) {
        NSValue *shown = [NSValue valueWithCATransform3D:(view.layer.presentationLayer ?: view.layer).transform];
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [view.layer removeAllAnimations];
        view.layer.transform = CATransform3DIdentity;
        CASpringAnimation *spring = [CASpringAnimation animationWithKeyPath:@"transform"];
        spring.fromValue = shown;
        spring.toValue = [NSValue valueWithCATransform3D:CATransform3DIdentity];
        spring.stiffness = w * w;
        spring.damping = 2.0 * w;
        spring.duration = MIN(3.0, spring.settlingDuration);
        spring.preferredFrameRateRange = CAFrameRateRangeMake(20, 60, 30);
        [view.layer addAnimation:spring forKey:@"transform"];
        [CATransaction commit];
    }
    [self spring:word.layer path:@"shadowOpacity" to:0.0 stiffness:w * w damping:2.0 * w jump:NO];
}

- (void)singAt:(double)t moving:(BOOL)moving jump:(BOOL)jump {
    if (UIAccessibilityIsReduceMotionEnabled()) return; // the light alone tells enough
    for (DateLyricsSungLetters *view in _syllables) {
        BOOL up = t >= view.begin;
        if (up == view.up) continue;
        view.up = up;
        [self spring:view.layer path:@"transform.translation.y" to:up ? -kDateLyricsSungLift * _part : 0.0 stiffness:14.0 damping:7.0 jump:jump];
    }
    for (DateLyricsSungWord *word in _words) {
        double since = t - word.begin;
        if (since < 0.0) {
            if (word.singing) [self rest:word in:1.5];
        } else if (!word.singing || word.still == moving || (moving ? fabs(CACurrentMediaTime() - word.began - since) > 0.6 : since != word.shown)) {
            [self start:word at:since moving:moving];
        }
    }
}

- (void)leave {
    for (DateLyricsSungLetters *view in _syllables) {
        if (!view.up) continue;
        view.up = NO;
        [self spring:view.layer path:@"transform.translation.y" to:0.0 stiffness:14.0 damping:7.0 jump:NO];
    }
    for (DateLyricsSungWord *word in _words) if (word.singing) [self rest:word in:1.5];
}

- (double)lifeNow {
    double part = _lifeTakes > 0.0 ? MIN(1.0, MAX(0.0, (CACurrentMediaTime() - _lifeAt) / _lifeTakes)) : 1.0;
    return _life + (_lifeTo - _life) * part * part * (3.0 - 2.0 * part);
}

- (void)hold {
    for (DateLyricsSungLetters *view in _syllables)
        [self spring:view.layer path:@"transform.translation.y" to:[[(view.layer.presentationLayer ?: view.layer) valueForKeyPath:@"transform.translation.y"] doubleValue] stiffness:1.0 damping:1.0 jump:YES];
    _life = _lifeTo = [self lifeNow];
}

- (void)beginStill {
    _life = _lifeTo = 0.0;
}

- (void)turnStill:(BOOL)still at:(double)t rate:(double)rate start:(CFTimeInterval)start takes:(double)takes light:(CGFloat (^)(NSUInteger voice, double part))light {
    double from = [self lifeNow], to = still ? 0.0 : 1.0;
    _life = from; _lifeTo = to; _lifeTakes = takes; _lifeAt = start;
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    double (^ease)(double) = ^double(double part) { part = MIN(1.0, MAX(0.0, part)); return part * part * (3.0 - 2.0 * part); };
    NSUInteger steps = (NSUInteger)MAX(2.0, ceil(takes * 60.0));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    void (^play)(CALayer *, NSString *, id (^)(double)) = ^(CALayer *layer, NSString *path, id (^value)(double)) {
        NSMutableArray *values = [NSMutableArray arrayWithCapacity:steps + 1];
        for (NSUInteger i = 0; i <= steps; i++) [values addObject:value((double)i / steps)];
        CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:path];
        animation.values = values;
        animation.duration = takes;
        animation.beginTime = [layer convertTime:start fromLayer:nil];
        animation.calculationMode = kCAAnimationLinear;
        animation.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
        [layer removeAllAnimations];
        [layer setValue:values.lastObject forKeyPath:path];
        [layer addAnimation:animation forKey:path];
    };
    double lift = -kDateLyricsSungLift * _part;
    for (DateLyricsSungLetters *view in _syllables) {
        double y = [[view.layer valueForKeyPath:@"transform.translation.y"] doubleValue];
        double end = !still && t + rate * takes >= view.begin ? lift : 0.0, reached = 2.0;
        // the light still has to come by: then it lifts them like any other, just for a moment.
        if (still && y > lift * 0.25)
            for (NSUInteger i = 0; i <= steps && reached > 1.0; i++)
                if (light(view.voice, (double)i / steps) > view.head + 0.5) reached = (double)i / steps;
        if (fabs(y) < 0.001 && end == 0.0 && reached > 1.0) continue;
        play(view.layer, @"transform.translation.y", ^id(double part) {
            return @(y + (end - y) * ease(part) + lift * ease((part - reached) / 0.3) * (1.0 - ease(part)));
        });
    }
    for (DateLyricsSungWord *word in _words) {
        NSUInteger count = word.subviews.count;
        double since = t - word.begin;
        if (!count || since + rate * takes <= 0.0) continue;
        word.singing = NO;
        [word.subviews enumerateObjectsUsingBlock:^(__kindof UIView *view, NSUInteger index, __unused BOOL *stop) {
            play(view.layer, @"transform", ^id(double part) {
                return [NSValue valueWithCATransform3D:[self transformOf:view in:word index:index count:count at:since + rate * takes * part life:from + (to - from) * ease(part)]];
            });
        }];
        play(word.layer, @"shadowOpacity", ^id(double part) {
            return @(DateLyricsSungGlowAt(since + rate * takes * part, word.duration, word.held) * (from + (to - from) * ease(part)));
        });
    }
    [CATransaction commit];
}

@end

#pragma mark - from line to line

/// 0 when the lines follow each other at once, 1 after a pause of three quarters of a second.
static double DateLyricsLineCalm(double gap) {
    return gap < 0.2 ? 0.0 : (MIN(gap, 0.75) - 0.2) / 0.55;
}

static const double kDateLyricsFadeLength = 0.33; // what takes its place when motion is reduced

/// how long the lines need to come to rest.
static double DateLyricsLineSettle(double gap) {
    return 0.68 + 0.5 * DateLyricsLineCalm(gap);
}

/// how long a line change after a pause of `gap` takes.
static double DateLyricsLineChangeLength(double gap) {
    return UIAccessibilityIsReduceMotionEnabled() ? kDateLyricsFadeLength : DateLyricsLineSettle(gap);
}

/// how long before its own time a line comes in, so that it is there when it is sung. the line
/// before it has to be sung by then, but for its last half second.
static double DateLyricsLineLead(double begin, double sungEnd, double nextBegin, double settle) {
    return MAX(0.05, MIN(settle, MIN(nextBegin - sungEnd + 0.5, (nextBegin - begin) / 2.0)));
}

/// whether a line only leaves a moment before its end. with more of it left another voice sings over
/// it, and then its words keep their own time.
static BOOL DateLyricsSungHurries(double begin, double end, double leave) {
    return leave > begin && end > leave && end - leave < 0.55;
}

/// a line that leaves before it is all sung is lit to its end in its last quarter second. this is
/// when that lights what is sung at `t`, for a line that is sung from `begin` to `end`.
static double DateLyricsSungHurry(double t, double begin, double end, double leave) {
    double from = MAX(begin, leave - 0.25);
    return !DateLyricsSungHurries(begin, end, leave) || t <= from ? t : from + (MIN(t, end) - from) * (leave - from) / (end - from);
}

/// the same for its syllables. held words still grow as much as they would.
static NSArray<NSDictionary *> *DateLyricsSungUnitsLeaving(NSArray<NSDictionary *> *units, double begin, double end, double leave) {
    if (!DateLyricsSungHurries(begin, end, leave)) return units;
    NSMutableArray *hurried = [NSMutableArray array];
    for (NSDictionary *unit in units) {
        NSMutableDictionary *entry = [unit mutableCopy];
        for (NSString *key in @[@"begin", @"end", @"wordBegin"]) entry[key] = @(DateLyricsSungHurry([unit[key] doubleValue], begin, end, leave));
        [hurried addObject:entry];
    }
    return [hurried copy];
}

@interface NSObject (DateLyricsBlur)
+ (id)filterWithType:(NSString *)type;
@end

/// apple music's lines are out of focus while they are not sung.
static void DateLyricsBlur(UIView *view, CGFloat from, CGFloat to) {
    Class kind = NSClassFromString(@"CAFilter");
    if (![kind respondsToSelector:@selector(filterWithType:)] || view.layer.filters.count || UIAccessibilityDarkerSystemColorsEnabled()) return;
    id blur = [kind filterWithType:@"gaussianBlur"];
    if (!blur) return;
    [blur setValue:@"dateLyricsBlur" forKey:@"name"];
    [blur setValue:@(to) forKey:@"inputRadius"];
    NSArray *filters = @[blur];
    CALayer *layer = view.layer;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [CATransaction setCompletionBlock:^{
        if (to <= 0.0) layer.filters = nil;
    }];
    layer.filters = filters;
    CABasicAnimation *focus = [CABasicAnimation animationWithKeyPath:@"filters.dateLyricsBlur.inputRadius"];
    focus.fromValue = @(from);
    focus.toValue = @(to);
    focus.duration = 0.12;
    focus.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.33 :0.0 :0.2 :0.1];
    [layer addAnimation:focus forKey:@"dateLyricsBlur"];
    [CATransaction commit];
}

/// everything in the place of the lyrics goes up by `lift` and gets smaller or larger around a point of it.
static void DateLyricsMakeRoom(CALayer *home, CGPoint around, CGFloat lift, CGFloat size, BOOL moves) {
    CGRect bounds = home.bounds; // the transform starts from the anchor
    CGFloat x = around.x - CGRectGetMinX(bounds) - home.anchorPoint.x * CGRectGetWidth(bounds), y = around.y - CGRectGetMinY(bounds) - home.anchorPoint.y * CGRectGetHeight(bounds);
    CATransform3D to = CATransform3DScale(CATransform3DMakeTranslation(x * (1.0 - size), y * (1.0 - size) - lift, 0.0), size, size, 1.0);
    if (CATransform3DEqualToTransform(home.sublayerTransform, to)) return;
    CATransform3D from = ((CALayer *)(home.presentationLayer ?: home)).sublayerTransform;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [home removeAnimationForKey:@"dateLyricsRoom"];
    home.sublayerTransform = to;
    if (moves && !UIAccessibilityIsReduceMotionEnabled()) {
        CASpringAnimation *spring = [CASpringAnimation animationWithKeyPath:@"sublayerTransform"];
        spring.fromValue = [NSValue valueWithCATransform3D:from];
        spring.toValue = [NSValue valueWithCATransform3D:to];
        spring.stiffness = 170.0;
        spring.damping = 24.0;
        spring.duration = MIN(1.0, spring.settlingDuration);
        [home addAnimation:spring forKey:@"dateLyricsRoom"];
    }
    [CATransaction commit];
}

/// both lines move up on one spring, the new one a moment later. the old one dims, shrinks a little
/// and goes out of focus. `gap` is the pause between them, and `room` how long until the line after
/// them: the spring gets shorter when that is soon. returns how long it takes.
static double DateLyricsAppleLineChange(UIView *outgoing, UIView *incoming, CGFloat height, CGFloat pointSize, double gap, double room, BOOL back) {
    double calm = DateLyricsLineCalm(gap), settle = DateLyricsLineSettle(gap);
    double hurry = MIN(1.0, MAX(0.2, room - 0.05) / settle);
    double w = 2.0 * M_PI / (0.48 + 0.27 * calm) / hurry, ratio = 0.78 + 0.12 * (1.0 - calm);
    settle *= hurry;
    CGFloat way = back ? -height : height, part = pointSize / kDateLyricsSungLetterSize;
    UISpringTimingParameters *(^spring)(double, double) = ^(double stiffness, double damping) {
        return [[UISpringTimingParameters alloc] initWithMass:1.0 stiffness:stiffness damping:damping initialVelocity:CGVectorMake(0.0, 0.0)];
    };
    incoming.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0.0, way), 0.98, 0.98);
    incoming.alpha = 0.0;
    UIViewPropertyAnimator *leave = [[UIViewPropertyAnimator alloc] initWithDuration:settle timingParameters:spring(w * w, 2.0 * ratio * w)];
    [leave addAnimations:^{
        outgoing.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0.0, -way), 0.98, 0.98);
    }];
    UIViewPropertyAnimator *arrive = [[UIViewPropertyAnimator alloc] initWithDuration:settle timingParameters:spring(w * w, 2.0 * ratio * w)];
    [arrive addAnimations:^{
        incoming.transform = CGAffineTransformIdentity;
    }];
    UIViewPropertyAnimator *light = [[UIViewPropertyAnimator alloc] initWithDuration:settle timingParameters:spring(100.0 / (hurry * hurry), 18.0 / hurry)];
    [light addAnimations:^{
        outgoing.alpha = 0.0;
        incoming.alpha = 1.0;
    }];
    [leave startAnimation];
    [arrive startAnimationAfterDelay:0.05];
    [light startAnimation];
    DateLyricsBlur(outgoing, 0.0, 3.0 * part);
    DateLyricsBlur(incoming, 2.0 * part, 0.0);
    return settle + 0.05;
}

/// plays a line change, for the lock screen and the settings alike. apple music's, a short fade when motion is
/// reduced, and a quick way up while the song is dragged. returns how long it takes.
static double DateLyricsPlayLineChange(UIView *outgoing, UIView *incoming, CGFloat height, CGFloat pointSize, double gap, double room, BOOL back, BOOL dragged) {
    BOOL calm = UIAccessibilityIsReduceMotionEnabled();
    if (!calm && !dragged) return DateLyricsAppleLineChange(outgoing, incoming, height, pointSize, gap, room, back);
    double length = dragged ? 0.16 : MIN(kDateLyricsFadeLength, MAX(0.2, room));
    UIViewAnimationOptions options = UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction;
    incoming.alpha = 0.0;
    if (calm) {
        // the new line starts before the old one is gone, so the place is never empty.
        [UIView animateWithDuration:length * 0.58 delay:0.0 options:options | UIViewAnimationOptionCurveEaseInOut animations:^{ outgoing.alpha = 0.0; } completion:nil];
        [UIView animateWithDuration:length * 0.7 delay:length * 0.3 options:options | UIViewAnimationOptionCurveEaseOut animations:^{ incoming.alpha = 1.0; } completion:nil];
        return length;
    }
    CGFloat way = back ? -height : height;
    incoming.transform = CGAffineTransformMakeTranslation(0.0, way);
    [UIView animateWithDuration:length delay:0.0 options:options | UIViewAnimationOptionCurveEaseInOut animations:^{
        incoming.transform = CGAffineTransformIdentity;
        incoming.alpha = 1.0;
        outgoing.transform = CGAffineTransformMakeTranslation(0.0, -way);
        outgoing.alpha = 0.0;
    } completion:nil];
    return length;
}

/// lets a small ad-lib line that was just put in its place come in.
static void DateLyricsSmallLineArrives(UIView *line) {
    line.alpha = 0.0;
    line.transform = UIAccessibilityIsReduceMotionEnabled() ? CGAffineTransformIdentity : CGAffineTransformScale(CGAffineTransformMakeTranslation(0.0, 7.0), 0.96, 0.96);
    [UIView animateWithDuration:0.5 delay:0.05 usingSpringWithDamping:0.9 initialSpringVelocity:0.0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        line.alpha = 1.0;
        line.transform = CGAffineTransformIdentity;
    } completion:nil];
}

/// it follows its main line up, unless that stays (`alone`).
static void DateLyricsSmallLineLeaves(UIView *line, BOOL alone, CGFloat lineHeight, void (^gone)(BOOL)) {
    CGFloat way = alone ? 5.0 : lineHeight * 0.8;
    [UIView animateWithDuration:alone ? 0.28 : 0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:^{
        line.alpha = 0.0;
        if (!UIAccessibilityIsReduceMotionEnabled()) line.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0.0, -way), 0.96, 0.96);
    } completion:gone];
}
