#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSListItemsController.h>
#import <Preferences/PSViewController.h>

@interface DateLyricsRootListController : PSListController
@end

@interface DateLyricsChoiceListController : PSListController
@end

@interface DateLyricsFontListController : DateLyricsChoiceListController
@end

@interface DateLyricsBreakStyleListController : DateLyricsChoiceListController
@end

@interface DateLyricsAdlibStyleListController : DateLyricsChoiceListController
@end

@interface DateLyricsOnlineLyricsController : PSListController
@property (nonatomic, strong) NSMutableArray<NSString *> *providerKeys;
@end
