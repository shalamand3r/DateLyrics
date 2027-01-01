#import "DateLyricsPreviewSlot.h"
#import <dlfcn.h>

// both the widget and the date are the views that ios itself uses. all of this is private and looked
// up while running. it is the same in ios 16.4 and 17.0. without a widget, or if anything for it is
// missing, the date is shown.
@interface PRSService : NSObject
- (void)fetchActivePosterConfiguration:(void (^)(id active, NSError *error))completion;
@end

@interface NSObject (DateLyricsPreviewSlot)
- (id)lockScreenPosterConfiguration;
- (id)pr_loadComplicationLayoutWithError:(NSError **)error;
- (id)inlineComplication;
- (id)initWithPRSWidget:(id)widget;
- (id)initWithComplicationDescriptor:(id)descriptor;
- (void)invalidate;
- (id)initWithDate:(NSDate *)date textColor:(UIColor *)color;
- (void)setDate:(NSDate *)date;
- (UILabel *)textLabel;
- (void)ensureContentWithTimeout:(double)timeout completion:(void (^)(NSError *error))completion;
+ (id)filterWithType:(NSString *)type;
@end

// how long to wait for the lock screen's answer, and for the widget to be drawn.
static const NSTimeInterval kDateLyricsSlotPatience = 1.0;

static void DateLyricsLoadFramework(NSString *name) {
    dlopen([NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework/%@", name, name].UTF8String, RTLD_LAZY);
}

/// the widget of the lock screen that is in use, or nil. answers on the main thread.
static void DateLyricsFindInlineWidget(void (^completion)(id widget)) {
    static PRSService *service; // has to outlive its requests
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        for (NSString *name in @[@"PosterBoardServices", @"CoverSheetKit", @"PosterKit"]) DateLyricsLoadFramework(name);
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                service = service ?: [NSClassFromString(@"PRSService") new];
                if (![service respondsToSelector:@selector(fetchActivePosterConfiguration:)]) { completion(nil); return; }
                [service fetchActivePosterConfiguration:^(id active, __unused NSError *error) {
                    id widget = nil;
                    @try {
                        id poster = [active respondsToSelector:@selector(lockScreenPosterConfiguration)] ? [active lockScreenPosterConfiguration] : nil;
                        id layout = [poster respondsToSelector:@selector(pr_loadComplicationLayoutWithError:)] ? [poster pr_loadComplicationLayoutWithError:nil] : nil;
                        if ([layout respondsToSelector:@selector(inlineComplication)]) widget = [layout inlineComplication];
                    } @catch (__unused NSException *exception) {}
                    dispatch_async(dispatch_get_main_queue(), ^{ completion(widget); });
                }];
            } @catch (__unused NSException *exception) { completion(nil); }
        });
    });
}

/// the same words as on the lock screen, for when its own date view is not there.
static NSString *DateLyricsDateString(void) {
    NSLocale *locale = [NSLocale localeWithLocaleIdentifier:NSLocale.preferredLanguages.firstObject ?: NSLocale.currentLocale.localeIdentifier];
    if ([NSLocale respondsToSelector:NSSelectorFromString(@"preferredLocale")]) locale = [NSLocale valueForKey:@"preferredLocale"] ?: locale;
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = locale;
    formatter.formattingContext = NSFormattingContextStandalone;
    formatter.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"EEEEMMMMd" options:0 locale:locale];
    return [formatter stringFromDate:NSDate.date];
}

@implementation DateLyricsPreviewSlot {
    UIView *_date;
    UIViewController *_host;
    id _widget; // the one that _host shows
    NSUInteger _request;
    BOOL _wanted, _waiting;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    return self;
}

/// the date of the lock screen itself, which brings its own words, font and size.
- (UIView *)systemDate {
    DateLyricsLoadFramework(@"CoverSheetKit");
    Class dateClass = NSClassFromString(@"CSProminentSubtitleDateView");
    if (![dateClass instancesRespondToSelector:@selector(initWithDate:textColor:)] || ![dateClass instancesRespondToSelector:@selector(setDate:)]) return nil;
    @try {
        UIView *date = [[dateClass alloc] initWithDate:NSDate.date textColor:UIColor.labelColor];
        if (![date isKindOfClass:UIView.class]) return nil;
        if ([date respondsToSelector:@selector(textLabel)]) [(id)date textLabel].textAlignment = NSTextAlignmentCenter;
        return date;
    } @catch (__unused NSException *exception) { return nil; }
}

- (UIView *)plainDate {
    UILabel *date = [UILabel new];
    date.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightSemibold];
    date.textAlignment = NSTextAlignmentCenter;
    date.adjustsFontSizeToFitWidth = YES;
    date.minimumScaleFactor = 0.5;
    return date;
}

- (void)updateDate {
    if ([_date isKindOfClass:UILabel.class]) ((UILabel *)_date).text = DateLyricsDateString();
    else [(id)_date setDate:NSDate.date];
}

- (void)refresh {
    _wanted = _waiting = YES;
    NSUInteger request = ++_request;
    __weak typeof(self) weakSelf = self;
    DateLyricsFindInlineWidget(^(id widget) { [weakSelf showWidget:widget request:request]; });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kDateLyricsSlotPatience * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) slot = weakSelf;
        if (!slot || request != slot->_request || !slot->_waiting) return;
        if (!slot->_host) [slot showDate];
        else [slot arrived:slot->_host.view];
    });
}

/// a widget needs a page to live on, and there is none while the row is scrolled away.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && _wanted && !_host) [self refresh];
}

- (void)dealloc {
    if ([_host respondsToSelector:@selector(invalidate)]) [_host invalidate];
}

- (void)clear {
    _wanted = _waiting = NO;
    _request++; // an answer that is still on its way comes too late
    [self removeWidget];
    _date.alpha = 0.0;
}

- (void)showDate {
    if (!_date) {
        _date = [self systemDate] ?: [self plainDate];
        _date.frame = self.bounds;
        _date.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _date.alpha = 0.0;
        [self addSubview:_date];
    }
    [self updateDate];
    [self arrived:_date];
}

- (void)showWidget:(id)widget request:(NSUInteger)request {
    if (request != _request) return;
    if (_host && [widget isEqual:_widget]) { [self arrived:_host.view]; return; }
    [self removeWidget];
    if (widget) [self addWidget:widget];
    if (!_host) { [self showDate]; return; }
    _date.alpha = 0.0;
    _host.view.alpha = 0.0;
    [self waitForWidget:request];
}

/// another process draws the widget. some have to look up their settings first, and join later.
- (void)waitForWidget:(NSUInteger)request {
    if (request != _request || !_waiting) return;
    __weak typeof(self) weakSelf = self;
    void (^askAgain)(void) = ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 20), dispatch_get_main_queue(), ^{ [weakSelf waitForWidget:request]; });
    };
    id drawn = _host.childViewControllers.firstObject;
    if (![drawn respondsToSelector:@selector(ensureContentWithTimeout:completion:)]) { askAgain(); return; }
    [drawn ensureContentWithTimeout:kDateLyricsSlotPatience completion:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) slot = weakSelf;
            if (!slot || request != slot->_request || !slot->_waiting) return;
            if (error) askAgain(); // it has only just been made
            else [slot arrived:slot->_host.view];
        });
    }];
}

- (void)arrived:(UIView *)view {
    _waiting = NO;
    if (self.shown && view.alpha < 1.0) [UIView animateWithDuration:0.2 animations:^{ view.alpha = 1.0; }];
    else view.alpha = 1.0;
    if (self.ready) self.ready();
}

- (UIViewController *)page {
    for (UIResponder *next = self.nextResponder; next; next = next.nextResponder)
        if ([next isKindOfClass:UIViewController.class]) return (UIViewController *)next;
    return nil;
}

- (void)addWidget:(id)widget {
    UIViewController *page = [self page];
    Class descriptorClass = NSClassFromString(@"PRComplicationDescriptor");
    Class hostClass = NSClassFromString(@"PRInlineComplicationContainerViewController");
    if (!page || ![descriptorClass instancesRespondToSelector:@selector(initWithPRSWidget:)] ||
        ![hostClass instancesRespondToSelector:@selector(initWithComplicationDescriptor:)]) return;
    @try {
        UIViewController *host = [[hostClass alloc] initWithComplicationDescriptor:[[descriptorClass alloc] initWithPRSWidget:widget]];
        if (![host isKindOfClass:UIViewController.class]) return;
        host.view.frame = self.bounds;
        host.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [page addChildViewController:host];
        [self addSubview:host.view];
        [host didMoveToParentViewController:page];
        _host = host;
        _widget = widget;
        [self updateColor];
    } @catch (__unused NSException *exception) { [self removeWidget]; }
}

- (void)removeWidget {
    UIViewController *host = _host;
    _host = nil;
    _widget = nil;
    if (!host) return;
    @try {
        [host willMoveToParentViewController:nil];
        [host.view removeFromSuperview];
        [host removeFromParentViewController];
        if ([host respondsToSelector:@selector(invalidate)]) [host invalidate];
    } @catch (__unused NSException *exception) {}
}

/// a lock screen widget is always white. on a light page it has to be black, as the clock is.
- (void)updateColor {
    BOOL light = self.traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark;
    Class filters = NSClassFromString(@"CAFilter");
    id invert = light && [filters respondsToSelector:@selector(filterWithType:)] ? [filters filterWithType:@"colorInvert"] : nil;
    _host.view.layer.filters = invert ? @[invert] : nil;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self updateColor];
}

@end
