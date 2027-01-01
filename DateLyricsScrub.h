// how the player on the lock screen tells springboard where the finger is on the song's bar.
// it is one number: the lowest two bits say what happened, the rest is the position in thousandths.
#pragma once
#import <Foundation/Foundation.h>

#define kDateLyricsScrubNotification "com.shalamand3r.datelyrics/scrub"

typedef NS_ENUM(uint64_t, DateLyricsScrubPhase) {
    DateLyricsScrubPhaseNone = 0,
    DateLyricsScrubPhaseMoved = 1,     // the finger is down and shows this position
    DateLyricsScrubPhaseReleased = 2,  // ios moves the song there now
    DateLyricsScrubPhaseCancelled = 3, // the song stays where it was
};

static inline uint64_t DateLyricsScrubPack(DateLyricsScrubPhase phase, double seconds) {
    if (!isfinite(seconds) || seconds < 0 || seconds > 1e7) return 0;
    return ((uint64_t)llround(seconds * 1000.0) << 2) | (uint64_t)phase;
}

static inline DateLyricsScrubPhase DateLyricsScrubUnpack(uint64_t message, double *seconds) {
    if (seconds) *seconds = (double)(message >> 2) / 1000.0;
    return (DateLyricsScrubPhase)(message & 3);
}
