// the player on the lock screen is a program of its own. this small part lives in it and tells
// springboard where the finger is while someone drags the song's bar.
#import <UIKit/UIKit.h>
#import <notify.h>
#import "DateLyricsScrub.h"

@interface MRUNowPlayingTimeControlsView : UIView
- (id)slider;
@end

static void DateLyricsScrubSend(DateLyricsScrubPhase phase, UIControl *slider) {
    static int token = NOTIFY_TOKEN_INVALID;
    if (token == NOTIFY_TOKEN_INVALID &&
        notify_register_check(kDateLyricsScrubNotification, &token) != NOTIFY_STATUS_OK) return;
    // the slider counts in seconds. on ios 16 it is a different class, so ask by name.
    double value = 0, length = 0;
    if (phase != DateLyricsScrubPhaseCancelled) {
        if (![slider respondsToSelector:@selector(value)] || ![slider respondsToSelector:@selector(maximumValue)]) return;
        value = [[slider valueForKey:@"value"] doubleValue];
        length = [[slider valueForKey:@"maximumValue"] doubleValue];
        if (!(length > 1.0)) return; // no length, so nothing to drag through
    }
    uint64_t message = DateLyricsScrubPack(phase, value);
    if (!message) return;
    notify_set_state(token, message);
    notify_post(kDateLyricsScrubNotification);
}

// after a flick the bar coasts on for a moment. ios moves the song once it stands still.
static NSUInteger gDateLyricsScrubMove = 0;
static void DateLyricsScrubLifted(UIControl *slider) {
    DateLyricsScrubSend(DateLyricsScrubPhaseMoved, slider);
    NSUInteger move = ++gDateLyricsScrubMove;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 80 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (move == gDateLyricsScrubMove) DateLyricsScrubSend(DateLyricsScrubPhaseReleased, slider);
    });
}

%group Dragging
%hook MRUNowPlayingTimeControlsView
- (void)sliderValueChanged:(UIControl *)slider {
    %orig;
    if (slider.isTracking) {
        gDateLyricsScrubMove++;
        DateLyricsScrubSend(DateLyricsScrubPhaseMoved, slider);
    } else DateLyricsScrubLifted(slider);
}
- (void)sliderTouchCancel:(UIControl *)slider {
    %orig;
    gDateLyricsScrubMove++;
    DateLyricsScrubSend(DateLyricsScrubPhaseCancelled, slider);
}
%end
%end

// only ios 16 has a method of its own for lifting the finger. the typo is apple's.
%group Lifting
%hook MRUNowPlayingTimeControlsView
- (void)sliderTounchUp:(UIControl *)slider {
    %orig;
    DateLyricsScrubLifted(slider);
}
%end
%end

%ctor {
    Class view = NSClassFromString(@"MRUNowPlayingTimeControlsView");
    if ([view instancesRespondToSelector:@selector(sliderValueChanged:)] &&
        [view instancesRespondToSelector:@selector(sliderTouchCancel:)]) %init(Dragging);
    if ([view instancesRespondToSelector:@selector(sliderTounchUp:)]) %init(Lifting);
}
