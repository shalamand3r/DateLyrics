#pragma once
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "DateLyricsBreaks.h"

// the pictures shown while nobody sings. the tweak and its settings page draw them with this file.
//
// a picture is a few plain layers and a list of moves. a move changes one value of one layer, either
// over the whole break or again and again. the display server plays the moves, so the tweak sleeps,
// and any moment can also be drawn without movement, which is what always-on gets.

// these numbers are saved in the settings. the ones in between were styles that are gone.
typedef NS_ENUM(NSInteger, DateLyricsBreakStyle) {
    DateLyricsBreakStyleBars = 0,
    DateLyricsBreakStyleSheet = 2,
    DateLyricsBreakStyleRecord = 4,
};

/// the styles in the order of the settings.
static inline NSArray<NSNumber *> *DateLyricsBreakStyles(void) {
    return @[@(DateLyricsBreakStyleBars), @(DateLyricsBreakStyleRecord), @(DateLyricsBreakStyleSheet)];
}

static inline NSArray<NSString *> *DateLyricsBreakStyleNames(void) {
    return @[@"Dancing Bars", @"Record", @"Sheet Music"];
}

/// whoever had a style that is gone gets the bars.
static inline NSInteger DateLyricsBreakKnownStyle(NSInteger style) {
    return [DateLyricsBreakStyles() containsObject:@(style)] ? style : DateLyricsBreakStyleBars;
}

static const float DateLyricsBreakDim = 0.32f;          // like words that are still to come
static const CGFloat DateLyricsBreakPictureHeight = 24; // for a 22 point font, everything else scales

typedef NS_ENUM(NSInteger, DateLyricsBreakMoveKind) {
    DateLyricsBreakMoveFill,   // over the whole break
    DateLyricsBreakMoveLoop,   // again and again
    DateLyricsBreakMovePop,    // at one moment of the break, and never in a still picture
};

// values are plain numbers. times run from 0 to 1 and are even when left out.
static inline void DateLyricsBreakMove(CALayer *root, CALayer *layer, NSString *path, DateLyricsBreakMoveKind kind,
                                       double seconds, NSArray<NSNumber *> *values, NSArray<NSNumber *> *times) {
    if (!times) {
        NSMutableArray *even = [NSMutableArray array];
        for (NSUInteger i = 0; i < values.count; i++) [even addObject:@((double)i / (values.count - 1))];
        times = even;
    }
    [(NSMutableArray *)[root valueForKey:@"dlMoves"] addObject:@{@"layer": layer, @"path": path, @"kind": @(kind),
                                                                 @"seconds": @(seconds), @"values": values, @"times": times}];
}

static inline CALayer *DateLyricsBreakGroup(CALayer *parent, CGRect frame) {
    CALayer *group = [CALayer layer];
    group.frame = frame;
    [parent addSublayer:group];
    return group;
}

static inline CALayer *DateLyricsBreakRounded(CALayer *parent, CGRect frame, CGColorRef color) {
    CALayer *shape = DateLyricsBreakGroup(parent, frame);
    shape.backgroundColor = color;
    shape.cornerRadius = MIN(CGRectGetWidth(frame), CGRectGetHeight(frame)) / 2;
    shape.cornerCurve = kCACornerCurveContinuous;
    return shape;
}

static inline CAShapeLayer *DateLyricsBreakShape(CALayer *parent, CGRect frame, CGPathRef path, CGColorRef fill, CGColorRef stroke, CGFloat width) {
    CAShapeLayer *shape = [CAShapeLayer layer];
    shape.frame = frame;
    shape.path = path;
    shape.fillColor = fill;
    shape.strokeColor = stroke;
    shape.lineWidth = width;
    shape.lineCap = kCALineCapRound;
    shape.contentsScale = UIScreen.mainScreen.scale;
    [parent addSublayer:shape];
    return shape;
}

// one of several parts that light up one after the other.
static inline void DateLyricsBreakLight(CALayer *root, CALayer *part, NSUInteger index, NSUInteger count) {
    NSArray *times = @[@0, @((double)index / count), @((double)(index + 1) / count), @1];
    DateLyricsBreakMove(root, part, @"opacity", DateLyricsBreakMoveFill, 0, @[@(DateLyricsBreakDim), @(DateLyricsBreakDim), @1, @1], times);
}

static inline NSArray<NSNumber *> *DateLyricsBreakSamples(NSUInteger count, double (^value)(double turn)) {
    NSMutableArray *samples = [NSMutableArray arrayWithCapacity:count + 1];
    for (NSUInteger i = 0; i <= count; i++) [samples addObject:@(value((double)i / count))];
    return samples;
}

// what moves with the music. an amount goes from low (quiet) to high (loud) with the notes from first
// to last, nine in all from deep to high. rest is what it is without music. an ear is a value of a
// layer that shows one amount.

static inline NSUInteger DateLyricsBreakAmount(CALayer *root, double low, double high, double rest, NSUInteger first, NSUInteger last) {
    NSMutableArray *amounts = [root valueForKey:@"dlAmounts"];
    [amounts addObject:@[@(low), @(high), @(rest), @(first), @(last), @NO, @NO]];
    return amounts.count - 1;
}

static inline void DateLyricsBreakEar(CALayer *root, CALayer *layer, NSString *path, NSUInteger amount, NSDictionary *move) {
    NSMutableDictionary *ear = [@{@"layer": layer, @"path": path, @"amount": @(amount)} mutableCopy];
    if (move) ear[@"move"] = move;
    [(NSMutableArray *)[root valueForKey:@"dlEars"] addObject:ear];
}

/// the last movement that was added is a dance of its own. music can take its place.
static inline void DateLyricsBreakMoveHears(CALayer *root, double low, double high, NSUInteger first, NSUInteger last) {
    NSDictionary *move = [(NSArray *)[root valueForKey:@"dlMoves"] lastObject];
    DateLyricsBreakEar(root, move[@"layer"], move[@"path"], DateLyricsBreakAmount(root, low, high, 0, first, last), move);
}

/// something that only moves with music, and is still otherwise.
static inline void DateLyricsBreakHears(CALayer *root, CALayer *layer, NSString *path, double low, double high, double rest, NSUInteger first, NSUInteger last) {
    [layer setValue:@(rest) forKeyPath:path];
    DateLyricsBreakEar(root, layer, path, DateLyricsBreakAmount(root, low, high, rest, first, last), nil);
}

// 5: it is only pushed on. 6: it swings.
static inline void DateLyricsBreakMarkLastAmount(CALayer *root, NSUInteger place) {
    NSMutableArray<NSArray *> *amounts = [root valueForKey:@"dlAmounts"];
    NSMutableArray *amount = [amounts.lastObject mutableCopy];
    amount[place] = @YES;
    amounts[amounts.count - 1] = amount;
}

/// something that the music only pushes on, up to this far a second. it never goes back.
static inline void DateLyricsBreakHearsPush(CALayer *root, CALayer *layer, NSString *path, double most, NSUInteger first, NSUInteger last) {
    DateLyricsBreakHears(root, layer, path, 0, most, 0, first, last);
    DateLyricsBreakMarkLastAmount(root, 5);
}

/// something that swings after the music: it never starts, turns or stops at once.
static inline void DateLyricsBreakHearsSoftly(CALayer *root, CALayer *layer, NSString *path, double low, double high, double rest, NSUInteger first, NSUInteger last) {
    DateLyricsBreakHears(root, layer, path, low, high, rest, first, last);
    DateLyricsBreakMarkLastAmount(root, 6);
}

/// how loud these notes are together: half by the loudest, so that one clear note is enough.
static inline double DateLyricsBreakLoudness(const float *levels, NSUInteger count, NSUInteger first, NSUInteger last) {
    double sum = 0, most = 0;
    for (NSUInteger i = first; i <= last && i < count; i++) {
        double level = levels[i] > 0 ? MIN(levels[i], 1) : 0;
        sum += level;
        most = MAX(most, level);
    }
    return (sum / (last - first + 1) + most) / 2;
}

#pragma mark - the styles

static inline CGFloat DateLyricsBreakBars(CALayer *root, CGColorRef color, CGFloat u) {
    const NSUInteger count = 9;
    CGFloat thick = 4.5 * u, step = 9 * u, high = DateLyricsBreakPictureHeight * u;
    // two waves of different speed per bar. at rest they form an uneven row, like a level meter.
    static const double rest[] = {0.10, 0.62, -0.30, 0.95, 0.35, 1.0, -0.15, 0.55, -0.45};
    static const int slow[] = {2, 3, 2, 3, 2, 3, 2, 3, 2}, quick[] = {5, 4, 6, 5, 7, 4, 6, 5, 4};
    for (NSUInteger i = 0; i < count; i++) {
        CALayer *part = DateLyricsBreakGroup(root, CGRectMake(i * step, 0, thick, high));
        CALayer *bar = DateLyricsBreakRounded(part, CGRectMake(0, 0, thick, thick), color);
        bar.position = CGPointMake(thick / 2, high / 2);
        double start = asin(rest[i]);
        int a = slow[i], b = quick[i];
        NSArray *heights = DateLyricsBreakSamples(48, ^double(double turn) {
            double level = 0.5 + 0.42 * sin(turn * 2 * M_PI * a + start) + 0.2 * sin(turn * 2 * M_PI * b);
            return thick + (21 * u - thick) * MAX(0, MIN(1, level));
        });
        DateLyricsBreakMove(root, bar, @"bounds.size.height", DateLyricsBreakMoveLoop, 4.8, heights, nil);
        DateLyricsBreakMoveHears(root, thick, 21 * u, i, i);
        DateLyricsBreakLight(root, part, i, count);
    }
    return (count - 1) * step + thick;
}

static inline void DateLyricsBreakTint(CAGradientLayer *shine, CGColorRef color) {
    NSMutableArray *colors = [NSMutableArray array];
    for (NSNumber *alpha in [shine valueForKey:@"dlAlphas"])
        [colors addObject:CFBridgingRelease(CGColorCreateCopyWithAlpha(color, CGColorGetAlpha(color) * alpha.doubleValue))];
    shine.colors = colors;
}

/// light on a disc. each patch: where it is (one turn is 1), how far it reaches back and ahead, how bright it is.
static inline CALayer *DateLyricsBreakShine(CALayer *parent, CGColorRef color, NSArray<NSArray<NSNumber *> *> *patches) {
    CAGradientLayer *shine = [CAGradientLayer layer];
    shine.type = kCAGradientLayerConic;
    shine.frame = parent.bounds;
    shine.startPoint = CGPointMake(0.5, 0.5);
    shine.endPoint = CGPointMake(0.5, 0);
    NSMutableArray *places = [NSMutableArray arrayWithObject:@0], *alphas = [NSMutableArray arrayWithObject:@0];
    for (NSArray<NSNumber *> *patch in patches) {
        double at = patch[0].doubleValue, back = patch[1].doubleValue, ahead = patch[2].doubleValue, bright = patch[3].doubleValue;
        [places addObjectsFromArray:@[@(at - back), @(at - back / 2), @(at), @(at + ahead / 2), @(at + ahead)]];
        [alphas addObjectsFromArray:@[@0, @(bright * 0.4), @(bright), @(bright * 0.4), @0]];
    }
    [places addObject:@1];
    [alphas addObject:@0];
    shine.locations = places;
    [shine setValue:alphas forKey:@"dlAlphas"];
    DateLyricsBreakTint(shine, color);
    [parent addSublayer:shine];
    return shine;
}

// a record so big that only its top looks out, as if it lay behind the clock. the light runs along its edge.
static inline CGFloat DateLyricsBreakRecord(CALayer *root, CGColorRef color, CGFloat u) {
    CGFloat width = 96 * u, high = DateLyricsBreakPictureHeight * u, radius = 41 * u;
    CALayer *window = DateLyricsBreakGroup(root, CGRectMake(0, 0, width, high));
    window.masksToBounds = YES;
    CALayer *beat = DateLyricsBreakGroup(window, CGRectMake(width / 2 - radius, 2.4 * u, 2 * radius, 2 * radius)); // the drum moves all of it, however it turns
    DateLyricsBreakHears(root, beat, @"transform.scale", 0.9, 1.015, 1, 0, 2); // more would be cut off at the top
    CGRect box = beat.bounds;
    CGPoint middle = CGPointMake(radius, radius);
    // the grooves are left open, so that they fit every wallpaper.
    UIBezierPath *plate = [UIBezierPath bezierPath];
    for (NSUInteger band = 0; band < 4; band++) {
        CGFloat outer = radius - band * 5.2 * u, inner = band < 3 ? outer - 4.3 * u : radius / 3; // the last one runs out of sight
        [plate appendPath:[UIBezierPath bezierPathWithArcCenter:middle radius:outer startAngle:0 endAngle:2 * M_PI clockwise:YES]];
        [plate appendPath:[UIBezierPath bezierPathWithArcCenter:middle radius:inner startAngle:0 endAngle:2 * M_PI clockwise:YES]];
    }
    CAShapeLayer *body = DateLyricsBreakShape(beat, box, plate.CGPath, color, nil, 0);
    body.fillRule = kCAFillRuleEvenOdd;
    DateLyricsBreakHears(root, body, @"opacity", 0.26, 0.58, 0.36, 0, 2);
    // light on a real record is never the same twice. two soft shines, each uneven, turn at their own
    // changing speed. where they meet it is bright, and it takes minutes until they meet like that again.
    CALayer *shine = DateLyricsBreakGroup(beat, box);
    CAShapeLayer *bands = DateLyricsBreakShape(shine, box, plate.CGPath, color, nil, 0);
    bands.fillRule = kCAFillRuleEvenOdd;
    shine.mask = bands;
    CALayer *near = DateLyricsBreakShine(shine, color, @[@[@0.13, @0.05, @0.09, @0.75], @[@0.41, @0.03, @0.04, @0.4], @[@0.74, @0.11, @0.05, @0.6]]);
    CALayer *far = DateLyricsBreakShine(shine, color, @[@[@0.22, @0.1, @0.06, @0.45], @[@0.63, @0.03, @0.07, @0.65]]);
    DateLyricsBreakHears(root, near, @"opacity", 0.3, 1, 0.8, 3, 5);
    DateLyricsBreakHears(root, far, @"opacity", 0.15, 1, 0.7, 6, 8);
    DateLyricsBreakHearsPush(root, shine, @"transform.rotation.z", 2.6, 0, 2); // each drum gives the record a push
    DateLyricsBreakMove(root, near, @"transform.rotation.z", DateLyricsBreakMoveLoop, 3.1, DateLyricsBreakSamples(48, ^double(double turn) {
        return 2 * M_PI * turn + 0.2 * sin(4 * M_PI * turn + 1) - 0.2 * sin(1);
    }), nil);
    DateLyricsBreakMove(root, far, @"transform.rotation.z", DateLyricsBreakMoveLoop, 4.7, DateLyricsBreakSamples(48, ^double(double turn) {
        return 2 * M_PI * turn + 0.45 * sin(2 * M_PI * turn);
    }), nil);

    UIBezierPath *edge = [UIBezierPath bezierPathWithArcCenter:middle radius:radius startAngle:-M_PI + 0.53 endAngle:-0.53 clockwise:YES];
    CAShapeLayer *lit = DateLyricsBreakShape(beat, box, edge.CGPath, nil, color, 2.6 * u);
    DateLyricsBreakHears(root, lit, @"lineWidth", 1.5 * u, 3.9 * u, 2.6 * u, 6, 8);
    DateLyricsBreakMove(root, lit, @"strokeEnd", DateLyricsBreakMoveFill, 0, @[@0, @1], nil);
    return width;
}

/// a longer break has more notes, but not in step, or the long ones would not fit.
static inline NSUInteger DateLyricsBreakNoteCount(double length) {
    return (NSUInteger)MIN(14, MAX(5, round(2 * sqrt(length))));
}

// a line of written music. its notes are played one after the other.
static inline CGFloat DateLyricsBreakSheet(CALayer *root, CGColorRef color, CGFloat u, double length) {
    static const int tune[] = {16, 12, 14, 8, 10, 6, 12, 8, 14, 10, 16, 12, 6, 8}; // how far down each note sits
    NSUInteger count = DateLyricsBreakNoteCount(length);
    CGFloat step = 15.5 * u, side = 10 * u, width = 2 * side + (count - 1) * step;
    CALayer *staff = DateLyricsBreakGroup(root, CGRectMake(0, 0, width, DateLyricsBreakPictureHeight * u));
    DateLyricsBreakHears(root, staff, @"opacity", 0.16, 0.56, 0.28, 0, 2);
    for (NSUInteger i = 0; i < 5; i++) DateLyricsBreakRounded(staff, CGRectMake(0, (3.65 + i * 4) * u, width, 0.7 * u), color);
    for (NSUInteger i = 0; i < count; i++) {
        // around the middle of its head, so that a note grows in its place.
        CALayer *part = DateLyricsBreakGroup(root, CGRectMake(side + i * step - 4 * u, (tune[i] - 4) * u, 8 * u, 8 * u));
        CALayer *beat = DateLyricsBreakGroup(part, part.bounds);
        BOOL up = tune[i] > 10;
        UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(-3.3 * u, -2.5 * u, 6.6 * u, 5 * u)];
        [path applyTransform:CGAffineTransformMakeRotation(-0.35)];
        [path appendPath:[UIBezierPath bezierPathWithRoundedRect:up ? CGRectMake(2 * u, -8.6 * u, 1.3 * u, 8 * u) : CGRectMake(-3.3 * u, 0.6 * u, 1.3 * u, 8 * u) cornerRadius:0.6 * u]];
        [path applyTransform:CGAffineTransformMakeTranslation(4 * u, 4 * u)];
        DateLyricsBreakShape(beat, part.bounds, path.CGPath, color, nil, 0);
        double at = (i + 0.5) / count, soon = MIN(0.18 / length, 0.2 / count); // of the whole break
        DateLyricsBreakMove(root, part, @"opacity", DateLyricsBreakMoveFill, 0,
                            @[@(DateLyricsBreakDim), @(DateLyricsBreakDim), @1, @1], @[@0, @(at - soon), @(at + soon), @1]);
        DateLyricsBreakMove(root, part, @"transform.scale", DateLyricsBreakMovePop, 0,
                            @[@1, @1, @1.2, @1.05, @1, @1], @[@0, @(at - soon), @(at + soon / 2), @(at + 1.6 * soon), @(at + 2.4 * soon), @1]);
        // it hops: the low notes with the drum, the high ones with the cymbals, the others with the melody.
        NSUInteger deep = (NSUInteger)(16 - tune[i]) / 2; // 0 to 5
        static const int from[] = {0, 0, 3, 4, 6, 7}, to[] = {1, 2, 4, 5, 8, 8};
        static const double hop[] = {4, 4, 2.4, 4, 4, 3.4}; // as high as there is room
        DateLyricsBreakHearsSoftly(root, beat, @"transform.translation.y", 2 * u, -hop[deep] * u, 0, from[deep], to[deep]);
    }
    return width;
}

#pragma mark - drawing and playing

/// builds the picture for a break of this length. does nothing if it is already there.
static inline void DateLyricsBreakPaint(CALayer *parent, CGColorRef color) {
    for (CALayer *layer in parent.sublayers) {
        if (layer.backgroundColor) layer.backgroundColor = color;
        if ([layer isKindOfClass:CAGradientLayer.class]) DateLyricsBreakTint((CAGradientLayer *)layer, color);
        if ([layer isKindOfClass:CAShapeLayer.class]) {
            CAShapeLayer *shape = (CAShapeLayer *)layer;
            if (shape.fillColor) shape.fillColor = color;
            if (shape.strokeColor) shape.strokeColor = color;
        }
        DateLyricsBreakPaint(layer, color);
    }
}

static inline void DateLyricsBreakBuild(CALayer *root, NSInteger style, CGFloat pointSize, UIColor *color, double length) {
    style = DateLyricsBreakKnownStyle(style);
    length = MAX(length, 1.0);
    NSArray *key = @[@(style), @(pointSize), (__bridge id)color.CGColor, @(length)];
    NSArray *old = [root valueForKey:@"dlKey"];
    if ([old isEqual:key]) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [root setValue:key forKey:@"dlKey"];
    // a new color alone must not stop what is moving.
    if (old && [old[0] isEqual:key[0]] && [old[1] isEqual:key[1]] && [old[3] isEqual:key[3]]) {
        DateLyricsBreakPaint(root, color.CGColor);
        [CATransaction commit];
        return;
    }
    [root setValue:nil forKey:@"dlPlaying"];
    [root setValue:nil forKey:@"dlHeard"];
    [root setValue:nil forKey:@"dlSettling"];
    [root setValue:[NSMutableArray array] forKey:@"dlEars"];
    [root setValue:[NSMutableArray array] forKey:@"dlAmounts"];
    [root setValue:@(length) forKey:@"dlLength"];
    [root setValue:[NSMutableArray array] forKey:@"dlMoves"];
    for (CALayer *old in [root.sublayers copy]) [old removeFromSuperlayer];
    CGFloat u = pointSize / 22.0, width = 0;
    switch ((DateLyricsBreakStyle)style) {
        case DateLyricsBreakStyleBars: width = DateLyricsBreakBars(root, color.CGColor, u); break;
        case DateLyricsBreakStyleSheet: width = DateLyricsBreakSheet(root, color.CGColor, u, length); break;
        case DateLyricsBreakStyleRecord: width = DateLyricsBreakRecord(root, color.CGColor, u); break;
    }
    root.bounds = CGRectMake(0, 0, width, DateLyricsBreakPictureHeight * u);
    [CATransaction commit];
}

/// puts the picture here. a big font can make a long sheet wider than the screen.
static inline void DateLyricsBreakPlace(CALayer *root, CGPoint middle, CGFloat room) {
    CGFloat width = CGRectGetWidth(root.bounds), size = room > 1 && width > room ? room / width : 1;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    root.affineTransform = CGAffineTransformMakeScale(size, size);
    root.position = middle;
    [CATransaction commit];
}

/// what this movement shows at a moment of the break. loops ask with their own clock instead, and
/// count their rounds from the one that end falls into.
static inline double DateLyricsBreakValue(NSDictionary *move, double seconds, double length, double phase, double end, BOOL calm) {
    NSArray<NSNumber *> *values = move[@"values"], *times = move[@"times"];
    DateLyricsBreakMoveKind kind = (DateLyricsBreakMoveKind)[move[@"kind"] integerValue];
    double at = MIN(1, MAX(0, seconds / length)), turns = 0;
    if (kind == DateLyricsBreakMoveLoop) {
        at = phase / [move[@"seconds"] doubleValue];
        turns = floor(at) - floor(end / [move[@"seconds"] doubleValue]);
        at -= floor(at);
    } else if (kind == DateLyricsBreakMovePop && calm) at = 0;
    NSUInteger next = 1;
    while (next + 1 < times.count && times[next].doubleValue < at) next++;
    double from = times[next - 1].doubleValue, to = times[next].doubleValue;
    double part = to > from ? MIN(1, MAX(0, (at - from) / (to - from))) : 1;
    double value = values[next - 1].doubleValue + (values[next].doubleValue - values[next - 1].doubleValue) * part;
    // something that turns on and on must not spin back when one round ends inside a slow-down.
    return value + turns * (values.lastObject.doubleValue - values.firstObject.doubleValue);
}

/// where the loops are and how fast they run. they have a clock of their own, so that they can slow
/// down when the phone is locked, rest on always-on, and go on from there. dlRamp holds the last
/// change of speed: phase, speed before, speed after, how long it takes, when it began.
static inline double DateLyricsBreakPhase(CALayer *root, double *speed) {
    NSArray<NSNumber *> *ramp = [root valueForKey:@"dlRamp"];
    double now = CACurrentMediaTime();
    if ([[root valueForKey:@"dlPlaying"] integerValue] & 2) { // reduce motion: they never left
        if (speed) *speed = 0;
        return [[root valueForKey:@"dlPosed"] doubleValue];
    }
    if (ramp) {
        double before = ramp[1].doubleValue, after = ramp[2].doubleValue, takes = ramp[3].doubleValue, t = MAX(0, now - ramp[4].doubleValue);
        if (t < takes || after == 0) {
            t = MIN(t, takes);
            if (speed) *speed = takes > 0 ? before + (after - before) * t / takes : after;
            return ramp[0].doubleValue + before * t + (takes > 0 ? (after - before) * t * t / (2 * takes) : 0);
        }
    }
    NSNumber *rest = [root valueForKey:@"dlRest"];
    if (rest) {
        if (speed) *speed = 0;
        return rest.doubleValue;
    }
    if (speed) *speed = root.speed;
    CFTimeInterval outside = [root.superlayer ?: root convertTime:now fromLayer:nil];
    return outside * root.speed + root.timeOffset + [[root valueForKey:@"dlShift"] doubleValue];
}

/// moves every part from what it shows now into what comes next. span counts on the picture's clock.
/// loops go on where they were. those that hear can also come from where the music put them, or be
/// half way back from there, so they first have to find into their dance.
static inline void DateLyricsBreakEase(CALayer *root, NSArray<NSNumber *> *shown, double start, double span, double (^next)(NSDictionary *move, double part)) {
    NSArray<NSDictionary *> *moves = [root valueForKey:@"dlMoves"];
    NSArray *hearing = [[root valueForKey:@"dlEars"] valueForKey:@"move"];
    [moves enumerateObjectsUsingBlock:^(NSDictionary *move, NSUInteger i, __unused BOOL *stop) {
        BOOL loop = [move[@"kind"] integerValue] == DateLyricsBreakMoveLoop;
        double from = shown[i].doubleValue, off = loop && hearing && [hearing indexOfObjectIdenticalTo:move] != NSNotFound ? from - next(move, 0) : 0;
        CAKeyframeAnimation *ease = [CAKeyframeAnimation animationWithKeyPath:move[@"path"]];
        ease.values = DateLyricsBreakSamples(24, ^double(double part) {
            double to = next(move, part), done = part * part * (3 - 2 * part);
            return loop ? to + off * (1 - done) : from + (to - from) * done;
        });
        ease.duration = span;
        ease.beginTime = start;
        [move[@"layer"] addAnimation:ease forKey:[@"dlEase." stringByAppendingString:move[@"path"]]];
    }];
}

static inline NSArray<NSNumber *> *DateLyricsBreakShown(CALayer *root) {
    NSMutableArray *shown = [NSMutableArray array];
    for (NSDictionary *move in [root valueForKey:@"dlMoves"]) {
        CALayer *layer = move[@"layer"];
        [shown addObject:[layer.presentationLayer valueForKeyPath:move[@"path"]] ?: [layer valueForKeyPath:move[@"path"]] ?: @0];
    }
    return shown;
}

static const double DateLyricsBreakSwing = 25;       // how quickly it swings after the music
static const double DateLyricsBreakSwingEase = 0.75; // at 1 it never goes too far, but then it hardly hops for a short drum
static const double DateLyricsBreakSwingLength = 0.3; // it is there by then

/// on its way to somewhere else, from where it is and as fast as it is.
static inline double DateLyricsBreakSwingAt(double from, double to, double speed, double t, double *now) {
    double z = DateLyricsBreakSwing * DateLyricsBreakSwingEase, w = DateLyricsBreakSwing * sqrt(1 - DateLyricsBreakSwingEase * DateLyricsBreakSwingEase);
    double a = from - to, b = (speed + z * a) / w, left = exp(-z * t), c = cos(w * t), s = sin(w * t);
    if (now) *now = ((b * w - z * a) * c - (a * w + z * b) * s) * left;
    return to + (a * c + b * s) * left;
}

/// the amounts the music asked for: where from, where to, since when, how long, and how fast what swings was then.
static inline double DateLyricsBreakHeardAmount(NSArray<NSArray<NSNumber *> *> *heard, NSUInteger i, double now) {
    if (heard.count > 4 && !isnan(heard[4][i].doubleValue))
        return DateLyricsBreakSwingAt(heard[0][i].doubleValue, heard[1][i].doubleValue, heard[4][i].doubleValue,
                                      MIN(DateLyricsBreakSwingLength, MAX(0, now - heard[2][0].doubleValue)), NULL);
    double takes = heard[3][0].doubleValue, part = takes > 0 ? MIN(1, MAX(0, (now - heard[2][0].doubleValue) / takes)) : 1;
    return heard[0][i].doubleValue + (heard[1][i].doubleValue - heard[0][i].doubleValue) * part;
}

/// every amount as it is on screen now: with music, on the way back from it, or without.
static inline NSArray<NSNumber *> *DateLyricsBreakAmountsNow(CALayer *root) {
    NSArray<NSArray<NSNumber *> *> *amounts = [root valueForKey:@"dlAmounts"], *heard = [root valueForKey:@"dlHeard"];
    NSArray<NSArray<NSNumber *> *> *settling = [root valueForKey:@"dlSettling"];
    double now = CACurrentMediaTime(), part = 1;
    if (settling) {
        part = settling[2][0].doubleValue > 0 ? MIN(1, MAX(0, (now - settling[1][0].doubleValue) / settling[2][0].doubleValue)) : 1;
        part = part * part * (3 - 2 * part);
    }
    NSMutableArray *shown = [NSMutableArray array];
    for (NSUInteger i = 0; i < amounts.count; i++) {
        double rest = amounts[i][2].doubleValue;
        [shown addObject:@(heard ? DateLyricsBreakHeardAmount(heard, i, now) : settling ? settling[0][i].doubleValue + (rest - settling[0][i].doubleValue) * part : rest)];
    }
    if (!heard) for (NSDictionary *ear in [root valueForKey:@"dlEars"]) {
        if (!ear[@"move"]) continue;
        CALayer *layer = ear[@"layer"]; // its own dance is on screen
        NSNumber *value = [(layer.presentationLayer ?: layer) valueForKeyPath:ear[@"path"]];
        if (value) shown[[ear[@"amount"] unsignedIntegerValue]] = value;
    }
    return shown;
}

static inline CABasicAnimation *DateLyricsBreakEarStep(NSDictionary *ear, NSArray<NSNumber *> *from, NSArray<NSNumber *> *to) {
    CABasicAnimation *step = [CABasicAnimation animationWithKeyPath:ear[@"path"]];
    NSUInteger amount = [ear[@"amount"] unsignedIntegerValue];
    step.fromValue = from[amount];
    step.toValue = to[amount];
    step.fillMode = kCAFillModeBoth;
    step.removedOnCompletion = NO;
    step.preferredFrameRateRange = CAFrameRateRangeMake(20, 60, 30);
    return step;
}

static inline NSString *DateLyricsBreakEarKey(NSDictionary *ear) {
    return [@"dlMusic." stringByAppendingString:ear[@"path"]];
}

/// takes the music away from everything at once. what it pushed on stays where it is.
static inline void DateLyricsBreakDropHeard(CALayer *root) {
    if ([root valueForKey:@"dlHeard"]) {
        NSMutableArray<NSArray *> *amounts = [root valueForKey:@"dlAmounts"];
        NSArray<NSNumber *> *now = DateLyricsBreakAmountsNow(root);
        for (NSDictionary *ear in [root valueForKey:@"dlEars"]) {
            NSUInteger i = [ear[@"amount"] unsignedIntegerValue];
            if (![amounts[i][5] boolValue]) continue;
            NSMutableArray *amount = [amounts[i] mutableCopy];
            amount[2] = now[i];
            amounts[i] = amount;
            [ear[@"layer"] setValue:now[i] forKeyPath:ear[@"path"]];
        }
    }
    [root setValue:nil forKey:@"dlHeard"];
    [root setValue:nil forKey:@"dlSettling"];
    for (NSDictionary *ear in [root valueForKey:@"dlEars"]) [ear[@"layer"] removeAnimationForKey:DateLyricsBreakEarKey(ear)];
}

/// what has no dance of its own goes back to how it is without music, from these amounts.
static inline void DateLyricsBreakSettle(CALayer *root, NSArray<NSNumber *> *amounts, double takes) {
    NSMutableArray<NSNumber *> *rest = [NSMutableArray array];
    BOOL needed = NO;
    for (NSArray<NSNumber *> *amount in [root valueForKey:@"dlAmounts"]) // what was pushed on has nowhere to go back to
        [rest addObject:[amount[5] boolValue] && rest.count < amounts.count ? amounts[rest.count] : amount[2]];
    if (amounts.count != rest.count) return;
    double now = CACurrentMediaTime();
    for (NSDictionary *ear in [root valueForKey:@"dlEars"]) {
        NSUInteger first = [ear[@"amount"] unsignedIntegerValue];
        if (ear[@"move"] || fabs(amounts[first].doubleValue - rest[first].doubleValue) < 1e-4) continue;
        CABasicAnimation *back = DateLyricsBreakEarStep(ear, amounts, rest);
        back.duration = takes * root.speed;
        back.beginTime = [ear[@"layer"] convertTime:now fromLayer:nil];
        back.timingFunction = [CAMediaTimingFunction functionWithControlPoints:1 / 3.0f :0 :2 / 3.0f :1]; // the same curve as part * part * (3 - 2 * part)
        back.fillMode = kCAFillModeBackwards;
        back.removedOnCompletion = YES;
        [ear[@"layer"] addAnimation:back forKey:DateLyricsBreakEarKey(ear)];
        needed = YES;
    }
    [root setValue:needed ? @[amounts, @[@(now)], @[@(takes)]] : nil forKey:@"dlSettling"];
}

/// before the clock is moved: keeps everything where the music put it, whatever the clock says.
static inline void DateLyricsBreakHoldHeard(CALayer *root) {
    if (![root valueForKey:@"dlHeard"]) return;
    NSArray<NSNumber *> *amounts = DateLyricsBreakAmountsNow(root);
    for (NSDictionary *ear in [root valueForKey:@"dlEars"]) {
        CABasicAnimation *still = DateLyricsBreakEarStep(ear, amounts, amounts);
        still.beginTime = 0.0001;
        [ear[@"layer"] addAnimation:still forKey:DateLyricsBreakEarKey(ear)];
    }
    [root setValue:@[amounts, amounts, @[@0], @[@0]] forKey:@"dlHeard"];
}

/// one moment without any animation. calm leaves out what only makes sense in motion.
static inline void DateLyricsBreakPose(CALayer *root, double seconds, BOOL calm) {
    double length = [[root valueForKey:@"dlLength"] doubleValue];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [root setValue:nil forKey:@"dlPlaying"];
    [root setValue:nil forKey:@"dlLanding"];
    DateLyricsBreakDropHeard(root);
    root.speed = 1;
    root.timeOffset = 0;
    double rest = [[root valueForKey:@"dlRest"] doubleValue];
    [root setValue:@(calm ? rest : MAX(0, seconds)) forKey:@"dlPosed"];
    for (NSDictionary *move in [root valueForKey:@"dlMoves"]) {
        CALayer *layer = move[@"layer"];
        [layer removeAnimationForKey:move[@"path"]];
        [layer removeAnimationForKey:[@"dlEase." stringByAppendingString:move[@"path"]]];
        double phase = calm ? rest : MAX(0, seconds);
        [layer setValue:@(DateLyricsBreakValue(move, seconds, length, phase, phase, calm)) forKeyPath:move[@"path"]];
    }
    [CATransaction commit];
}

/// plays from this second of the break on, or stands still there when the song is paused. calling it
/// again only corrects the clock. calm still fills up, but nothing dances.
static inline void DateLyricsBreakDropEases(CALayer *root) {
    for (NSDictionary *move in [root valueForKey:@"dlMoves"])
        [move[@"layer"] removeAnimationForKey:[@"dlEase." stringByAppendingString:move[@"path"]]];
    if ([root valueForKey:@"dlSettling"]) DateLyricsBreakDropHeard(root);
    [root setValue:nil forKey:@"dlRamp"];
}

static inline void DateLyricsBreakPlay(CALayer *root, double seconds, double rate, BOOL calm, BOOL again) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    NSNumber *playing = @(1 + (calm ? 2 : 0) + (again ? 4 : 0));
    // layers that leave the screen can lose their animations.
    NSDictionary *first = [[root valueForKey:@"dlMoves"] firstObject];
    if (![[root valueForKey:@"dlPlaying"] isEqual:playing] || (first && !calm && ![first[@"layer"] animationForKey:first[@"path"]])) {
        DateLyricsBreakPose(root, 0, YES);
        double length = [[root valueForKey:@"dlLength"] doubleValue];
        BOOL saving = NSProcessInfo.processInfo.lowPowerModeEnabled;
        for (NSDictionary *move in [root valueForKey:@"dlMoves"]) {
            DateLyricsBreakMoveKind kind = (DateLyricsBreakMoveKind)[move[@"kind"] integerValue];
            BOOL loop = kind == DateLyricsBreakMoveLoop;
            if (calm && kind != DateLyricsBreakMoveFill) continue;
            CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:move[@"path"]];
            animation.values = move[@"values"];
            animation.keyTimes = move[@"times"];
            animation.duration = loop ? [move[@"seconds"] doubleValue] : length;
            animation.repeatCount = loop || again ? HUGE_VALF : 0;
            animation.beginTime = 0.0001; // zero would mean now
            if (loop) {
                double turn = [move[@"seconds"] doubleValue], shift = fmod([[root valueForKey:@"dlShift"] doubleValue], turn);
                animation.timeOffset = shift < 0 ? shift + turn : shift;
            }
            animation.fillMode = kCAFillModeBoth;
            animation.removedOnCompletion = NO;
            // the slow filling up needs few frames, the dancing looks the same at 30 on a small picture.
            animation.preferredFrameRateRange = kind != DateLyricsBreakMoveFill && !saving ? CAFrameRateRangeMake(20, 60, 30) : CAFrameRateRangeMake(10, 30, 15);
            [move[@"layer"] addAnimation:animation forKey:move[@"path"]];
        }
        [root setValue:playing forKey:@"dlPlaying"];
    }
    // the picture's own clock reads the seconds since the break began.
    CFTimeInterval now = [root.superlayer ?: root convertTime:CACurrentMediaTime() fromLayer:nil];
    if (rate > 0) {
        double offset = seconds - now * rate;
        if (root.speed != (float)rate || fabs(root.timeOffset - offset) > 0.02) {
            if (root.speed == (float)rate && fabs(root.timeOffset - offset) > 0.3) DateLyricsBreakDropEases(root); // a seek
            DateLyricsBreakHoldHeard(root);
            root.speed = rate;
            root.timeOffset = offset;
        }
    } else {
        // paused on the way back up: show exactly this moment.
        DateLyricsBreakDropEases(root);
        if (root.speed != 0 || root.timeOffset != seconds) {
            DateLyricsBreakHoldHeard(root);
            root.speed = 0;
            root.timeOffset = seconds;
        }
    }
    [CATransaction commit];
}

/// slows down to a stop and settles into the still picture of this moment.
static inline void DateLyricsBreakLand(CALayer *root, double seconds, double takes) {
    double speed = 0, phase = DateLyricsBreakPhase(root, &speed), length = [[root valueForKey:@"dlLength"] doubleValue];
    NSArray<NSNumber *> *shown = DateLyricsBreakShown(root), *amounts = DateLyricsBreakAmountsNow(root);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [root setValue:@[@(phase), @(speed), @0, @(takes), @(CACurrentMediaTime())] forKey:@"dlRamp"];
    [root setValue:@(phase + speed * takes / 2) forKey:@"dlRest"];
    DateLyricsBreakPose(root, seconds, YES);
    DateLyricsBreakEase(root, shown, [root convertTime:CACurrentMediaTime() fromLayer:nil], takes, ^double(NSDictionary *move, double part) {
        double t = part * takes;
        return DateLyricsBreakValue(move, seconds, length, phase + speed * t - speed * t * t / (2 * takes), phase + speed * takes / 2, YES);
    });
    DateLyricsBreakSettle(root, amounts, takes);
    [root setValue:@[@(seconds), @(CACurrentMediaTime() + takes)] forKey:@"dlLanding"];
    [CATransaction commit];
}

/// it is already on its way into this very picture.
static inline BOOL DateLyricsBreakIsLanding(CALayer *root, double seconds) {
    NSArray<NSNumber *> *landing = [root valueForKey:@"dlLanding"];
    return landing && fabs(landing[0].doubleValue - seconds) < 0.01 && CACurrentMediaTime() < landing[1].doubleValue;
}

/// the way back: from the still picture into the running one, faster and faster until it is in time.
static inline void DateLyricsBreakRise(CALayer *root, double seconds, double rate, BOOL calm, double takes) {
    double speed = 0, phase = DateLyricsBreakPhase(root, &speed), length = [[root valueForKey:@"dlLength"] doubleValue];
    NSArray<NSNumber *> *shown = DateLyricsBreakShown(root), *amounts = DateLyricsBreakAmountsNow(root);
    double span = takes * rate;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [root setValue:@(phase + (speed + rate) / 2 * takes * (rate > 0) - seconds - span) forKey:@"dlShift"];
    [root setValue:nil forKey:@"dlPlaying"];
    DateLyricsBreakPlay(root, seconds, rate, calm, NO);
    [root setValue:rate > 0 ? @[@(phase), @(speed), @(rate), @(takes), @(CACurrentMediaTime())] : nil forKey:@"dlRamp"];
    [root setValue:nil forKey:@"dlRest"];
    if (rate > 0) DateLyricsBreakEase(root, shown, MAX(seconds, 0.0001), span, ^double(NSDictionary *move, double part) {
        double t = part * takes;
        return DateLyricsBreakValue(move, seconds + part * span, length, calm ? phase : phase + speed * t + (rate - speed) * t * t / (2 * takes),
                                    calm ? phase : phase + (speed + rate) / 2 * takes, calm);
    });
    if (rate > 0) DateLyricsBreakSettle(root, amounts, takes);
    [CATransaction commit];
}

/// lets the picture follow the music: everything that hears moves to its new amount in this time. its
/// own dance goes on below, unseen, so it is there again when the music cannot be heard any more.
static inline void DateLyricsBreakHear(CALayer *root, const float *levels, NSUInteger count, double takes) {
    NSArray<NSDictionary *> *ears = [root valueForKey:@"dlEars"];
    if (!ears.count || root.speed <= 0 || ([[root valueForKey:@"dlPlaying"] integerValue] & 3) != 1) return;
    if (![root valueForKey:@"dlHeard"]) takes = MAX(takes, 0.2); // from its own dance into the music
    NSArray<NSNumber *> *from = DateLyricsBreakAmountsNow(root);
    NSMutableArray<NSNumber *> *to = [NSMutableArray array];
    for (NSArray<NSNumber *> *amount in [root valueForKey:@"dlAmounts"]) {
        double loud = DateLyricsBreakLoudness(levels, count, amount[3].unsignedIntegerValue, amount[4].unsignedIntegerValue);
        double level = amount[0].doubleValue + (amount[1].doubleValue - amount[0].doubleValue) * loud;
        [to addObject:@([amount[5] boolValue] ? from[to.count].doubleValue + level * takes : level)];
    }
    double now = CACurrentMediaTime();
    NSArray<NSArray<NSNumber *> *> *heard = [root valueForKey:@"dlHeard"];
    NSMutableArray<NSNumber *> *speeds = [NSMutableArray array];
    for (NSArray<NSNumber *> *amount in [root valueForKey:@"dlAmounts"]) {
        NSUInteger i = speeds.count;
        double speed = [amount[6] boolValue] ? 0 : NAN, t = heard.count > 4 ? now - heard[2][0].doubleValue : DateLyricsBreakSwingLength;
        if (!isnan(speed) && t < DateLyricsBreakSwingLength) DateLyricsBreakSwingAt(heard[0][i].doubleValue, heard[1][i].doubleValue, heard[4][i].doubleValue, MAX(0, t), &speed);
        [speeds addObject:@(speed)];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSDictionary *ear in ears) {
        NSUInteger i = [ear[@"amount"] unsignedIntegerValue];
        if (!isnan(speeds[i].doubleValue)) {
            CAKeyframeAnimation *swing = [CAKeyframeAnimation animationWithKeyPath:ear[@"path"]];
            swing.values = DateLyricsBreakSamples(18, ^double(double part) {
                return DateLyricsBreakSwingAt(from[i].doubleValue, to[i].doubleValue, speeds[i].doubleValue, part * DateLyricsBreakSwingLength, NULL);
            });
            swing.duration = DateLyricsBreakSwingLength * root.speed;
            swing.beginTime = [ear[@"layer"] convertTime:now fromLayer:nil];
            swing.fillMode = kCAFillModeBoth;
            swing.removedOnCompletion = NO;
            swing.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
            [ear[@"layer"] addAnimation:swing forKey:DateLyricsBreakEarKey(ear)];
            continue;
        }
        CABasicAnimation *step = DateLyricsBreakEarStep(ear, from, to);
        step.duration = takes * root.speed;
        step.beginTime = [ear[@"layer"] convertTime:now fromLayer:nil];
        [ear[@"layer"] addAnimation:step forKey:DateLyricsBreakEarKey(ear)];
    }
    [root setValue:@[from, to, @[@(now)], @[@(takes)], speeds] forKey:@"dlHeard"];
    [root setValue:nil forKey:@"dlSettling"];
    [CATransaction commit];
}

/// the music cannot be heard any more: back into the dance of its own.
static inline void DateLyricsBreakUnhear(CALayer *root, double takes) {
    if (![root valueForKey:@"dlHeard"] || root.speed <= 0) return;
    NSArray<NSNumber *> *amounts = DateLyricsBreakAmountsNow(root);
    double speed = 0, phase = DateLyricsBreakPhase(root, &speed), now = CACurrentMediaTime(), rate = root.speed;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    DateLyricsBreakDropHeard(root);
    for (NSDictionary *ear in [root valueForKey:@"dlEars"]) {
        NSDictionary *move = ear[@"move"];
        if (!move) continue;
        double from = amounts[[ear[@"amount"] unsignedIntegerValue]].doubleValue;
        CAKeyframeAnimation *ease = [CAKeyframeAnimation animationWithKeyPath:move[@"path"]];
        ease.values = DateLyricsBreakSamples(24, ^double(double part) {
            double to = DateLyricsBreakValue(move, 0, 1, phase + part * takes * rate, phase + part * takes * rate, NO);
            return from + (to - from) * part * part * (3 - 2 * part);
        });
        ease.duration = takes * rate;
        ease.beginTime = [ear[@"layer"] convertTime:now fromLayer:nil];
        [ear[@"layer"] addAnimation:ease forKey:[@"dlEase." stringByAppendingString:move[@"path"]]];
    }
    DateLyricsBreakSettle(root, amounts, takes);
    [CATransaction commit];
}
