#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "DateLyricsRootListController.h"
#import "DateLyricsPreviewView.h"
#import "DateLyricsPreviewFeed.h"
#import "DateLyricsPreviewSample.h"
#import "../DateLyricsJSON.h"
#import "../DateLyricsStorage.h"
#import "../DateLyricsProviderOrder.h"
#import "../DateLyricsPreferences.h"
#import "../DateLyricsBreakPicture.h"
#import "GitHubRow.h"
#import <Preferences/PSControlTableCell.h>
#import <Preferences/PSSliderTableCell.h>

@interface PSSpecifier (DateLyrics)
- (void)setValues:(NSArray *)values titles:(NSArray *)titles;
@end

static NSArray<NSDictionary<NSString *, NSString *> *> *DateLyricsFontOptions(void) {
	static NSArray<NSDictionary<NSString *, NSString *> *> *cachedOptions = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		NSArray<NSString *> *preferenceOrder = @[@"DemiBold", @"Semibold", @"SemiBold", @"Bold", @"Medium", @"Regular", @"Roman", @"Book", @"Light"];
		NSMutableArray<NSDictionary<NSString *, NSString *> *> *options = [NSMutableArray array];
		NSArray<NSString *> *families = [[UIFont familyNames] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];

		for (NSString *family in families) {
			NSArray<NSString *> *fontNames = [[UIFont fontNamesForFamilyName:family] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
			if (fontNames.count == 0) continue;

			NSString *chosenFontName = fontNames.firstObject;
			NSInteger chosenRank = NSIntegerMax;
			for (NSString *fontName in fontNames) {
				NSString *lowerName = fontName.lowercaseString;
				NSInteger rank = preferenceOrder.count + 10;
				for (NSUInteger i = 0; i < preferenceOrder.count; i++) {
					if ([lowerName containsString:[preferenceOrder[i] lowercaseString]]) {
						rank = (NSInteger)i;
						break;
					}
				}
				if (rank < chosenRank) {
					chosenRank = rank;
					chosenFontName = fontName;
				}
			}

			[options addObject:@{
				@"title": family,
				@"value": chosenFontName
			}];
			// the default is another face of its family. without a row of its own it could not be ticked.
			NSString *defaultName = DateLyricsPreferenceDefaults()[@"CustomFontName"];
			if ([fontNames containsObject:defaultName] && ![chosenFontName isEqualToString:defaultName]) {
				[options addObject:@{
					@"title": [family stringByAppendingString:@" (Default)"],
					@"value": defaultName
				}];
			}
		}

		cachedOptions = [options copy];
	});
	return cachedOptions;
}

static NSArray<NSString *> *DateLyricsFontTitles(void) {
	NSMutableArray<NSString *> *titles = [NSMutableArray array];
	for (NSDictionary<NSString *, NSString *> *option in DateLyricsFontOptions()) {
		[titles addObject:option[@"title"] ?: option[@"value"]];
	}
	return [titles copy];
}

static NSArray<NSString *> *DateLyricsFontValues(void) {
	NSMutableArray<NSString *> *values = [NSMutableArray array];
	for (NSDictionary<NSString *, NSString *> *option in DateLyricsFontOptions()) {
		[values addObject:option[@"value"] ?: @""];
	}
	return [values copy];
}

static NSDictionary *DateLyricsCurrentPrefs(void) {
    return DateLyricsPreferenceSnapshot();
}

static void DateLyricsSavePreferences(NSDictionary<NSString *, id> *values) {
	CFStringRef domain = CFSTR("com.shalamand3r.datelyrics");
	for (NSString *key in values) CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)values[key], domain);
	CFPreferencesAppSynchronize(domain);
	CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.shalamand3r.datelyrics/ReloadPrefs"), NULL, NULL, YES);
}

// some rows of the settings each stand for two saved choices. these turn them into one and back,
// so everything people chose before still counts.
static NSString * const kDateLyricsSystemFont = @"";
static const NSInteger kDateLyricsNoBreaks = -1;

static id DateLyricsShownChoice(NSString *key) {
	NSDictionary *prefs = DateLyricsCurrentPrefs();
	if ([key isEqualToString:@"CustomFontName"]) return [prefs[@"UseCustomFont"] boolValue] ? prefs[key] : kDateLyricsSystemFont;
	if ([key isEqualToString:@"BreakStyle"]) {
		return @([prefs[@"BreakDots"] boolValue] ? DateLyricsBreakKnownStyle([prefs[key] integerValue]) : kDateLyricsNoBreaks);
	}
	if ([key isEqualToString:@"AdlibStyle"]) return prefs[key];
	return nil;
}

static BOOL DateLyricsSaveChoice(NSString *key, id value) {
	if ([key isEqualToString:@"CustomFontName"]) {
		DateLyricsSavePreferences([value length] == 0 ? @{@"UseCustomFont": @NO} : @{@"UseCustomFont": @YES, key: value});
	} else if ([key isEqualToString:@"BreakStyle"]) {
		DateLyricsSavePreferences([value integerValue] == kDateLyricsNoBreaks ? @{@"BreakDots": @NO} : @{@"BreakDots": @YES, key: value});
	} else if ([key isEqualToString:@"AdlibStyle"]) {
		DateLyricsSavePreferences(@{key: value});
	} else {
		return NO;
	}
	return YES;
}

static NSArray *DateLyricsChoiceValues(NSString *key) {
	if ([key isEqualToString:@"CustomFontName"]) return [@[kDateLyricsSystemFont] arrayByAddingObjectsFromArray:DateLyricsFontValues()];
	if ([key isEqualToString:@"BreakStyle"]) return [@[@(kDateLyricsNoBreaks)] arrayByAddingObjectsFromArray:DateLyricsBreakStyles()];
	return @[@(DateLyricsAdlibsOff), @(DateLyricsAdlibsInLine), @(DateLyricsAdlibsSecondary)];
}

static NSArray<NSString *> *DateLyricsChoiceTitles(NSString *key) {
	if ([key isEqualToString:@"CustomFontName"]) return [@[@"System"] arrayByAddingObjectsFromArray:DateLyricsFontTitles()];
	if ([key isEqualToString:@"BreakStyle"]) return [@[@"None"] arrayByAddingObjectsFromArray:DateLyricsBreakStyleNames()];
	return DateLyricsAdlibStyleNames();
}

static UIColor *DateLyricsPink(void) {
	return [UIColor colorWithRed:255/255.0 green:134/255.0 blue:192/255.0 alpha:1.0];
}

/// an icon in the same square on every row, so that the titles line up. its image view tints it.
static UIImage *DateLyricsRowSymbol(NSString *name) {
	UIImageSymbolConfiguration *look = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium];
	UIImage *symbol = name.length ? [UIImage systemImageNamed:name withConfiguration:look] : nil;
	if (!symbol) return nil;
	CGSize box = CGSizeMake(29, 29);
	CGFloat scale = MIN(1.0, MIN(box.width / symbol.size.width, box.height / symbol.size.height));
	CGSize size = CGSizeMake(symbol.size.width * scale, symbol.size.height * scale);
	return [[[[UIGraphicsImageRenderer alloc] initWithSize:box] imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
		[symbol drawInRect:CGRectMake((box.width - size.width) / 2, (box.height - size.height) / 2, size.width, size.height)];
	}] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

// settings does not draw iconImageSystem by itself on every ios.
static void DateLyricsAddRowSymbols(NSArray<PSSpecifier *> *specs) {
	for (PSSpecifier *spec in specs) {
		UIImage *symbol = DateLyricsRowSymbol([spec propertyForKey:@"iconImageSystem"][@"name"]);
		if (symbol) [spec setProperty:symbol forKey:@"iconImage"];
	}
}

static void DateLyricsTintRowSymbol(UITableViewCell *cell, PSSpecifier *spec) {
	if ([spec propertyForKey:@"iconImageSystem"])
		cell.imageView.tintColor = [[spec propertyForKey:@"isDestructive"] boolValue] ? UIColor.systemRedColor : DateLyricsPink();
}

static const CGFloat kDateLyricsPreviewHeight = 112.0;

@interface PSListController (DateLyricsRows)
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath;
@end

// a row of its own kind, so that no other row reuses the one with the preview in it.
@interface DateLyricsPreviewCell : PSTableCell
@end

@implementation DateLyricsPreviewCell
@end

@interface DateLyricsRootListController ()
@property (nonatomic, strong) UIImageView *headerImageView;
@property (nonatomic, strong) DateLyricsPreviewView *navPreview;
@property (nonatomic, strong) DateLyricsPreviewView *headerPreview;
@property (nonatomic, strong) DateLyricsPreviewFeed *previewFeed;
@property (nonatomic, strong) UILabel *titleLabel; // the big one on the page
@property (nonatomic, strong) UILabel *barTitle;   // and the one that takes over in the navigation bar
@property (nonatomic, assign) BOOL pillShown;
@property (nonatomic, assign) BOOL tweakOff;
@property (nonatomic, assign) BOOL barTitleShown;
@property (nonatomic, assign) CGFloat previewBottom;
@property (nonatomic, assign) BOOL observingScroll;
@property (nonatomic, assign) BOOL clearingCache;
@property (nonatomic, assign) NSUInteger cacheSizeRequest;
@end

static dispatch_queue_t DateLyricsCacheMaintenanceQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("com.shalamand3r.datelyrics.cache-maintenance", DISPATCH_QUEUE_SERIAL); });
    return queue;
}

static unsigned long long DateLyricsTotalLyricsCacheSize(void) {
    unsigned long long total = 0;
    for (NSString *root in DateLyricsStorageCacheRoots(NSClassFromString(@"LSApplicationProxy")))
        total += DateLyricsGetPathSize(root, NSFileManager.defaultManager);
    return total;
}

static NSString *DateLyricsFormattedCacheSize(unsigned long long bytes) {
    if (bytes == 0) return @"0 KB";
    if (bytes < 1024) return @"1 KB";
    return [NSByteCountFormatter stringFromByteCount:(long long)bytes countStyle:NSByteCountFormatterCountStyleFile];
}

static void DateLyricsApplyRedColorToView(UIView *view) {
    if (!view) return;
    view.tintColor = UIColor.systemRedColor;
    if ([view isKindOfClass:UILabel.class]) {
        ((UILabel *)view).textColor = UIColor.systemRedColor;
    } else if ([view isKindOfClass:UIButton.class]) {
        UIButton *button = (UIButton *)view;
        button.tintColor = UIColor.systemRedColor;
        [button setTitleColor:UIColor.systemRedColor forState:UIControlStateNormal];
        [button setTitleColor:UIColor.systemRedColor forState:UIControlStateHighlighted];
        [button setTitleColor:UIColor.systemRedColor forState:UIControlStateSelected];
    }
    for (UIView *sub in view.subviews) {
        DateLyricsApplyRedColorToView(sub);
    }
}

static void DateLyricsStyleDestructiveCell(UITableViewCell *cell, PSSpecifier *specifier) {
    if (!cell || ![[specifier propertyForKey:@"isDestructive"] boolValue]) return;
    cell.tintColor = UIColor.systemRedColor;
    cell.contentView.tintColor = UIColor.systemRedColor;
    cell.textLabel.textColor = UIColor.systemRedColor;
    if ([cell isKindOfClass:PSTableCell.class])
        ((PSTableCell *)cell).titleLabel.textColor = UIColor.systemRedColor;
    DateLyricsApplyRedColorToView(cell);
}

static void DateLyricsWipeLyricsCaches(void) {
    for (NSString *root in DateLyricsStorageCacheRoots(NSClassFromString(@"LSApplicationProxy"))) {
        DateLyricsRemoveCachedLyrics(root, NSFileManager.defaultManager);
        DateLyricsRemoveCachedLyrics([root stringByAppendingPathComponent:@"External"], NSFileManager.defaultManager);
    }

    // music may be closed when the notification is posted; clear on its next launch too.
    NSNumber *generation = (__bridge_transfer NSNumber *)CFPreferencesCopyAppValue(
        CFSTR("CacheGeneration"), (__bridge CFStringRef)kDateLyricsPrefsSuite);
    NSUInteger nextGeneration = [generation isKindOfClass:NSNumber.class] ? generation.unsignedIntegerValue + 1 : 1;
    CFPreferencesSetAppValue(CFSTR("CacheGeneration"), (__bridge CFNumberRef)@(nextGeneration),
        (__bridge CFStringRef)kDateLyricsPrefsSuite);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDateLyricsPrefsSuite);

    // each injected host owns its cache and cancels in-flight writes when it
    // handles clearcaches. preferences.app cannot access those containers.
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.shalamand3r.datelyrics/ClearCaches"), NULL, NULL, YES);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.shalamand3r.datelyrics/ReloadPrefs"), NULL, NULL, YES);
}

@implementation DateLyricsRootListController

/// pushes the current preferences (plus the value that is changing right now, which the
/// defaults store may not have flushed yet) into both preview views.
- (void)amlRefreshMainPreviewWithKey:(NSString *)key value:(id)value {
	NSMutableDictionary *prefs = [DateLyricsCurrentPrefs() mutableCopy];
	if (key.length > 0 && value) prefs[key] = value;
	[self.navPreview applySettings:prefs];
	[self.headerPreview applySettings:prefs];
	BOOL off = ![prefs[@"Enabled"] boolValue];
	if (off == self.tweakOff) return;
	self.tweakOff = off;
	[self amlUpdateBarAnimated:self.observingScroll];
}

- (void)amlRefreshMainPreview {
	[self amlRefreshMainPreviewWithKey:nil value:nil];
}

/// the one of the two previews that can be seen. the other one does not run.
- (DateLyricsPreviewView *)amlVisiblePreview {
	return self.pillShown ? self.navPreview : self.headerPreview;
}

- (void)startPreviewAnimation {
	[self.previewFeed start]; // also while the tweak is off, so the right line is there when it is turned on
	[[self amlVisiblePreview] start];
}

- (void)stopPreviewAnimation {
	[self.previewFeed stop];
	[self.navPreview stop];
	[self.headerPreview stop];
}

- (NSArray *)specifiers {
	if (!_specifiers) {
		NSMutableArray *specs = [[self loadSpecifiersFromPlistName:@"Root" target:self] mutableCopy];
		NSDictionary *prefs = DateLyricsCurrentPrefs();
		for (PSSpecifier *spec in specs) {
			NSString *specifierKey = [spec propertyForKey:@"key"];

			if ([specifierKey isEqualToString:@"CustomFontName"] || [specifierKey isEqualToString:@"BreakStyle"] || [specifierKey isEqualToString:@"AdlibStyle"]) {
				[spec setValues:DateLyricsChoiceValues(specifierKey) titles:DateLyricsChoiceTitles(specifierKey)];
			}
			if ([specifierKey isEqualToString:@"MusixmatchEnabled"]) [spec setValues:@[@NO, @YES] titles:@[@"Off", @"On"]];

            if ([specifierKey isEqualToString:@"AODEnabled"]) {
                [spec setProperty:@([prefs[@"AODDeviceSupported"] boolValue]) forKey:@"enabled"];
            }
		}

		DateLyricsAddRowSymbols(specs);
		_specifiers = [specs copy];
	}
	return _specifiers;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
	UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
	PSSpecifier *specifier = [self specifierAtIndexPath:indexPath];

	DateLyricsTintRowSymbol(cell, specifier);
	DateLyricsStyleDestructiveCell(cell, specifier);
	GitHubRowStyle(cell, specifier);
	if ([[specifier propertyForKey:@"id"] isEqual:@"LyricPreview"] && self.headerPreview) {
		cell.selectionStyle = UITableViewCellSelectionStyleNone;
		self.headerPreview.frame = cell.contentView.bounds;
		[cell.contentView addSubview:self.headerPreview];
	}

	return cell;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
	DateLyricsStyleDestructiveCell(cell, [self specifierAtIndexPath:indexPath]); // a button picks its own colour late
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
	if ([[[self specifierAtIndexPath:indexPath] propertyForKey:@"id"] isEqual:@"LyricPreview"]) return kDateLyricsPreviewHeight;
	return [super tableView:tableView heightForRowAtIndexPath:indexPath];
}

/// there used to be a choice of 5 or 15 seconds. one that an older version saved would stay forever.
- (void)amlForgetRequestTimeout {
	CFStringRef suite = (__bridge CFStringRef)kDateLyricsPrefsSuite;
	if (!(__bridge_transfer id)CFPreferencesCopyAppValue(CFSTR("LyricsRequestTimeout"), suite)) return;
	CFPreferencesSetAppValue(CFSTR("LyricsRequestTimeout"), NULL, suite);
	CFPreferencesAppSynchronize(suite);
	CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.shalamand3r.datelyrics/ReloadPrefs"), NULL, NULL, YES);
}

- (void)loadView {
	[super loadView];
	[self amlForgetRequestTimeout];

	UITableView *tableView = [self table];
	tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
	self.navigationItem.backButtonTitle = @"Back";

	// the navigation bar: the small title and a small preview share one place, see amlupdatebar.
	CGFloat pillWidth = MIN(250.0, [UIScreen mainScreen].bounds.size.width - 150.0);
	UIView *titleView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, pillWidth, 44)];
	titleView.backgroundColor = [UIColor clearColor];
	self.navPreview = [[DateLyricsPreviewView alloc] initWithFrame:CGRectMake(0, 5, pillWidth, 34) card:NO];
	self.navPreview.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[titleView addSubview:self.navPreview];
	self.barTitle = [[UILabel alloc] initWithFrame:titleView.bounds];
	self.barTitle.text = @"DateLyrics";
	self.barTitle.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
	self.barTitle.textAlignment = NSTextAlignmentCenter;
	self.barTitle.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[titleView addSubview:self.barTitle];
	// these two are faded, not the title view: the navigation bar changes the alpha of that one itself.
	self.navPreview.alpha = 0.0;
	self.barTitle.alpha = 0.0;
	self.navigationItem.titleView = titleView;

	UIView *headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tableView.bounds.size.width, 182)];

	self.headerImageView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 20, 100, 100)];
	self.headerImageView.contentMode = UIViewContentModeScaleAspectFit;
	self.headerImageView.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
	self.headerImageView.center = CGPointMake(headerView.center.x, self.headerImageView.center.y);
	self.headerImageView.layer.cornerRadius = 22;
	self.headerImageView.layer.cornerCurve = kCACornerCurveContinuous;
	self.headerImageView.layer.masksToBounds = YES;
	[headerView addSubview:self.headerImageView];

	UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 130, headerView.bounds.size.width, 40)];
	titleLabel.text = @"DateLyrics";
	titleLabel.font = [UIFont systemFontOfSize:30 weight:UIFontWeightBold];
	titleLabel.textAlignment = NSTextAlignmentCenter;
	titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
	titleLabel.accessibilityTraits |= UIAccessibilityTraitHeader;
	[headerView addSubview:titleLabel];
	self.titleLabel = titleLabel;

	// the lock-screen card: a faithful, full-width miniature (same width the lyric line really
	// has), so marquee, split lines and the progressive fill read the way they will on device.
	// it sits in the preview row, which draws the background and the corners.
	self.headerPreview = [[DateLyricsPreviewView alloc] initWithFrame:CGRectMake(0, 0, MAX(tableView.bounds.size.width - 32, 100), kDateLyricsPreviewHeight) card:YES];
	self.headerPreview.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	self.headerPreview.backgroundColor = UIColor.clearColor;

	// one feed drives both: the song that is actually playing when there is one, the sample otherwise.
	self.previewFeed = [DateLyricsPreviewFeed new];
	self.previewFeed.placeholderLines = DateLyricsSharedPreviewData();
	[self.previewFeed addView:self.navPreview];
	[self.previewFeed addView:self.headerPreview];

	tableView.tableHeaderView = headerView;
	[self amlRefreshMainPreview];
	[self amlUpdateHeaderArtwork];
}

/// whether the preview row is above the visible area. a row that left the screen is taken away, so
/// its last place is remembered.
- (BOOL)amlPreviewScrolledAway {
	UITableView *table = self.table;
	if (self.headerPreview.window && [self.headerPreview isDescendantOfView:table])
		self.previewBottom = CGRectGetMaxY([table convertRect:self.headerPreview.bounds fromView:self.headerPreview]);
	return self.previewBottom > 0 && table.contentOffset.y + table.adjustedContentInset.top >= self.previewBottom;
}

/// the bar is empty at the top. once the big title has scrolled away it shows the small one, and once the preview
/// has as well, a small preview takes over. so the lyrics can be watched from anywhere, and never twice.
/// while the tweak is off there is nothing to watch, and the small title stays.
- (void)amlUpdateBarAnimated:(BOOL)animated {
	UITableView *table = self.table;
	if (!table || !self.headerPreview) return;
	BOOL pill = [self amlPreviewScrolledAway] && !self.tweakOff;
	BOOL title = !pill && table.contentOffset.y + table.adjustedContentInset.top >= CGRectGetMaxY(self.titleLabel.frame);
	if (animated && pill == self.pillShown && title == self.barTitleShown) return;
	if (pill != self.pillShown) {
		[[self amlVisiblePreview] stop];
		self.pillShown = pill;
		[[self amlVisiblePreview] start];
	}
	self.barTitleShown = title;
	void (^show)(void) = ^{
		self.navPreview.alpha = pill ? 1.0 : 0.0;
		self.barTitle.alpha = title ? 1.0 : 0.0;
	};
	if (animated) {
		[UIView animateWithDuration:0.2 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseInOut animations:show completion:nil];
		return;
	}
	[self.navPreview.layer removeAllAnimations];
	[self.barTitle.layer removeAllAnimations];
	show();
}

- (void)viewDidAppear:(BOOL)animated {
	[super viewDidAppear:animated];
	[self amlUpdateBarAnimated:NO]; // a navigation transition may have touched it
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
	if ([keyPath isEqualToString:@"contentOffset"] && object == self.table) {
		[self amlUpdateBarAnimated:YES];
		return;
	}
	[super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

- (void)viewWillAppear:(BOOL)animated {
	[super viewWillAppear:animated];

	UIColor *tintColor = DateLyricsPink();
	[UISwitch appearanceWhenContainedInInstancesOfClasses:@[[self class]]].onTintColor = tintColor;
	self.view.tintColor = tintColor;
	[self amlUpdateHeaderArtwork];

	GitHubRowLoad(self);
	// these are chosen on their own pages.
	for (NSString *row in @[@"Font", @"AdlibStyle", @"BreakStyle", @"OnlineLyrics"]) [self reloadSpecifierID:row animated:NO];
	[self updateCacheSize];
	[self amlRefreshMainPreview];
	[self startPreviewAnimation];
	if (!self.observingScroll && self.table) {
		[self.table addObserver:self forKeyPath:@"contentOffset" options:NSKeyValueObservingOptionNew context:NULL];
		self.observingScroll = YES;
	}
	[self amlUpdateBarAnimated:YES];
}

- (void)viewWillDisappear:(BOOL)animated {
	[super viewWillDisappear:animated];
	[self stopPreviewAnimation];
	if (self.observingScroll) {
		[self.table removeObserver:self forKeyPath:@"contentOffset"];
		self.observingScroll = NO;
	}
}

- (void)dealloc {
	if (self.observingScroll) {
		@try { [self.table removeObserver:self forKeyPath:@"contentOffset"]; } @catch (__unused NSException *e) {}
	}
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
	[super traitCollectionDidChange:previousTraitCollection];
	[self amlUpdateHeaderArtwork];
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if ([key isEqualToString:@"AODEnabled"])
        return @(DateLyricsBoolPreference(key, nil));
    id choice = DateLyricsShownChoice(key);
    if (choice) return choice;
    return [super readPreferenceValue:specifier];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
	NSString *key = [specifier propertyForKey:@"key"];
	BOOL choice = DateLyricsSaveChoice(key, value);
	if (!choice) [super setPreferenceValue:value specifier:specifier];

	UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
	[haptic impactOccurred];
	if (choice) {
		[self amlRefreshMainPreview];
		return;
	}

	[self amlRefreshMainPreviewWithKey:key value:value];
}

- (void)amlUpdateHeaderArtwork {
	if (!self.headerImageView) return;

	NSString *resourceName = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? @"DateLyricsIconDark" : @"DateLyricsIconLight";
	NSString *path = [[NSBundle bundleForClass:[self class]] pathForResource:resourceName ofType:@"png"];
	self.headerImageView.image = [UIImage imageWithContentsOfFile:path];
}

/// puts the size of the saved lyrics behind the name of the row.
- (void)updateCacheSize {
	NSUInteger request = ++self.cacheSizeRequest;
	__weak typeof(self) weakSelf = self;
	dispatch_async(DateLyricsCacheMaintenanceQueue(), ^{
		unsigned long long size = DateLyricsTotalLyricsCacheSize();
		dispatch_async(dispatch_get_main_queue(), ^{
			typeof(self) page = weakSelf;
			PSSpecifier *row = request == page.cacheSizeRequest ? [page specifierForID:@"ClearCache"] : nil;
			if (!row) return;
			NSString *title = [NSString stringWithFormat:@"Clear Lyrics Cache (%@)", DateLyricsFormattedCacheSize(size)];
			if ([row.name isEqualToString:title]) return;
			row.name = title;
			[row setProperty:title forKey:@"label"];
			[page reloadSpecifier:row animated:NO];
			dispatch_async(dispatch_get_main_queue(), ^{
				NSIndexPath *place = [page indexPathForSpecifier:row];
				if (place) DateLyricsStyleDestructiveCell([page.table cellForRowAtIndexPath:place], row);
			});
		});
	});
}

// not clearcache: apple's list has a method of that name, and calls it when a page opens.
- (void)amlClearSavedLyrics {
	if (self.clearingCache) return;
	self.clearingCache = YES;
	[[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy] impactOccurred];
	dispatch_async(DateLyricsCacheMaintenanceQueue(), ^{
		DateLyricsWipeLyricsCaches();
		dispatch_async(dispatch_get_main_queue(), ^{
			self.clearingCache = NO;
			[self updateCacheSize];
			// the music app clears its own part a moment later.
			dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self updateCacheSize]; });
			UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Lyrics Cache Cleared"
				message:@"Resume playback in your music app to fetch fresh lyrics." preferredStyle:UIAlertControllerStyleAlert];
			[alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
			[self presentViewController:alert animated:YES completion:nil];
		});
	});
}

- (void)openGithub {
	UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
	[haptic impactOccurred];
	[[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"https://github.com/shalamand3r/DateLyrics"] options:@{} completionHandler:nil];
}

@end

/// a list of choices with the lyrics preview on top. the font, ad-lib and break pages are each one.
@interface DateLyricsChoiceListController ()
@property (nonatomic, strong) DateLyricsPreviewView *previewView;
@property (nonatomic, strong) DateLyricsPreviewFeed *previewFeed;
@property (nonatomic, strong) UIView *previewBar;
@property (nonatomic) BOOL choiceShown;
@end

@implementation DateLyricsChoiceListController

- (NSString *)choiceKey { return nil; }

- (NSArray<PSSpecifier *> *)choiceSpecifiers {
	NSString *key = [self choiceKey];
	NSArray *values = DateLyricsChoiceValues(key), *titles = DateLyricsChoiceTitles(key);
	NSMutableArray *specs = [NSMutableArray arrayWithCapacity:values.count];
	for (NSUInteger i = 0; i < values.count; i++) {
		PSSpecifier *spec = [PSSpecifier preferenceSpecifierNamed:titles[i] target:self set:NULL get:NULL detail:Nil cell:PSListItemCell edit:Nil];
		[spec setProperty:values[i] forKey:@"choice"];
		[specs addObject:spec];
	}
	return specs;
}

- (void)refreshPreviewWithKey:(NSString *)key value:(id)value {
	NSMutableDictionary *prefs = [DateLyricsCurrentPrefs() mutableCopy];
	if (key && value) prefs[key] = value;
	[self.previewView applySettings:prefs];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	// the same text-only preview as the main page, driven by the same feed.
	CGFloat width = MIN(250.0, [UIScreen mainScreen].bounds.size.width - 150.0);
	UIView *titleView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 44)];
	titleView.backgroundColor = [UIColor clearColor];
	self.previewView = [[DateLyricsPreviewView alloc] initWithFrame:CGRectMake(0, 5, width, 34) card:NO];
	self.previewView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[titleView addSubview:self.previewView];
	self.previewBar = titleView;

	self.previewFeed = [DateLyricsPreviewFeed new];
	self.previewFeed.placeholderLines = DateLyricsSharedPreviewData();
	[self.previewFeed addView:self.previewView];
}

- (void)viewWillAppear:(BOOL)animated {
	[super viewWillAppear:animated];
	UIColor *tintColor = DateLyricsPink();
	[UISwitch appearanceWhenContainedInInstancesOfClasses:@[[self class]]].onTintColor = tintColor;
	self.view.tintColor = tintColor;
	[self refreshPreviewWithKey:nil value:nil];
	// without the tweak there are no lyrics to preview, and the name of the page is shown.
	BOOL on = DateLyricsBoolPreference(@"Enabled", nil);
	self.navigationItem.titleView = on ? self.previewBar : nil;
	if (!on) return;
	[self.previewFeed start];
	[self.previewView start];
}

/// opens the page where the tick is. the font list is long.
- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	if (self.choiceShown || CGRectGetHeight(self.table.bounds) < 1.0) return;
	self.choiceShown = YES;
	id choice = DateLyricsShownChoice([self choiceKey]);
	for (PSSpecifier *spec in self.specifiers) {
		if (![[spec propertyForKey:@"choice"] isEqual:choice]) continue;
		NSIndexPath *row = [self indexPathForSpecifier:spec];
		if (row && CGRectGetMaxY([self.table rectForRowAtIndexPath:row]) > CGRectGetHeight(self.table.bounds) * 0.75)
			[self.table scrollToRowAtIndexPath:row atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
		return;
	}
}

- (void)viewWillDisappear:(BOOL)animated {
	[super viewWillDisappear:animated];
	[self.previewFeed stop];
	[self.previewView stop];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
	[super setPreferenceValue:value specifier:specifier];
	[[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
	[self refreshPreviewWithKey:[specifier propertyForKey:@"key"] value:value];
}

- (void)tickCell:(UITableViewCell *)cell atIndexPath:(NSIndexPath *)indexPath {
	id choice = [[self specifierAtIndexPath:indexPath] propertyForKey:@"choice"];
	if (!choice) return;
	BOOL on = [choice isEqual:DateLyricsShownChoice([self choiceKey])];
	cell.accessoryType = on ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
	UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
	cell.tintColor = self.view.tintColor;
	DateLyricsTintRowSymbol(cell, [self specifierAtIndexPath:indexPath]);
	[self tickCell:cell atIndexPath:indexPath];
	return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
	id choice = [[self specifierAtIndexPath:indexPath] propertyForKey:@"choice"];
	if (!choice) {
		[super tableView:tableView didSelectRowAtIndexPath:indexPath];
		return;
	}
	[tableView deselectRowAtIndexPath:indexPath animated:YES];
	DateLyricsSaveChoice([self choiceKey], choice);
	[[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
	for (UITableViewCell *cell in tableView.visibleCells) [self tickCell:cell atIndexPath:[tableView indexPathForCell:cell]];
	[self refreshPreviewWithKey:nil value:nil];
}

@end

@implementation DateLyricsFontListController

- (NSString *)choiceKey { return @"CustomFontName"; }

/// a font at about the size of the other rows. some are drawn much smaller or taller than others.
- (UIFont *)fontForRow:(NSString *)name {
	UIFont *system = [UIFont preferredFontForTextStyle:UIFontTextStyleBody], *font = name.length ? [UIFont fontWithName:name size:system.pointSize] : nil;
	// a font of pictures would make its own name unreadable.
	if (!font || (font.fontDescriptor.symbolicTraits & UIFontDescriptorClassMask) == UIFontDescriptorClassSymbolic) return system;
	CGFloat size = font.capHeight > 0.0 ? MIN(1.35, MAX(0.85, system.capHeight / font.capHeight)) : 1.0;
	return [font fontWithSize:font.pointSize * MIN(size, system.lineHeight * 1.5 / font.lineHeight)];
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
	if ([PSListController instancesRespondToSelector:_cmd]) [super tableView:tableView willDisplayCell:cell forRowAtIndexPath:indexPath];
	NSString *name = [[self specifierAtIndexPath:indexPath] propertyForKey:@"choice"];
	if (name) cell.textLabel.font = [self fontForRow:name];
}

- (NSArray *)specifiers {
	if (!_specifiers) {
		NSMutableArray *specs = [[self loadSpecifiersFromPlistName:@"Font" target:self] mutableCopy];
		DateLyricsAddRowSymbols(specs);
		[specs addObject:[PSSpecifier emptyGroupSpecifier]];
		[specs addObjectsFromArray:[self choiceSpecifiers]];
		_specifiers = specs;
	}
	return _specifiers;
}

@end

/// one break style, playing over and over at the end of its row.
@interface DateLyricsBreakPictureView : UIView
@property (nonatomic) NSInteger style;
@end

@implementation DateLyricsBreakPictureView

- (void)layoutSubviews {
	[super layoutSubviews];
	CALayer *picture = self.layer.sublayers.firstObject;
	if (!self.window) return;
	if (!picture) {
		picture = [CALayer layer];
		[self.layer addSublayer:picture];
	}
	DateLyricsBreakBuild(picture, self.style, 19.0, [UIColor.labelColor resolvedColorWithTraitCollection:self.traitCollection], 9.0);
	DateLyricsBreakPlace(picture, CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds)), CGRectGetWidth(self.bounds));
	DateLyricsBreakPlay(picture, CACurrentMediaTime(), 1.0, UIAccessibilityIsReduceMotionEnabled(), YES);
}

- (void)didMoveToWindow {
	[super didMoveToWindow];
	[self setNeedsLayout];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
	[super traitCollectionDidChange:previousTraitCollection];
	[self setNeedsLayout];
}

@end

@implementation DateLyricsBreakStyleListController

- (NSString *)choiceKey { return @"BreakStyle"; }

- (NSArray *)specifiers {
	if (!_specifiers) {
		PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
		[group setProperty:@"When nobody sings for more than 7 seconds, this fills up until the next line starts. Always-On shows it as a still picture. Songs that do not say when a line ends keep showing the last line." forKey:@"footerText"];
		_specifiers = [[@[group] arrayByAddingObjectsFromArray:[self choiceSpecifiers]] mutableCopy];
	}
	return _specifiers;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
	UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
	DateLyricsBreakPictureView *picture = [cell.contentView viewWithTag:'pict'];
	if (!picture) {
		// a fixed place, so that it does not jump when the tick appears.
		picture = [DateLyricsBreakPictureView new];
		picture.tag = 'pict';
		picture.userInteractionEnabled = NO;
		picture.translatesAutoresizingMaskIntoConstraints = NO;
		[cell.contentView addSubview:picture];
		[NSLayoutConstraint activateConstraints:@[
			[picture.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-52.0],
			[picture.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
			[picture.widthAnchor constraintEqualToConstant:114.0],
			[picture.heightAnchor constraintEqualToConstant:28.0]
		]];
	}
	NSInteger style = [[[self specifierAtIndexPath:indexPath] propertyForKey:@"choice"] integerValue];
	picture.hidden = style == kDateLyricsNoBreaks;
	picture.style = style;
	[picture setNeedsLayout];
	return cell;
}

@end

@implementation DateLyricsAdlibStyleListController

- (NSString *)choiceKey { return @"AdlibStyle"; }

- (NSArray *)specifiers {
	if (!_specifiers) {
		PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
		[group setProperty:@"Secondary Line shows ad-libs small under the main line, as Apple Music does. Songs that do not say when they are sung keep them in the line." forKey:@"footerText"];
		_specifiers = [[@[group] arrayByAddingObjectsFromArray:[self choiceSpecifiers]] mutableCopy];
	}
	return _specifiers;
}

@end

// lyricbridge has the same page. change both.
// the switch is the first section and the services are the second. without the switch there is only the first.
static const NSInteger kDateLyricsServiceSection = 1;
static const NSUInteger kDateLyricsFirstService = 3; // after two groups and the switch

@implementation DateLyricsOnlineLyricsController

- (NSArray *)specifiers {
    if (!_specifiers) {
        BOOL enabled = [DateLyricsCurrentPrefs()[@"MusixmatchEnabled"] boolValue];
        _specifiers = [[self rowsWhenEnabled:enabled] mutableCopy];
    }
    return _specifiers;
}

- (NSArray<PSSpecifier *> *)rowsWhenEnabled:(BOOL)enabled {
    NSMutableArray *specs = [[self loadSpecifiersFromPlistName:@"Services" target:self] mutableCopy];
    DateLyricsAddRowSymbols(specs);
    if (!enabled) return [specs subarrayWithRange:NSMakeRange(0, kDateLyricsFirstService - 1)];
    id saved = (__bridge_transfer id)CFPreferencesCopyAppValue(CFSTR("LyricsProviderOrder"), CFSTR("com.shalamand3r.datelyrics"));
    self.providerKeys = [DateLyricsSanitizedProviderOrder(saved) mutableCopy];
    NSUInteger index = kDateLyricsFirstService;
    for (NSString *key in self.providerKeys) {
        PSSpecifier *specifier = [PSSpecifier preferenceSpecifierNamed:DateLyricsProviderDefinition(key)[@"name"]
            target:self set:NULL get:NULL detail:Nil cell:PSTitleValueCell edit:Nil];
        specifier.identifier = key;
        [specs insertObject:specifier atIndex:index++];
    }
    return specs;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Online Lyrics";
    UIColor *pink = DateLyricsPink();
    [UISwitch appearanceWhenContainedInInstancesOfClasses:@[[self class]]].onTintColor = pink;
    self.view.tintColor = pink;
    self.table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.table setEditing:YES animated:NO];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if ([key isEqual:@"MusixmatchUserToken"] && [value isKindOfClass:NSString.class]) {
        value = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    }
    [super setPreferenceValue:value specifier:specifier];
    if ([key isEqual:@"MusixmatchEnabled"]) [self showServices:[value boolValue] after:specifier];
}

/// everything below the switch only counts while it is on.
- (void)showServices:(BOOL)shown after:(PSSpecifier *)specifier {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [self.view endEditing:YES];
    NSUInteger above = kDateLyricsFirstService - 1, count = self.specifiers.count;
    if (shown == (count > above)) return;
    if (shown) {
        NSArray *rows = [self rowsWhenEnabled:YES];
        [self insertContiguousSpecifiers:[rows subarrayWithRange:NSMakeRange(above, rows.count - above)] afterSpecifier:specifier animated:YES];
    } else {
        [self removeContiguousSpecifiers:[self.specifiers subarrayWithRange:NSMakeRange(above, count - above)] animated:YES];
    }
}

/// only the services are in edit mode, for their handles. it would hide the switch.
- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == kDateLyricsServiceSection;
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    return UITableViewCellEditingStyleNone;
}

- (BOOL)tableView:(UITableView *)tableView shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)indexPath {
    return NO;
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == kDateLyricsServiceSection;
}

- (NSIndexPath *)tableView:(UITableView *)tableView targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)sourceIndexPath toProposedIndexPath:(NSIndexPath *)proposedDestinationIndexPath {
    return proposedDestinationIndexPath.section == kDateLyricsServiceSection ? proposedDestinationIndexPath
        : [NSIndexPath indexPathForRow:proposedDestinationIndexPath.section < kDateLyricsServiceSection ? 0 : self.providerKeys.count - 1 inSection:kDateLyricsServiceSection];
}

- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)sourceIndexPath toIndexPath:(NSIndexPath *)destinationIndexPath {
    if (sourceIndexPath.section != kDateLyricsServiceSection || destinationIndexPath.section != kDateLyricsServiceSection) return;
    if (sourceIndexPath.row == destinationIndexPath.row) return;

    NSString *movedKey = self.providerKeys[sourceIndexPath.row];
    [self.providerKeys removeObjectAtIndex:sourceIndexPath.row];
    [self.providerKeys insertObject:movedKey atIndex:destinationIndexPath.row];

    // keep preferences' specifier order in step with the table's row move.
    NSMutableArray *specs = self.specifiers;
    PSSpecifier *movedSpecifier = specs[sourceIndexPath.row + kDateLyricsFirstService];
    [specs removeObjectAtIndex:sourceIndexPath.row + kDateLyricsFirstService];
    [specs insertObject:movedSpecifier atIndex:destinationIndexPath.row + kDateLyricsFirstService];

    CFPreferencesSetAppValue(CFSTR("LyricsProviderOrder"), (__bridge CFArrayRef)self.providerKeys, CFSTR("com.shalamand3r.datelyrics"));
    CFPreferencesAppSynchronize(CFSTR("com.shalamand3r.datelyrics"));

    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), (CFStringRef)@"com.shalamand3r.datelyrics/ReloadPrefs", NULL, NULL, YES);

    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    // taller at the largest text sizes, where name and description need more than 60 points.
    if (indexPath.section == kDateLyricsServiceSection)
        return MAX(60.0, [[UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline] scaledValueForValue:60.0]);
    return [super tableView:tableView heightForRowAtIndexPath:indexPath];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == kDateLyricsServiceSection) {
        static NSString *cellId = @"DateLyricsProviderReorderCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
        if (!cell) {
            cell = [[PSTableCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId specifier:[self specifierAtIndexPath:indexPath]];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        ((PSTableCell *)cell).specifier = [self specifierAtIndexPath:indexPath];

        NSString *key = self.providerKeys[indexPath.row];
        NSDictionary *definition = DateLyricsProviderDefinition(key);
        cell.textLabel.text = definition[@"name"];
        cell.detailTextLabel.text = definition[@"detail"];
        cell.imageView.image = [UIImage systemImageNamed:definition[@"symbol"]];

        cell.imageView.tintColor = DateLyricsPink();
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.showsReorderControl = YES;

        return cell;
    }

    UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
    cell.showsReorderControl = NO;
    cell.tintColor = self.view.tintColor;
    DateLyricsTintRowSymbol(cell, [self specifierAtIndexPath:indexPath]);
    if ([cell isKindOfClass:PSControlTableCell.class]) {
        UIControl *control = ((PSControlTableCell *)cell).control;
        control.tintColor = self.view.tintColor;
        if ([control isKindOfClass:UISlider.class]) ((UISlider *)control).minimumTrackTintColor = self.view.tintColor;
    }
    return cell;
}

@end
