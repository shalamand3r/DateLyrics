#import <UIKit/UIKit.h>

/// what the lock screen shows above its clock when there are no lyrics: the widget that was picked
/// for that place, or the date.
@interface DateLyricsPreviewSlot : UIView

/// whether people see it. what changes then fades in.
@property (nonatomic) BOOL shown;

/// called after refresh, once the widget or the date is there to be seen.
@property (nonatomic, copy) void (^ready)(void);

/// finds out what belongs here. calling it again only changes something if the lock screen did.
- (void)refresh;

/// the date moves on at midnight.
- (void)updateDate;

/// takes the widget away, so it does not go on behind the lyrics.
- (void)clear;

@end
