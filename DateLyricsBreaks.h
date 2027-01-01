#pragma once

// the breaks in which nobody sings. the tweak and its settings page share these rules.

// apple music's own rule: something is shown in every break longer than this, the start of a song included.
static const double DateLyricsBreakLength = 7.0;
static const NSUInteger DateLyricsBreakDots = 3; // a break is a line of three "words"

// this text is never seen, datelyricsbreakpicture.h draws over it. it tells always-on pictures apart.
static inline NSString *DateLyricsBreakText(NSUInteger filled) {
    NSMutableArray<NSString *> *dots = [NSMutableArray array];
    for (NSUInteger i = 0; i < DateLyricsBreakDots; i++) [dots addObject:i < filled ? @"\u25CF" : @"\u25CB"];
    return [dots componentsJoinedByString:@" "];
}

// each third takes an equal share of the break, so the last one is full when the singing starts.
static inline double DateLyricsBreakDotTime(double begin, double end, NSUInteger dot) {
    return dot < DateLyricsBreakDots ? begin + (end - begin) * dot / DateLyricsBreakDots : end;
}
