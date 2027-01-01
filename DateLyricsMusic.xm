// lives in the lock screen's player, next to DateLyricsScrub. see DateLyricsMusic.h.
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <notify.h>
#import <os/lock.h>
#import "DateLyricsMusic.h"

@interface MRUAudioAnalyzer : NSObject
- (float)sampleRate;
@end

@interface MRUWaveformData : NSObject
- (NSArray<NSNumber *> *)amplitudes;
@end

static volatile BOOL gDateLyricsMusicWanted = NO;

static void DateLyricsMusicSend(const void *source, const float levels[DateLyricsMusicCount]) {
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    static DateLyricsMusicShape shape;
    static const void *speaker;
    static BOOL silent;
    static CFTimeInterval last;
    static uint64_t sent;
    static int token = NOTIFY_TOKEN_INVALID;
    os_unfair_lock_lock(&lock);
    CFTimeInterval now = CACurrentMediaTime();
    BOOL loud = NO;
    for (int i = 0; i < DateLyricsMusicCount; i++) loud |= levels[i] > 0.02f;
    // the player can listen to more than one app. one that plays is enough, and a silent one must not be in its way.
    if (source != speaker && now - last < 0.4 && !(loud && silent)) { os_unfair_lock_unlock(&lock); return; }
    speaker = source;
    silent = !loud;
    float shown[DateLyricsMusicCount];
    DateLyricsMusicFollow(&shape, levels, now - last, shown);
    if (now - last > 0.4) sent = 0;
    last = now;
    uint64_t message = DateLyricsMusicPack(shown);
    if ((message || sent) && (token != NOTIFY_TOKEN_INVALID ||
        notify_register_check(kDateLyricsMusicNotification, &token) == NOTIFY_STATUS_OK)) {
        notify_set_state(token, message);
        notify_post(kDateLyricsMusicNotification);
    }
    sent = message; // silence is only told once
    os_unfair_lock_unlock(&lock);
}

%group Spectrum
%hook MRUAudioAnalyzer
- (MRUWaveformData *)binSamples:(float *)samples count:(int)count {
    MRUWaveformData *waveform = %orig;
    if (gDateLyricsMusicWanted && samples && count > 1) {
        float levels[DateLyricsMusicCount];
        DateLyricsMusicFromSpectrum(samples, count, [self sampleRate], levels);
        DateLyricsMusicSend((__bridge const void *)self, levels);
    }
    return waveform;
}
%end
%end

// an ios that keeps this somewhere else: its six finished numbers will do.
%group Finished
%hook MRUWaveformController
- (void)setWaveform:(MRUWaveformData *)waveform {
    %orig;
    if (!gDateLyricsMusicWanted || ![waveform respondsToSelector:@selector(amplitudes)]) return;
    NSArray<NSNumber *> *six = [waveform amplitudes];
    if (six.count < 2) return;
    float levels[DateLyricsMusicCount];
    for (int i = 0; i < DateLyricsMusicCount; i++) {
        float place = (float)i / (DateLyricsMusicCount - 1) * (six.count - 1);
        NSUInteger left = MIN((NSUInteger)place, six.count - 2);
        levels[i] = six[left].floatValue + (six[left + 1].floatValue - six[left].floatValue) * (place - left);
    }
    DateLyricsMusicSend((__bridge const void *)self, levels);
}
%end
%end

%ctor {
    Class analyzer = NSClassFromString(@"MRUAudioAnalyzer"), waveform = NSClassFromString(@"MRUWaveformController");
    if ([analyzer instancesRespondToSelector:@selector(binSamples:count:)] && [analyzer instancesRespondToSelector:@selector(sampleRate)]) %init(Spectrum);
    else if ([waveform instancesRespondToSelector:@selector(setWaveform:)]) %init(Finished);
    else return;
    static int token;
    void (^look)(int) = ^(int wanted) {
        uint64_t state = 0;
        gDateLyricsMusicWanted = notify_get_state(wanted, &state) == NOTIFY_STATUS_OK && state != 0;
    };
    if (notify_register_dispatch(kDateLyricsMusicWantedNotification, &token, dispatch_get_main_queue(), look) == NOTIFY_STATUS_OK) look(token);
}
