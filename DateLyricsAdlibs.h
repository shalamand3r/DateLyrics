#pragma once
#import <Foundation/Foundation.h>
#import "DateLyricsBreaks.h"

// where ad-libs go when they have a line of their own. the tweak and its settings page share these rules.
// they stand small under the main line, as in apple music. one that is sung while nobody else has the
// place gets the place itself.

static const double DateLyricsAdlibAlpha = 0.6;  // how bright such a line is
static const double DateLyricsAdlibSize = 0.64;  // its letters under the main line, compared to those
static const double DateLyricsAdlibRoom = 0.8;   // a line that is gone sooner cannot be read
static const double DateLyricsAdlibTouch = 0.1;  // voices that only touch are not singing over each other
static const double DateLyricsAdlibEarly = 0.6;  // a small line is there this long before its first word
static const double DateLyricsAdlibStay = 0.4;   // how long a small line stays after its last word
// the main line makes room for it: how large it still is, how far it goes up, and where the small one begins,
// in heights of the main line. a change of the main line above a small one takes only a part of the way.
static const double DateLyricsAdlibShrink = 0.88;
static const double DateLyricsAdlibLift = 0.24;
static const double DateLyricsAdlibBelow = 0.38;
static const double DateLyricsAdlibWay = 0.4;

typedef NS_ENUM(NSInteger, DateLyricsAdlibStyle) { DateLyricsAdlibsOff, DateLyricsAdlibsInLine, DateLyricsAdlibsSecondary, DateLyricsAdlibStyleCount };

static inline NSArray<NSString *> *DateLyricsAdlibStyleNames(void) {
    return @[@"Off", @"In Line", @"Secondary Line"];
}

static inline NSString *DateLyricsLettersIn(NSString *text, NSRange range, NSIndexSet *wanted) {
    NSMutableString *letters = [NSMutableString string];
    [wanted enumerateRangesInRange:range options:0 usingBlock:^(NSRange part, __unused BOOL *stop) { [letters appendString:[text substringWithRange:part]]; }];
    return letters;
}

static inline BOOL DateLyricsIsBracket(unichar c) {
    return c == '(' || c == ')' || c == '[' || c == ']' || c == 0xFF08 || c == 0xFF09 || c == 0xFF3B || c == 0xFF3D;
}

/// a bracket can be all that stands between two words. whether a space takes the place of the ones in `range`:
/// not before a comma, after a hyphen, or inside one word, as in "(be)cause" and "runnin(g)".
static inline BOOL DateLyricsBracketLeavesSpace(NSString *text, NSRange range) {
    if (!range.location || NSMaxRange(range) >= text.length) return NO;
    NSCharacterSet *letters = NSCharacterSet.alphanumericCharacterSet, *blank = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSCharacterSet *opens = [NSCharacterSet characterSetWithCharactersInString:@"([\uFF08\uFF3B"], *quotes = [NSCharacterSet characterSetWithCharactersInString:@"'\"\u2018\u2019\u201C\u201D"];
    unichar before = [text characterAtIndex:range.location - 1], after = [text characterAtIndex:NSMaxRange(range)];
    BOOL opening = [opens characterIsMember:[text characterAtIndex:NSMaxRange(range) - 1]];
    if ([blank characterIsMember:before] || [blank characterIsMember:after]) return NO;
    if (![letters characterIsMember:after] && !(opening && ([quotes characterIsMember:after] || after == 0xBF || after == 0xA1))) return NO;
    if ([@"-\u2010\u2011\u2013\u2014/\u201C\u2018\u00BF\u00A1" rangeOfString:[NSString stringWithCharacters:&before length:1]].length) return NO;
    // a quote that opens belongs to the word after it.
    if ([quotes characterIsMember:before] && (range.location < 2 || [blank characterIsMember:[text characterAtIndex:range.location - 2]])) return NO;
    if (![letters characterIsMember:before] || ![letters characterIsMember:after]) return YES;
    if (opening) {
        NSUInteger close = NSMaxRange(range) + 1;
        return !(range.length == 1 && close < text.length && [@")]\uFF09\uFF3D" rangeOfString:[text substringWithRange:NSMakeRange(close, 1)]].length &&
                 (close + 1 == text.length || ![letters characterIsMember:[text characterAtIndex:close + 1]]));
    }
    NSUInteger open = range.location;
    while (open && range.location - open < 3 && ![opens characterIsMember:[text characterAtIndex:open - 1]]) open--;
    BOOL part = open && range.length == 1 && range.location - open < 3 && [NSCharacterSet.lowercaseLetterCharacterSet characterIsMember:after] &&
        (open == 1 || [blank characterIsMember:[text characterAtIndex:open - 2]]);
    return !part;
}

/// words without the brackets of their ad-libs. adlibs has their letters, counted in all separators and words
/// joined together; without it everything is an ad-lib. gives back the same words when there is nothing to take out.
static inline NSArray<NSDictionary *> *DateLyricsWithoutBrackets(NSArray<NSDictionary *> *words, NSIndexSet *adlibs) {
    NSCharacterSet *blank = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSMutableString *source = [NSMutableString string];
    for (NSDictionary *word in words) [source appendFormat:@"%@%@", word[@"sep"] ?: @" ", word[@"text"] ?: @""];
    NSMutableIndexSet *gone = [NSMutableIndexSet indexSet], *spaces = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < source.length; i++)
        if (DateLyricsIsBracket([source characterAtIndex:i]) && (!adlibs || [adlibs containsIndex:i])) [gone addIndex:i];
    if (!gone.count) return words;
    [gone enumerateRangesUsingBlock:^(NSRange range, __unused BOOL *stop) {
        if (DateLyricsBracketLeavesSpace(source, range)) [spaces addIndex:range.location];
    }];
    NSUInteger __block at = 0;
    NSString *(^rest)(NSUInteger) = ^NSString *(NSUInteger length) {
        NSMutableString *kept = [NSMutableString string];
        for (NSUInteger end = at + length; at < end; at++) {
            if (![gone containsIndex:at]) [kept appendFormat:@"%C", [source characterAtIndex:at]];
            else if ([spaces containsIndex:at]) [kept appendString:@" "];
        }
        return kept;
    };
    NSMutableArray<NSDictionary *> *shown = [NSMutableArray arrayWithCapacity:words.count];
    NSMutableString *between = [NSMutableString string];
    for (NSDictionary *word in words) {
        [between appendString:rest([word[@"sep"] ?: @" " length])];
        NSString *text = rest([word[@"text"] length]);
        if ([word[@"text"] length] && ![text stringByTrimmingCharactersInSet:blank].length) { [between appendString:text]; continue; }
        while (text.length && [blank characterIsMember:[text characterAtIndex:0]]) { [between appendString:@" "]; text = [text substringFromIndex:1]; }
        [between replaceOccurrencesOfString:@"\\s+" withString:@" " options:NSRegularExpressionSearch range:NSMakeRange(0, between.length)];
        NSString *before = shown.lastObject[@"text"];
        if ([between hasPrefix:@" "] && (!shown.count || (before.length && [blank characterIsMember:[before characterAtIndex:before.length - 1]]))) [between deleteCharactersInRange:NSMakeRange(0, 1)];
        NSMutableDictionary *copy = [word mutableCopy];
        copy[@"sep"] = [between copy]; copy[@"text"] = text;
        [between setString:@""];
        [shown addObject:copy];
    }
    if (shown.count) {
        NSMutableDictionary *last = [shown.lastObject mutableCopy];
        NSString *text = [last[@"text"] stringByAppendingString:[between stringByTrimmingCharactersInSet:blank]];
        while (text.length && [blank characterIsMember:[text characterAtIndex:text.length - 1]]) text = [text substringToIndex:text.length - 1];
        last[@"text"] = text;
        shown[shown.count - 1] = last;
    }
    return shown;
}

/// words as they are shown: an ad-lib is always in brackets, also when its service left them out.
/// gives back the same words when nothing changes.
static inline NSArray<NSDictionary *> *DateLyricsBracketAdlibs(NSArray<NSDictionary *> *words, NSIndexSet *adlibs) {
    if (!adlibs.count) return words;
    NSCharacterSet *letters = NSCharacterSet.alphanumericCharacterSet, *blank = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSString *opens = @"([\uFF08\uFF3B", *touching = @"-\u2010\u2011\u2013\u2014/\u201C\u2018\u00BF\u00A1", *quotes = @"\"'";
    NSMutableString *source = [NSMutableString string];
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
    NSMutableIndexSet *behind = [NSMutableIndexSet indexSet], *signs = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < words.count; i++) {
        [source appendString:words[i][@"sep"] ?: @" "];
        NSRange range = NSMakeRange(source.length, [words[i][@"text"] length]);
        [ranges addObject:[NSValue valueWithRange:range]];
        [source appendString:words[i][@"text"] ?: @""];
        BOOL own = NO, other = NO;
        for (NSUInteger k = range.location; k < NSMaxRange(range); k++) {
            if (![letters characterIsMember:[source characterAtIndex:k]]) continue;
            if ([adlibs containsIndex:k]) own = YES; else other = YES;
        }
        if (own && !other) [behind addIndex:i];
        else if (!other && [adlibs intersectsIndexesInRange:range]) [signs addIndex:i];
    }
    [behind addIndexes:signs];
    NSMutableArray<NSMutableDictionary *> *shown = [NSMutableArray arrayWithCapacity:words.count];
    for (NSUInteger i = 0; i < words.count; i++) { NSMutableDictionary *copy = [words[i] mutableCopy]; copy[@"sep"] = words[i][@"sep"] ?: @" "; [shown addObject:copy]; }
    BOOL __block changed = NO;
    void (^wrap)(NSUInteger, NSUInteger) = ^(NSUInteger first, NSUInteger last) {
        NSString *text = shown[first][@"text"];
        NSUInteger at = 0;
        while (at < text.length && [blank characterIsMember:[text characterAtIndex:at]]) at++;
        shown[first][@"text"] = [text stringByReplacingCharactersInRange:NSMakeRange(at, 0) withString:@"("];
        text = shown[last][@"text"];
        at = text.length;
        while (at && [blank characterIsMember:[text characterAtIndex:at - 1]]) at--;
        shown[last][@"text"] = [text stringByReplacingCharactersInRange:NSMakeRange(at, 0) withString:@")"];
        changed = YES;
    };
    [behind enumerateRangesUsingBlock:^(NSRange run, __unused BOOL *stop) {
        NSUInteger first = run.location, last = NSMaxRange(run) - 1;
        NSUInteger from = ranges[first].rangeValue.location, to = NSMaxRange(ranges[last].rangeValue);
        while (from && [adlibs containsIndex:from - 1]) from--;
        while (to < source.length && [adlibs containsIndex:to]) to++;
        NSInteger depth = 0, brackets = 0;
        BOOL whole = YES; // every bracket has its other half
        NSMutableIndexSet *inside = [NSMutableIndexSet indexSet];
        for (NSUInteger k = from; k < to; k++) {
            unichar c = [source characterAtIndex:k];
            if (DateLyricsIsBracket(c)) {
                brackets++;
                depth += [opens rangeOfString:[source substringWithRange:NSMakeRange(k, 1)]].length ? 1 : -1;
                if (depth < 0) whole = NO;
                [inside addIndex:k];
            } else if (depth > 0) [inside addIndex:k];
        }
        BOOL wide = [source characterAtIndex:from] > 0xFF00;
        if (!brackets || depth || !whole) {
            for (NSUInteger i = first; i <= last; i++) for (NSString *key in @[@"sep", @"text"]) {
                NSMutableString *kept = [NSMutableString string];
                for (NSUInteger k = 0; k < [shown[i][key] length]; k++) if (!DateLyricsIsBracket([shown[i][key] characterAtIndex:k])) [kept appendFormat:@"%C", [shown[i][key] characterAtIndex:k]];
                shown[i][key] = kept;
            }
            wrap(first, last);
            from = ranges[first].rangeValue.location; to = NSMaxRange(ranges[last].rangeValue); wide = NO;
        } else {
            // some of its words may still stand outside of them.
            for (NSUInteger i = first; i <= last; i++) {
                NSUInteger end = i;
                while (end <= last && [behind containsIndex:end] && ![signs containsIndex:end] && ![inside intersectsIndexesInRange:ranges[end].rangeValue]) end++;
                if (end == i) continue;
                wrap(i, end - 1);
                i = end;
            }
        }
        // a space on both sides, unless a hyphen or a quote touches it.
        NSUInteger start = ranges[first].rangeValue.location, length = [words[first][@"sep"] ?: @" " length];
        if (!wide && first && from + length >= start && from && ![blank characterIsMember:[source characterAtIndex:from - 1]] &&
            ![blank characterIsMember:[source characterAtIndex:start]] && ![touching containsString:[source substringWithRange:NSMakeRange(from - 1, 1)]] &&
            !([quotes containsString:[source substringWithRange:NSMakeRange(from - 1, 1)]] && (from < 2 || [blank characterIsMember:[source characterAtIndex:from - 2]]))) {
            NSString *sep = shown[first][@"sep"];
            shown[first][@"sep"] = [sep stringByReplacingCharactersInRange:NSMakeRange(MIN(sep.length, from + length - start), 0) withString:@" "];
            changed = YES;
        }
        if (!wide && last + 1 < words.count && to < source.length && to <= ranges[last + 1].rangeValue.location && [letters characterIsMember:[source characterAtIndex:to]] &&
            ![blank characterIsMember:[source characterAtIndex:to - 1]]) {
            shown[last + 1][@"sep"] = [shown[last + 1][@"sep"] stringByAppendingString:@" "];
            changed = YES;
        }
    }];
    return changed ? shown : words;
}

/// some words of a line as a line of their own. shown has the letters of the line that may be seen, and around says how
/// far to look for them outside those words: some services write a bracket at the end of the word before it.
static inline NSDictionary *DateLyricsAdlibPiece(NSArray<NSDictionary *> *words, NSArray<NSValue *> *ranges, NSString *source, NSIndexSet *picked, NSIndexSet *shown, NSRange around, BOOL adlib) {
    NSCharacterSet *blank = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSMutableArray<NSDictionary *> *kept = [NSMutableArray array];
    NSMutableString *between = [NSMutableString string];
    double begin = HUGE_VAL, end = -HUGE_VAL;
    for (NSUInteger i = picked.firstIndex; i <= picked.lastIndex; i++) {
        NSRange word = ranges[i].rangeValue;
        NSUInteger from = i == picked.firstIndex ? around.location : NSMaxRange(ranges[i - 1].rangeValue);
        [between appendString:DateLyricsLettersIn(source, NSMakeRange(from, word.location - from), shown)];
        if (![picked containsIndex:i]) continue;
        NSString *text = DateLyricsLettersIn(source, word, shown);
        if (![text stringByTrimmingCharactersInSet:blank].length) { [between appendString:text]; continue; }
        NSMutableDictionary *copy = [words[i] mutableCopy];
        copy[@"bg"] = @NO; // it is the only voice of its line
        if (!kept.count) {
            NSUInteger start = 0;
            copy[@"sep"] = [between stringByTrimmingCharactersInSet:blank];
            while ([blank characterIsMember:[text characterAtIndex:start]]) start++;
            text = [text substringFromIndex:start];
        } else {
            BOOL space = between.length && ![between stringByTrimmingCharactersInSet:blank].length;
            copy[@"sep"] = space ? @" " : [between copy];
        }
        copy[@"text"] = text;
        [between setString:@""];
        [kept addObject:copy];
        begin = MIN(begin, [copy[@"begin"] doubleValue]);
        end = MAX(end, [copy[@"end"] doubleValue]);
    }
    if (!kept.count) return nil;
    NSUInteger over = NSMaxRange(ranges[picked.lastIndex].rangeValue);
    [between appendString:DateLyricsLettersIn(source, NSMakeRange(over, NSMaxRange(around) - over), shown)];
    NSMutableDictionary *last = [kept.lastObject mutableCopy];
    NSString *text = [last[@"text"] stringByAppendingString:[between stringByTrimmingCharactersInSet:blank]];
    NSUInteger length = text.length;
    while (length && [blank characterIsMember:[text characterAtIndex:length - 1]]) length--;
    last[@"text"] = [text substringToIndex:length];
    kept[kept.count - 1] = last;
    return @{@"words": kept, @"begin": @(begin), @"end": @(end), @"adlib": @(adlib)};
}

/// words in the order they are sung, one after the other, so that one moving edge can light them.
static inline NSArray<NSDictionary *> *DateLyricsAdlibInOrder(NSArray<NSDictionary *> *words) {
    NSMutableArray<NSDictionary *> *ordered = [NSMutableArray arrayWithCapacity:words.count];
    double last = -HUGE_VAL;
    for (NSUInteger i = 0; i < words.count; i++) {
        NSMutableDictionary *word = [words[i] mutableCopy];
        double sung = [word[@"begin"] doubleValue], begin = MAX(last, sung), end = MAX(begin, [word[@"end"] doubleValue]);
        // the next one may be sung during this one. it is lit after it then.
        double next = i + 1 < words.count ? [words[i + 1][@"begin"] doubleValue] : HUGE_VAL;
        if (next > sung) end = MIN(end, MAX(begin, next));
        last = end;
        word[@"begin"] = @(begin); word[@"end"] = @(end);
        [ordered addObject:word];
    }
    return ordered;
}

/// each line is {"begin", "end", "words": [{"text", "sep", "begin", "end", "bg"}], "hidden"}. hidden has the letters of
/// its ad-libs, counted in all separators and words joined together. a line without word timing has no words.
/// returns {"lines", "own", "small"}: for each line what changes ("words", "begin", "end", or "gone"), the ad-libs that
/// get the place, and the small lines in order. those are {"words", "begin", "end"}, from when to when they are shown.
static inline NSDictionary<NSString *, NSArray *> *DateLyricsPlaceAdlibs(NSArray<NSDictionary *> *lines) {
    NSCharacterSet *letters = NSCharacterSet.alphanumericCharacterSet, *blank = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSMutableArray<NSDictionary *> *sung = [NSMutableArray array];   // every main word
    NSMutableArray<NSMutableDictionary *> *shown = [NSMutableArray array]; // what has the place, and when it is sung
    NSMutableArray<NSDictionary *> *adlibs = [NSMutableArray array];
    NSMutableArray<NSMutableDictionary *> *changed = [NSMutableArray array];
    [lines enumerateObjectsUsingBlock:^(NSDictionary *line, NSUInteger index, __unused BOOL *stop) {
        [changed addObject:[NSMutableDictionary dictionary]];
        NSArray<NSDictionary *> *words = line[@"words"];
        NSIndexSet *hidden = line[@"hidden"] ?: [NSIndexSet indexSet];
        double lineBegin = [line[@"begin"] doubleValue], lineEnd = [line[@"end"] doubleValue];
        if (!words.count) {
            [sung addObject:@{@"line": @(index), @"begin": @(lineBegin), @"end": @(lineEnd)}];
            [shown addObject:[@{@"line": @(index), @"begin": @(lineBegin), @"first": @(lineBegin), @"last": @(lineEnd)} mutableCopy]];
            return;
        }
        NSMutableString *source = [NSMutableString string];
        NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
        for (NSDictionary *word in words) {
            [source appendString:word[@"sep"] ?: @" "];
            [ranges addObject:[NSValue valueWithRange:NSMakeRange(source.length, [word[@"text"] length])]];
            [source appendString:word[@"text"] ?: @""];
        }
        double appears = HUGE_VAL, first = HUGE_VAL, last = -HUGE_VAL;
        __block BOOL voices = NO;
        NSMutableIndexSet *run = [NSMutableIndexSet indexSet], *kept = [NSMutableIndexSet indexSet];
        void (^finishRun)(void) = ^{
            if (!run.count) return;
            voices = YES;
            NSUInteger start = ranges[run.firstIndex].rangeValue.location, over = NSMaxRange(ranges[run.lastIndex].rangeValue), from = start, to = over;
            while (from > 0 && [hidden containsIndex:from - 1]) from--;
            while (to < source.length && [hidden containsIndex:to]) to++;
            // all spaces between its words, and what stands between them.
            NSMutableIndexSet *own = [hidden mutableCopy];
            for (NSUInteger i = start; i < over; i++) if ([blank characterIsMember:[source characterAtIndex:i]]) [own addIndex:i];
            for (NSUInteger i = run.firstIndex + 1; i <= run.lastIndex; i++) {
                NSUInteger end = NSMaxRange(ranges[i - 1].rangeValue);
                [own addIndexesInRange:NSMakeRange(end, ranges[i].rangeValue.location - end)];
            }
            NSDictionary *piece = DateLyricsAdlibPiece(words, ranges, source, [run copy], own, NSMakeRange(from, to - from), YES);
            [run removeAllIndexes];
            NSArray<NSDictionary *> *bare = DateLyricsWithoutBrackets(piece[@"words"], nil);
            double begin = [piece[@"begin"] doubleValue], end = [piece[@"end"] doubleValue];
            if (!bare.count || !isfinite(begin) || !isfinite(end) || end <= begin) return; // nothing says when it is sung
            NSUInteger length = 0; // two next to each other share one pair
            for (NSDictionary *word in bare) length += [word[@"sep"] length] + [word[@"text"] length];
            bare = DateLyricsBracketAdlibs(bare, [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, length)]);
            [adlibs addObject:@{@"line": @(index), @"words": bare, @"begin": @(begin), @"end": @(end)}];
        };
        for (NSUInteger i = 0; i < words.count; i++) {
            NSRange range = ranges[i].rangeValue;
            NSMutableIndexSet *open = [NSMutableIndexSet indexSetWithIndexesInRange:range];
            [open removeIndexes:hidden];
            NSString *rest = DateLyricsLettersIn(source, range, open);
            BOOL main = [rest rangeOfCharacterFromSet:letters].length > 0;
            if (!main && open.count < range.length) { [run addIndex:i]; continue; }
            [kept addIndex:i];
            double begin = [words[i][@"begin"] doubleValue], end = [words[i][@"end"] doubleValue];
            if ([rest stringByTrimmingCharactersInSet:blank].length) appears = MIN(appears, begin);
            if (!main) continue;
            finishRun();
            first = MIN(first, begin); last = MAX(last, end);
            [sung addObject:@{@"line": @(index), @"begin": @(begin), @"end": @(end)}];
        }
        finishRun();
        if (!hidden.count) { appears = lineBegin; last = MAX(last, lineEnd); }
        // what is left of an ad-lib that had the whole line is not shown.
        if (isfinite(appears) && (isfinite(first) || !voices))
            [shown addObject:[@{@"line": @(index), @"begin": @(appears), @"first": @(isfinite(first) ? first : appears), @"last": @(MAX(last, appears))} mutableCopy]];
        else changed[index][@"gone"] = @YES;
        if (!hidden.count || !kept.count || changed[index][@"gone"]) return;
        // the words without its ad-libs. what stands before the first or behind the last one belongs to those.
        NSUInteger from = 0, to = source.length;
        if (kept.firstIndex) {
            NSUInteger over = NSMaxRange(ranges[kept.firstIndex - 1].rangeValue), start = ranges[kept.firstIndex].rangeValue.location;
            NSRange space = [source rangeOfCharacterFromSet:blank options:NSBackwardsSearch range:NSMakeRange(over, start - over)];
            from = space.location == NSNotFound ? start : NSMaxRange(space);
        }
        if (kept.lastIndex + 1 < words.count) {
            NSUInteger over = NSMaxRange(ranges[kept.lastIndex].rangeValue), start = ranges[kept.lastIndex + 1].rangeValue.location;
            NSRange space = [source rangeOfCharacterFromSet:blank options:0 range:NSMakeRange(over, start - over)];
            to = space.location == NSNotFound ? start : space.location;
        }
        NSMutableIndexSet *open = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, source.length)];
        [open removeIndexes:hidden];
        NSDictionary *piece = DateLyricsAdlibPiece(words, ranges, source, kept, open, NSMakeRange(from, to - from), NO);
        for (NSString *key in @[@"words", @"begin", @"end"]) changed[index][key] = piece[key];
    }];

    NSComparator earlier = ^NSComparisonResult(NSDictionary *x, NSDictionary *y) { return [x[@"begin"] compare:y[@"begin"]]; };
    [sung sortWithOptions:NSSortStable usingComparator:earlier];
    // some files do not say when a voice ends. it lasts until the next one then.
    double following = HUGE_VAL, latest = HUGE_VAL;
    for (NSUInteger i = sung.count; i-- > 0;) {
        double begin = [sung[i][@"begin"] doubleValue], end = [sung[i][@"end"] doubleValue];
        if (begin < latest) { following = latest; latest = begin; }
        if (end > begin) continue;
        NSMutableDictionary *word = [sung[i] mutableCopy];
        word[@"lasts"] = @(following);
        sung[i] = word;
    }
    [adlibs sortWithOptions:NSSortStable usingComparator:earlier];
    [shown sortWithOptions:NSSortStable usingComparator:earlier];
    double (^after)(NSArray<NSDictionary *> *, double) = ^double(NSArray<NSDictionary *> *times, double time) { // the next one of them
        double next = HUGE_VAL;
        for (NSDictionary *entry in times) if ([entry[@"begin"] doubleValue] > time) next = MIN(next, [entry[@"begin"] doubleValue]);
        return next;
    };

    // first those that get the place: a line of nothing else, or one in the middle of a long pause, while nobody sings.
    NSMutableArray<NSDictionary *> *own = [NSMutableArray array], *others = [NSMutableArray array];
    double heard = 0.0;
    for (NSDictionary *adlib in adlibs) {
        double begin = [adlib[@"begin"] doubleValue], end = [adlib[@"end"] doubleValue], silence = heard;
        NSMutableIndexSet *before = [NSMutableIndexSet indexSet];
        BOOL alone = after(shown, begin) - begin >= DateLyricsAdlibRoom;
        for (NSDictionary *word in sung) {
            double wordBegin = [word[@"begin"] doubleValue], wordEnd = [word[@"end"] doubleValue];
            NSUInteger line = [word[@"line"] unsignedIntegerValue];
            if (word[@"lasts"]) wordEnd = [word[@"lasts"] doubleValue];
            if (MIN(end, wordEnd) - MAX(begin, wordBegin) > DateLyricsAdlibTouch) alone = NO;
            if (wordBegin > begin) { if ([before containsIndex:line]) alone = NO; continue; } // that line goes on after it
            [before addIndex:line];
            silence = MAX(silence, wordEnd);
        }
        heard = MAX(heard, end);
        for (NSDictionary *line in shown) {
            double at = [line[@"begin"] doubleValue];
            // no time to read the line before, or it is still waiting for its first word and would not come back.
            if (at <= begin && (begin - at < DateLyricsAdlibRoom || begin < [line[@"first"] doubleValue])) alone = NO;
        }
        if (own.count && begin < [own.lastObject[@"end"] doubleValue] - DateLyricsAdlibTouch) alone = NO;
        if (!alone || (!changed[[adlib[@"line"] unsignedIntegerValue]][@"gone"] && begin - silence <= DateLyricsBreakLength)) { [others addObject:adlib]; continue; }
        NSMutableDictionary *piece = [adlib mutableCopy];
        [own addObject:piece];
        [shown addObject:[@{@"line": @(NSNotFound), @"own": piece, @"begin": @(begin), @"first": @(begin), @"last": @(end)} mutableCopy]];
        [shown sortWithOptions:NSSortStable usingComparator:earlier];
    }

    // every other one stands under its own line, or under the one that is there when it is sung.
    NSMapTable<NSMutableDictionary *, NSMutableArray<NSDictionary *> *> *under = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality valueOptions:NSPointerFunctionsStrongMemory capacity:0];
    for (NSDictionary *adlib in others) {
        double begin = [adlib[@"begin"] doubleValue];
        NSMutableDictionary *home = nil;
        for (NSMutableDictionary *line in shown) if ([line[@"line"] isEqual:adlib[@"line"]]) home = line;
        if (home && begin >= after(shown, [home[@"begin"] doubleValue])) home = nil;
        if (!home) for (NSMutableDictionary *line in shown) {
            // two can share one start. the first one written is the one that is shown.
            if ([line[@"begin"] doubleValue] <= begin && (!home || [line[@"begin"] doubleValue] > [home[@"begin"] doubleValue])) home = line;
        }
        if (!home) home = shown.firstObject;
        if (!home) { [own addObject:adlib]; continue; } // a song of nothing else
        if (![under objectForKey:home]) [under setObject:[NSMutableArray array] forKey:home];
        [[under objectForKey:home] addObject:adlib];
    }
    NSMutableArray<NSMutableDictionary *> *small = [NSMutableArray array];
    for (NSMutableDictionary *home in [shown copy]) {
        NSArray<NSDictionary *> *group = [under objectForKey:home];
        if (!group.count) continue;
        double earliest = HUGE_VAL, over = -HUGE_VAL, first = [group.firstObject[@"begin"] doubleValue];
        for (NSDictionary *adlib in group) over = MAX(over, [adlib[@"end"] doubleValue]);
        if (small.count && (first <= [[small.lastObject[@"words"] firstObject][@"begin"] doubleValue] || [small.lastObject[@"sung"] doubleValue] > over)) {
            // it is sung before those of the line before it, or they go on after it. only one small line has room, so they share it.
            group = [[small.lastObject[@"group"] arrayByAddingObjectsFromArray:group] sortedArrayWithOptions:NSSortStable usingComparator:earlier];
            earliest = [small.lastObject[@"begin"] doubleValue];
            [small removeLastObject];
        }
        NSMutableArray<NSDictionary *> *words = [NSMutableArray array];
        for (NSDictionary *adlib in group) for (NSDictionary *word in adlib[@"words"]) {
            NSMutableDictionary *copy = [word mutableCopy];
            if (words.count && word == [adlib[@"words"] firstObject]) copy[@"sep"] = [@" " stringByAppendingString:word[@"sep"] ?: @""];
            [words addObject:copy];
        }
        double begin = [group.firstObject[@"begin"] doubleValue], end = -HUGE_VAL, appears = [home[@"begin"] doubleValue];
        for (NSDictionary *adlib in group) end = MAX(end, [adlib[@"end"] doubleValue]);
        double previous = -HUGE_VAL;
        BOOL free = YES;
        for (NSDictionary *line in shown) if (line != home && [line[@"begin"] doubleValue] <= appears) previous = MAX(previous, [line[@"begin"] doubleValue]);
        for (NSDictionary *word in sung) {
            double wordBegin = [word[@"begin"] doubleValue], wordEnd = [word[@"end"] doubleValue];
            if (![word[@"line"] isEqual:home[@"line"]] && wordBegin < appears && (wordEnd > first + DateLyricsAdlibTouch || wordEnd <= wordBegin)) free = NO;
        }
        NSUInteger line = [home[@"line"] unsignedIntegerValue];
        // it starts before the main singer does: both lines are there from then on.
        if (first < appears && free && first - previous >= DateLyricsAdlibRoom && line != NSNotFound) {
            home[@"begin"] = @(first);
            changed[line][@"begin"] = @(first);
            appears = first;
        }
        // it comes and goes by its own time, however many lines are sung meanwhile. only a line that changes
        // about then takes it along.
        double from = MIN(earliest, MIN(begin, begin - DateLyricsAdlibEarly - appears < DateLyricsAdlibRoom ? appears : begin - DateLyricsAdlibEarly));
        double until = end + DateLyricsAdlibStay, change = after(shown, end);
        if (change - until < DateLyricsAdlibRoom) until = change;
        if (small.count) {
            // the small line before it is sung to its end, if there is time.
            from = MIN(begin, MAX(from, [small.lastObject[@"sung"] doubleValue]));
            // the main line does not grow for a moment between the two.
            if (from - [small.lastObject[@"end"] doubleValue] < DateLyricsAdlibRoom) small.lastObject[@"end"] = @(from);
        }
        [small addObject:[@{@"words": DateLyricsAdlibInOrder(words), @"begin": @(from), @"end": @(until), @"sung": @(end), @"group": group} mutableCopy]];
    }
    // the lines that are there while a small one is sung last as long: no break and no date before that.
    for (NSDictionary *piece in small) {
        double begin = [[piece[@"words"] firstObject][@"begin"] doubleValue], end = [piece[@"sung"] doubleValue];
        for (NSMutableDictionary *there in shown) {
            double next = after(shown, [there[@"begin"] doubleValue]), until = MIN(end, next);
            if ([there[@"begin"] doubleValue] > end || begin >= next || until <= [there[@"last"] doubleValue]) continue;
            there[@"last"] = @(until);
            NSMutableDictionary *line = there[@"own"] ?: changed[[there[@"line"] unsignedIntegerValue]];
            line[@"end"] = @(until);
        }
    }
    NSMutableArray<NSDictionary *> *places = [NSMutableArray array];
    for (NSDictionary *line in changed) [places addObject:[line copy]];
    return @{@"lines": places, @"own": own, @"small": small};
}
