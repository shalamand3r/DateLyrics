// how loud the song is right now, from low notes to high, for the pictures in a gap.
// ios itself listens to the playing app for the small waveform in its player, about 15 times a
// second. the part of datelyrics inside that player takes what ios worked out anyway, makes nine
// numbers of it and sends them to springboard as one number. nothing is recorded or listened to here.
#pragma once
#import <math.h>
#import <stdint.h>
#import <string.h>

#define DateLyricsMusicCount 9
#define kDateLyricsMusicNotification "com.shalamand3r.datelyrics/music"
// its state is 1 while such a picture is on a lit lock screen. nothing is worked out or sent otherwise.
#define kDateLyricsMusicWantedNotification "com.shalamand3r.datelyrics/music.wanted"

/// nine numbers from 0 to 1 become one, seven bits each. zero is silence.
static inline uint64_t DateLyricsMusicPack(const float levels[DateLyricsMusicCount]) {
    uint64_t message = 0;
    for (int i = 0; i < DateLyricsMusicCount; i++) {
        float level = levels[i] > 0 ? fminf(levels[i], 1) : 0; // also catches a broken number
        message |= (uint64_t)lrintf(level * 127) << (i * 7);
    }
    return message;
}

static inline void DateLyricsMusicUnpack(uint64_t message, float levels[DateLyricsMusicCount]) {
    for (int i = 0; i < DateLyricsMusicCount; i++) levels[i] = (message >> (i * 7) & 127) / 127.0f;
}

// the borders between the nine, in hertz. most of a melody is between 250 and 1000.
static const float DateLyricsMusicEdges[DateLyricsMusicCount + 1] = {20, 117, 164, 258, 352, 492, 960, 1900, 5300, 16000};
// ios adds everything up in six groups and has a curve for them. each of the nine uses the curve of its group.
static const float DateLyricsMusicAppleEdges[7] = {20, 81, 170, 527, 1500, 4500, 10000};
static const int DateLyricsMusicAppleGroup[DateLyricsMusicCount] = {0, 1, 2, 2, 2, 3, 3, 4, 5};

/// the curve ios uses for its own waveform, the same on 16.4 and 17.0. high notes count a bit less.
static inline float DateLyricsMusicCurve(float sum, int group) {
    float level = powf(fmaxf(sum, 0) * 0.6f, 0.4f), x = fminf(level * (1 - 0.15f * group), 1); // beyond 1 the curve falls
    float curve = x * (3.840823f + x * (-8.182433f + x * (7.772333f - 2.430722f * x)));
    return fminf(fmaxf(curve * level, 0), 1);
}

static inline void DateLyricsMusicFromSpectrum(const float *spectrum, int count, float sampleRate, float levels[DateLyricsMusicCount]) {
    float sums[DateLyricsMusicCount] = {0}, step = (sampleRate > 4000 ? sampleRate : 48000) / (count * 2);
    int bins[DateLyricsMusicCount] = {0}, apple[6] = {0};
    memset(levels, 0, sizeof(float) * DateLyricsMusicCount);
    for (int bin = 1, band = 0, group = 0; bin < count; bin++) {
        float hertz = bin * step;
        if (hertz < DateLyricsMusicEdges[0]) continue;
        if (hertz >= DateLyricsMusicEdges[DateLyricsMusicCount]) break;
        while (hertz >= DateLyricsMusicEdges[band + 1]) band++;
        while (group < 6 && hertz >= DateLyricsMusicAppleEdges[group + 1]) group++;
        sums[band] += spectrum[bin];
        bins[band]++;
        if (group < 6) apple[group]++;
    }
    for (int i = 0; i < DateLyricsMusicCount; i++) {
        int group = DateLyricsMusicAppleGroup[i];
        levels[i] = DateLyricsMusicCurve(bins[i] ? sums[i] / bins[i] * apple[group] : 0, group);
    }
}

/// a loud song would keep every bar at the top and a quiet one at the bottom. so each bar goes mostly
/// by its own highs and lows of the last seconds, and a bit by how loud it is next to the others.
typedef struct {
    float low[DateLyricsMusicCount], high[DateLyricsMusicCount], shown[DateLyricsMusicCount], loudest;
    int started;
} DateLyricsMusicShape;

static inline void DateLyricsMusicFollow(DateLyricsMusicShape *shape, const float levels[DateLyricsMusicCount], float seconds, float out[DateLyricsMusicCount]) {
    if (seconds > 3 || !(seconds >= 0)) shape->started = 0; // another gap, maybe another song
    seconds = fminf(fmaxf(seconds, 0.01f), 0.2f);
    float loudest = 0, mixed[DateLyricsMusicCount];
    for (int i = 0; i < DateLyricsMusicCount; i++) loudest = fmaxf(loudest, levels[i]);
    if (loudest < 0.02f) { // silence: down to dots, but what was learned stays
        for (int i = 0; i < DateLyricsMusicCount; i++) {
            shape->shown[i] *= expf(-seconds / 0.1f);
            out[i] = shape->shown[i] = shape->shown[i] < 0.03f ? 0 : shape->shown[i];
        }
        return;
    }
    if (!shape->started) shape->loudest = 0;
    shape->loudest = fmaxf(loudest, shape->loudest * expf(-seconds / 12));
    for (int i = 0; i < DateLyricsMusicCount; i++) {
        float level = levels[i];
        if (!shape->started) {
            shape->low[i] = level * 0.6f;
            shape->high[i] = level * 1.15f;
            shape->shown[i] = 0;
        }
        shape->low[i] = fminf(level, shape->low[i] + (level - shape->low[i]) * (1 - expf(-seconds / 3)));
        shape->high[i] = fmaxf(level, shape->high[i] + (level - shape->high[i]) * (1 - expf(-seconds / 5)));
        // a held note must not turn into noise, so there is a smallest distance.
        float own = fminf((level - shape->low[i]) / fmaxf(shape->high[i] - shape->low[i], 0.3f), 1);
        mixed[i] = 0.7f * own + 0.3f * fminf(level / fmaxf(shape->loudest, 0.3f), 1);
    }
    shape->started = 1;
    for (int i = 0; i < DateLyricsMusicCount; i++) {
        float sides = mixed[i ? i - 1 : 0] + mixed[i + 1 < DateLyricsMusicCount ? i + 1 : i];
        float level = powf((mixed[i] + 0.05f * sides) / 1.1f, 0.75f); // livelier in the middle
        // up at once, down a little slower, like a level meter.
        shape->shown[i] = fmaxf(level, shape->shown[i] + (level - shape->shown[i]) * (1 - expf(-seconds / 0.09f)));
        out[i] = shape->shown[i];
    }
}
