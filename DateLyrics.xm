@import Darwin;
@import Foundation;
@import QuartzCore;
@import StoreKit;
@import UIKit;
#import <dlfcn.h>
#import <objc/runtime.h>
#import <math.h>
#import <float.h>
#import <notify.h>
#import "DateLyricsStorage.h"
#import "DateLyricsPreferences.h"
#import "DateLyricsExternalTrack.h"
#import "DateLyricsJSON.h"
#import "DateLyricsProviderOrder.h"
#import "DateLyricsFetchSettings.h"
#import "DateLyricsBreakPicture.h"
#import "DateLyricsAdlibs.h"
#import "DateLyricsSungLine.h"
#import "DateLyricsScrub.h"
#import "DateLyricsMusic.h"
#import "SDK/CoreLyrics/CoreLyrics.h"
#import "SDK/CoreLyrics/LyricsText.h"

// native dim aod renders whole lyric lines, independent of the user's awake settings.
static BOOL gDateLyricsAlwaysOnDisplay = NO;
static BOOL gDateLyricsAODEnabled = YES;
static BOOL gDateLyricsAODSuppressed = NO;
static void DateLyricsRefreshDisplayState(BOOL fallbackAwake);
@interface SBBacklightPlatformProvider : NSObject
+ (BOOL)deviceSupportsAlwaysOn;
@end

@interface SBScreenSleepCoordinatorBacklightEnvironment : NSObject
- (instancetype)initWithCoordinator:(id)coordinator;
- (void)invalidateContentForReason:(id)reason;
- (NSDate *)presentationDate;
@end
static __weak SBScreenSleepCoordinatorBacklightEnvironment *gDateLyricsBacklightEnvironment;
@interface BLSAlwaysOnDateSpecifier : NSObject
- (instancetype)initWithDate:(NSDate *)date fidelity:(NSInteger)fidelity;
- (NSDate *)date;
@end
@interface CATransaction (DateLyricsPrivate)
+ (BOOL)addCommitHandler:(void (^)(void))handler forPhase:(int)phase;
@end

@interface ICURLResponse : NSObject
@property (nonatomic, readonly) NSData *bodyData;
@property (nonatomic, readonly) NSHTTPURLResponse *urlResponse;
@end

typedef void (^ICURLSessionCompletionHandler)(ICURLResponse *, NSError *);

@interface MSVLyricsLine : NSObject
@property (assign, nonatomic) NSTimeInterval startTime;
@property (assign, nonatomic) NSTimeInterval endTime;
@property (copy, nonatomic) NSAttributedString *lyricsText;
@end

@interface ICMusicKitRequestContext : NSObject
@end

@interface ICMusicKitURLRequest : NSObject
@property (nonatomic, copy, readonly) ICMusicKitRequestContext *requestContext;
- (instancetype)initWithURL:(NSURL *)arg1 requestContext:(ICMusicKitRequestContext *)arg2;
@end

@interface MRContentItemMetadata : NSObject
@property (assign, nonatomic) NSInteger iTunesStoreIdentifier;
@property (assign, nonatomic) BOOL lyricsAvailable;
@property (assign, nonatomic) NSInteger lyricsAdamID;
@end

@interface MRContentItem : NSObject
@property (nonatomic, copy) MRContentItemMetadata *metadata;
@end


@interface MSVLyricsTTMLParser : NSObject
- (instancetype)initWithTTMLData:(NSData *)data;
- (NSArray<MSVLyricsLine *> *)lyricLines;
- (id)parseWithError:(id*)arg1;
@end

@interface ICURLSession : NSObject
- (void)enqueueDataRequest:(id)arg1 withCompletionHandler:(ICURLSessionCompletionHandler)arg2;
- (void)cancelRequest:(id)request;
@end

@interface MRNowPlayingPlayerClient : NSObject
@property (nonatomic, readonly) MRContentItem *nowPlayingContentItem;
- (void)sendContentItemChanges:(NSArray<MRContentItem *> *)contentItems;
@end


@interface CSProminentSubtitleDateView : UIView
@end

@interface CSProminentEmptyElementView : UIView
@end

@interface _UIAnimatingLabel : UILabel
@end

@interface _UIAnimatingLabel (DateLyrics)
- (BOOL)_amlApplyCurrentLyric;
- (BOOL)_amlApplyMainLine;
@end

@interface LyricsTask : NSObject
@property (nonatomic, assign) NSUInteger selectionGeneration;
@property (nonatomic, strong) ICURLSession *session;
@property (nonatomic, strong) ICMusicKitURLRequest *request;
@property (nonatomic, assign) NSInteger iTunesStoreID;
@property (nonatomic, assign) NSInteger lyricsAdamID;
@property (nonatomic, assign) NSInteger retryCount;
@property (nonatomic, strong) NSURL *lyricURL;
@property (nonatomic, strong) NSString *lyricsFilePath;
@property (nonatomic, copy) NSString *fallbackTitle;
@property (nonatomic, copy) NSString *fallbackArtist;
@property (nonatomic, copy) NSString *fallbackAlbum;
@property (nonatomic, assign) NSTimeInterval fallbackDuration;

@property (nonatomic, assign) NSUInteger cacheGeneration;
@end

typedef NS_ENUM(NSInteger, DateLyricsSyncTier) {
    DateLyricsSyncTierNone = 0,
    DateLyricsSyncTierLine = 1,
    DateLyricsSyncTierWord = 2,
};

@interface DateLyricsMusixmatchTask : NSObject
@property (nonatomic) NSInteger storeID;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic) NSTimeInterval duration;
@property (nonatomic) DateLyricsSyncTier appleTier;
@property (nonatomic) NSUInteger cacheGeneration;
@property (nonatomic) NSUInteger musixmatchGeneration;
@property (nonatomic, copy) NSString *taskID;
@property (nonatomic) BOOL hasShownLoading;
@property (nonatomic) NSInteger currentProviderIndex;
@property (nonatomic) NSInteger totalProviders;
@property (nonatomic) BOOL hasUsableLines;
@property (nonatomic) BOOL hasWordTiming;
@end

extern BOOL gDateLyricsShowAdlibs;
extern BOOL gDateLyricsBreakDots;
extern NSInteger gDateLyricsBreakStyle;
static const BOOL gDateLyricsWordHighlighting = YES; // always on. the code shared with corelyrics still asks
static BOOL gDateLyricsSplitLongLines = NO;
static BOOL gDateLyricsAdlibLines = NO; // ad-libs are not in their line, but on one of their own

@interface DateLyricsTimedWord : NSObject
@property (nonatomic, assign) NSTimeInterval begin;
@property (nonatomic, assign) NSTimeInterval end;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *separatorBefore;
@property (nonatomic, assign, getter=isBackground) BOOL background;
@property (nonatomic, assign) NSRange characterRange;
@end

@interface DateLyricsTimedLine : NSObject
@property (nonatomic, assign) NSTimeInterval begin;
@property (nonatomic, assign) NSTimeInterval end;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) NSArray<DateLyricsTimedWord *> *words;
@property (nonatomic, assign) BOOL canonicalMapped;
@property (nonatomic, assign) BOOL isBreak; // nobody sings: a picture instead of words
@property (nonatomic, assign) BOOL isAdlib; // an ad-lib with a line of its own
@property (nonatomic, assign) BOOL whole; // ad-libs were already dealt with, see datelyricsaddadliblines
// memoised adlib-filtered form of this line. see datelyricsgetfilteredline.
@property (nonatomic, strong) DateLyricsTimedLine *amlCachedFiltered;
@property (nonatomic, assign) BOOL amlCachedFilteredReturnsOriginal;
@property (nonatomic, assign) BOOL amlCachedFilteredValid;
@property (nonatomic, assign) BOOL amlCachedFilteredAdlibs;
@property (nonatomic, assign) BOOL characterRangesValid;
// immutable after range assignment: 0 unknown, 1 safe, 2 complex, 3 unsafe ranges.
@property (nonatomic, assign) NSUInteger amlResolverSuitability;
@property (nonatomic, copy) NSArray<NSDictionary *> *amlSungUnits; // see datelyricssungline.h
@property (nonatomic, strong) DateLyricsTimedLine *amlLeaving; // see datelyricslineleaving
@property (nonatomic, assign) NSTimeInterval amlLeavingAt;
@end

@implementation LyricsTask
@end

@implementation DateLyricsMusixmatchTask
@end

@implementation DateLyricsTimedWord
@end

@implementation DateLyricsTimedLine
@end

static NSString *GetLyricsRootPath(void);
static BOOL DateLyricsIsSpringBoardHost(void);
static BOOL DateLyricsIsMusicHost(void);
static void DateLyricsAssignCharacterRanges(DateLyricsTimedLine *line) {
    if (!line) return;
    line.amlResolverSuitability = 0;
    if (line.words.count == 0) return;

    NSUInteger cursor = 0;
    NSUInteger lineLength = line.text.length;
    NSMutableString *reconstructed = [NSMutableString string];

    for (DateLyricsTimedWord *word in line.words) {
        NSString *separator = word.separatorBefore ?: @"";
        NSString *wordText = word.text ?: @"";

        [reconstructed appendString:separator];
        [reconstructed appendString:wordText];

        if (separator.length > NSUIntegerMax - cursor) {
            word.characterRange = NSMakeRange(NSNotFound, 0);
            continue;
        }

        cursor += separator.length;

        if (cursor <= lineLength && wordText.length <= lineLength - cursor) {
            word.characterRange = NSMakeRange(cursor, wordText.length);
        } else {
            word.characterRange = NSMakeRange(NSNotFound, 0);
        }

        if (wordText.length <= NSUIntegerMax - cursor) {
            cursor += wordText.length;
        }
    }

    if ([reconstructed isEqualToString:line.text ?: @""]) {
        line.characterRangesValid = YES;
    } else {
        line.characterRangesValid = NO;
    }
}

@interface DateLyricsScore : NSObject
@property (nonatomic, assign) NSInteger trackId;
@property (nonatomic, assign) BOOL hasWordTiming;
@property (nonatomic, copy) NSString *source;
@property (nonatomic, copy) NSString *revision;
@property (nonatomic, assign) NSTimeInterval duration;

@property (nonatomic, strong) NSArray<DateLyricsTimedLine *> *lines;
@property (nonatomic, strong) NSArray<DateLyricsTimedLine *> *writtenLines; // as in the file, without breaks
@property (nonatomic, strong) NSArray<DateLyricsTimedLine *> *smallLines; // ad-libs under a line, see datelyricsadlibs.h
@property (nonatomic, assign) NSInteger adlibs; // the setting the lines were worked out for
- (instancetype)initWithJSONData:(NSData *)data;
@end
static DateLyricsTimedLine *DateLyricsGetFilteredLine(DateLyricsTimedLine *line);

static BOOL DateLyricsIsUnsynchronizedLyricsID(NSInteger lyricsAdamID);


static BOOL DateLyricsSerializedLinesHaveTiming(NSArray *rawLines) {
    if (![rawLines isKindOfClass:NSArray.class] || rawLines.count == 0) return NO;

    BOOL hasTiming = NO;
    for (id rawLine in rawLines) {
        if (![rawLine isKindOfClass:NSDictionary.class]) return NO;
        NSDictionary *line = (NSDictionary *)rawLine;
        NSNumber *begin = line[@"begin"];
        NSNumber *end = line[@"end"];
        if (![begin isKindOfClass:NSNumber.class] || ![end isKindOfClass:NSNumber.class] ||
            !isfinite(begin.doubleValue) || !isfinite(end.doubleValue)) {
            return NO;
        }
        if (end.doubleValue > begin.doubleValue || begin.doubleValue > 0.001) hasTiming = YES;
        // line-synced ttml may expose only a start time; a non-zero start still
        // establishes an actual timeline.  the all-zero transcript score does
        // not pass this check.

        NSArray *rawWords = line[@"words"];
        if (rawWords && ![rawWords isKindOfClass:NSArray.class]) return NO;
        for (id rawWord in rawWords) {
            if (![rawWord isKindOfClass:NSDictionary.class]) return NO;
            NSNumber *wordBegin = rawWord[@"b"];
            NSNumber *wordEnd = rawWord[@"e"];
            if (![wordBegin isKindOfClass:NSNumber.class] || ![wordEnd isKindOfClass:NSNumber.class] ||
                !isfinite(wordBegin.doubleValue) || !isfinite(wordEnd.doubleValue)) {
                return NO;
            }
            if (wordEnd.doubleValue > wordBegin.doubleValue) hasTiming = YES;
        }
    }
    return hasTiming;
}

// lines stay in the order they are shown in. a new one goes before or behind those that begin with it.
static void DateLyricsInsertLine(NSMutableArray<DateLyricsTimedLine *> *lines, DateLyricsTimedLine *line, BOOL behind) {
    NSUInteger at = [lines indexOfObjectPassingTest:^BOOL(DateLyricsTimedLine *other, __unused NSUInteger index, __unused BOOL *stop) {
        DateLyricsTimedLine *shown = other.isBreak ? other : DateLyricsGetFilteredLine(other);
        return shown && (behind ? shown.begin > line.begin : shown.begin >= line.begin);
    }];
    [lines insertObject:line atIndex:at == NSNotFound ? lines.count : at];
}

// a break is a line of its own with a dot for each word, so it is lit, animated and drawn on
// always-on like any other line. hidden ad-libs do not count as singing.
static NSArray<DateLyricsTimedLine *> *DateLyricsAddBreaks(NSArray<DateLyricsTimedLine *> *lines) {
    NSMutableArray<DateLyricsTimedLine *> *all = [NSMutableArray arrayWithCapacity:lines.count];
    NSMutableArray<DateLyricsTimedLine *> *sung = [NSMutableArray arrayWithCapacity:lines.count];
    for (DateLyricsTimedLine *line in lines) {
        if (line.isBreak) continue;
        [all addObject:line];
        DateLyricsTimedLine *shown = DateLyricsGetFilteredLine(line);
        if (shown.text.length) [sung addObject:shown];
    }
    // without its ad-lib a line can start after the one that follows it.
    [sung sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(DateLyricsTimedLine *x, DateLyricsTimedLine *y) {
        return x.begin < y.begin ? NSOrderedAscending : x.begin > y.begin ? NSOrderedDescending : NSOrderedSame;
    }];
    double sungUntil = 0.0;
    for (DateLyricsTimedLine *line in sung) {
        if (!isfinite(sungUntil)) sungUntil = line.begin;
        if (line.begin - sungUntil > DateLyricsBreakLength) {
            DateLyricsTimedLine *pause = [DateLyricsTimedLine new];
            pause.isBreak = YES;
            pause.begin = sungUntil;
            pause.end = line.begin;
            pause.text = DateLyricsBreakText(DateLyricsBreakDots);
            NSMutableArray<DateLyricsTimedWord *> *dots = [NSMutableArray array];
            for (NSUInteger i = 0; i < DateLyricsBreakDots; i++) {
                DateLyricsTimedWord *dot = [DateLyricsTimedWord new];
                dot.begin = DateLyricsBreakDotTime(pause.begin, pause.end, i);
                dot.end = DateLyricsBreakDotTime(pause.begin, pause.end, i + 1);
                dot.text = [pause.text substringWithRange:NSMakeRange(i * 2, 1)];
                dot.separatorBefore = i ? @" " : @"";
                [dots addObject:dot];
            }
            pause.words = dots;
            DateLyricsAssignCharacterRanges(pause);
            DateLyricsInsertLine(all, pause, NO);
        }
        double end = line.end;
        for (DateLyricsTimedWord *word in line.words) end = MAX(end, word.end);
        // a line without an end lasts until the next one, so there is no break after it.
        sungUntil = end > line.begin ? MAX(sungUntil, end) : INFINITY;
    }
    return [all copy];
}

// a datelyricsadlibstyle.
static NSInteger DateLyricsAdlibSetting(void) {
    return gDateLyricsShowAdlibs ? DateLyricsAdlibsInLine : gDateLyricsAdlibLines ? DateLyricsAdlibsSecondary : DateLyricsAdlibsOff;
}

static NSIndexSet *DateLyricsAdlibLetters(DateLyricsTimedLine *line, NSString **sourceOut);
static DateLyricsTimedLine *DateLyricsAdlibLine(NSDictionary *piece) {
    DateLyricsTimedLine *line = [DateLyricsTimedLine new];
    NSMutableArray<DateLyricsTimedWord *> *words = [NSMutableArray array];
    NSMutableString *text = [NSMutableString string];
    for (NSDictionary *entry in piece[@"words"]) {
        DateLyricsTimedWord *word = [DateLyricsTimedWord new];
        word.begin = [entry[@"begin"] doubleValue];
        word.end = [entry[@"end"] doubleValue];
        word.text = entry[@"text"];
        word.separatorBefore = entry[@"sep"];
        word.background = [entry[@"bg"] boolValue];
        [text appendFormat:@"%@%@", word.separatorBefore, word.text];
        [words addObject:word];
    }
    line.begin = [piece[@"begin"] doubleValue];
    line.end = [piece[@"end"] doubleValue];
    line.words = words;
    line.text = text;
    line.isAdlib = YES;
    line.whole = YES;
    DateLyricsAssignCharacterRanges(line);
    return line;
}

// without its ad-lib a line can start after the one that follows it, but they are played in this order.
static NSArray<DateLyricsTimedLine *> *DateLyricsLinesInOrder(NSArray<DateLyricsTimedLine *> *lines) {
    return [lines sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(DateLyricsTimedLine *x, DateLyricsTimedLine *y) {
        double a = (DateLyricsGetFilteredLine(x) ?: x).begin, b = (DateLyricsGetFilteredLine(y) ?: y).begin;
        return a < b ? NSOrderedAscending : a > b ? NSOrderedDescending : NSOrderedSame;
    }];
}

// an ad-lib that stays in its line is in brackets too. without word timing it is only text, which stays as written.
static DateLyricsTimedLine *DateLyricsInlineAdlibLine(DateLyricsTimedLine *line) {
    if (!line.words.count || line.isBreak) return line;
    NSMutableArray<NSDictionary *> *words = [NSMutableArray arrayWithCapacity:line.words.count];
    for (DateLyricsTimedWord *word in line.words)
        [words addObject:@{@"text": word.text ?: @"", @"sep": word.separatorBefore ?: @"", @"begin": @(word.begin), @"end": @(word.end), @"bg": @(word.isBackground)}];
    NSArray<NSDictionary *> *bare = DateLyricsBracketAdlibs(words, DateLyricsAdlibLetters(line, NULL));
    if (bare == words || !bare.count) return line;
    DateLyricsTimedLine *same = DateLyricsAdlibLine(@{@"words": bare, @"begin": @(line.begin), @"end": @(line.end)});
    same.isAdlib = NO;
    return same;
}

// takes ad-libs out of their lines when they have one of their own. the rules are in datelyricsadlibs.h.
static NSArray<DateLyricsTimedLine *> *DateLyricsAddAdlibLines(NSArray<DateLyricsTimedLine *> *lines, NSArray<DateLyricsTimedLine *> **smallOut) {
    if (smallOut) *smallOut = nil;
    if (!gDateLyricsAdlibLines && !gDateLyricsShowAdlibs) return DateLyricsLinesInOrder(lines);
    if (!gDateLyricsAdlibLines) {
        NSMutableArray<DateLyricsTimedLine *> *shown = [NSMutableArray arrayWithCapacity:lines.count];
        for (DateLyricsTimedLine *line in lines) [shown addObject:DateLyricsInlineAdlibLine(line)];
        return [shown copy];
    }
    NSMutableArray<NSDictionary *> *written = [NSMutableArray arrayWithCapacity:lines.count];
    for (DateLyricsTimedLine *line in lines) {
        NSMutableArray<NSDictionary *> *words = [NSMutableArray arrayWithCapacity:line.words.count];
        for (DateLyricsTimedWord *word in line.words)
            [words addObject:@{@"text": word.text ?: @"", @"sep": word.separatorBefore ?: @"", @"begin": @(word.begin), @"end": @(word.end)}];
        [written addObject:@{@"begin": @(line.begin), @"end": @(line.end), @"words": words, @"hidden": DateLyricsAdlibLetters(line, NULL)}];
    }
    NSDictionary<NSString *, NSArray *> *places = DateLyricsPlaceAdlibs(written);
    NSMutableArray<DateLyricsTimedLine *> *all = [NSMutableArray arrayWithCapacity:lines.count];
    [lines enumerateObjectsUsingBlock:^(DateLyricsTimedLine *line, NSUInteger index, __unused BOOL *stop) {
        NSDictionary *change = places[@"lines"][index];
        if (change[@"gone"]) return;
        // without word timing nothing says when an ad-lib is sung, so it stays in its line.
        BOOL plain = !line.words.count && [written[index][@"hidden"] count];
        if (plain || change.count) {
            DateLyricsTimedLine *same = change[@"words"] ? DateLyricsAdlibLine(change) : [DateLyricsTimedLine new];
            same.begin = change[@"begin"] ? [change[@"begin"] doubleValue] : line.begin;
            same.end = change[@"end"] ? [change[@"end"] doubleValue] : line.end;
            if (!change[@"words"]) {
                same.text = line.text;
                same.words = line.words ?: @[];
                if (same.words.count) DateLyricsAssignCharacterRanges(same);
            }
            same.isAdlib = NO;
            same.whole = YES;
            line = same;
        }
        [all addObject:line];
    }];
    all = [DateLyricsLinesInOrder(all) mutableCopy];
    for (NSDictionary *piece in places[@"own"]) DateLyricsInsertLine(all, DateLyricsAdlibLine(piece), YES);
    NSMutableArray<DateLyricsTimedLine *> *small = [NSMutableArray array];
    for (NSDictionary *piece in places[@"small"]) [small addObject:DateLyricsAdlibLine(piece)];
    if (smallOut) *smallOut = small;
    return [all copy];
}

static void DateLyricsPlaceLines(DateLyricsScore *score) {
    NSArray<DateLyricsTimedLine *> *small = nil;
    score.adlibs = DateLyricsAdlibSetting();
    score.lines = DateLyricsAddBreaks(DateLyricsAddAdlibLines(score.writtenLines, &small));
    score.smallLines = small;
}

@implementation DateLyricsScore
- (instancetype)initWithJSONData:(NSData *)data {
    if ((self = [super init])) {
        if (data.length == 0 || data.length > 16 * 1024 * 1024) return nil;
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![json isKindOfClass:[NSDictionary class]] || ![json[@"kind"] isEqual:@"score"]) return nil;
        self.trackId = DateLyricsJSONTrackID(json[@"trackId"]);
        if (self.trackId <= 0) return nil;
        self.hasWordTiming = DateLyricsJSONNumber(json[@"hasWordTiming"]).boolValue;

        self.source = [json[@"source"] isKindOfClass:NSString.class] ? json[@"source"] : nil;
        self.duration = DateLyricsJSONNumber(json[@"duration"]).doubleValue;
        self.revision = [json[@"revision"] isKindOfClass:NSString.class] ? json[@"revision"] : nil;
        NSArray *rawLines = json[@"lines"];
        if (self.trackId <= 0 || !DateLyricsSerializedLinesHaveTiming(rawLines)) return nil;
        NSMutableArray *parsedLines = [NSMutableArray array];
        for (id rawLine in rawLines) {
            if (![rawLine isKindOfClass:NSDictionary.class]) continue;
            NSDictionary *lineDict = (NSDictionary *)rawLine;
            DateLyricsTimedLine *line = [DateLyricsTimedLine new];
            line.begin = [lineDict[@"begin"] doubleValue];
            line.end = [lineDict[@"end"] doubleValue];
            line.text = [lineDict[@"text"] isKindOfClass:NSString.class] ? lineDict[@"text"] : @"";
            NSMutableArray *parsedWords = [NSMutableArray array];
            id wordsValue = lineDict[@"words"];
            NSArray *rawWords = [wordsValue isKindOfClass:NSArray.class] ? wordsValue : @[];
            for (id rawWord in rawWords) {
                if (![rawWord isKindOfClass:NSDictionary.class]) continue;
                NSDictionary *wordDict = (NSDictionary *)rawWord;
                DateLyricsTimedWord *word = [DateLyricsTimedWord new];
                word.begin = [wordDict[@"b"] doubleValue];
                word.end = [wordDict[@"e"] doubleValue];
                word.text = [wordDict[@"t"] isKindOfClass:NSString.class] ? wordDict[@"t"] : @"";
                word.separatorBefore = [wordDict[@"s"] isKindOfClass:NSString.class] ? wordDict[@"s"] : @"";
                word.background = DateLyricsJSONNumber(wordDict[@"bg"]).boolValue;
                [parsedWords addObject:word];
            }
            line.words = parsedWords;
            DateLyricsAssignCharacterRanges(line);
            [parsedLines addObject:line];
        }
        // older score files predate the explicit haswordtiming flag. infer it
        // from the serialized words so switching from a line-synced track can
        // never leave a cached syllable score rendered as permanently dim.
        if (!self.hasWordTiming) {
            for (DateLyricsTimedLine *line in parsedLines) {
                for (DateLyricsTimedWord *word in line.words) {
                    if (word.end > word.begin) {
                        self.hasWordTiming = YES;
                        break;
                    }
                }
                if (self.hasWordTiming) break;
            }
        }
        self.writtenLines = [parsedLines copy];
        DateLyricsPlaceLines(self);
    }
    return self;
}
@end

// hiding or showing ad-libs moves the breaks.
static BOOL DateLyricsUpdateBreaks(DateLyricsScore *score) {
    if (!score || score.adlibs == DateLyricsAdlibSetting()) return NO;
    DateLyricsPlaceLines(score);
    return YES;
}

@interface DateLyricsWordResolverState : NSObject
@property (nonatomic, weak) DateLyricsTimedLine *line;
@property (nonatomic, assign) NSInteger trackID;
@property (nonatomic, assign) BOOL showAdlibs;

@property (nonatomic, assign) NSTimeInterval lastElapsed;
@property (nonatomic, assign) NSUInteger nextStartIndex;

@property (nonatomic, strong) NSMutableArray<NSDictionary *> *completedRanges;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *progressSegments;
@property (nonatomic, assign) NSRange activeRange;
@property (nonatomic, assign) NSRange progressiveRange;
@property (nonatomic, assign) NSTimeInterval progressiveBegin;
@property (nonatomic, assign) NSTimeInterval progressiveEnd;
@property (nonatomic, assign) NSUInteger foregroundProgressStart;
@property (nonatomic, assign) NSUInteger foregroundProgressEnd;
@property (nonatomic, copy) NSDictionary *sweep;
@end

@implementation DateLyricsWordResolverState
@end

static DateLyricsWordResolverState *gDateLyricsWordResolverState = nil;
static DateLyricsWordResolverState *gDateLyricsSmallResolverState = nil;

// where the words of a line are, from the start if it was another line until now.
static DateLyricsWordResolverState *DateLyricsResolverStateFor(DateLyricsWordResolverState *state, DateLyricsTimedLine *line, NSInteger trackID) {
    if (state && state.line == line && state.trackID == trackID && state.showAdlibs == gDateLyricsShowAdlibs) return state;
    if (!state) state = [DateLyricsWordResolverState new];
    state.line = line;
    state.trackID = trackID;
    state.showAdlibs = gDateLyricsShowAdlibs;
    state.lastElapsed = -1.0;
    state.nextStartIndex = 0;
    state.completedRanges = [NSMutableArray array];
    state.progressSegments = [NSMutableArray array];
    state.activeRange = NSMakeRange(NSNotFound, 0);
    state.progressiveRange = NSMakeRange(NSNotFound, 0);
    state.foregroundProgressStart = NSNotFound;
    state.foregroundProgressEnd = 0;
    state.sweep = nil;
    return state;
}


static BOOL DateLyricsIsLineSuitableForOptimizedResolver(DateLyricsTimedLine *line) {
    if (!line) return NO;
    if (line.amlResolverSuitability != 0) {
        return line.amlResolverSuitability == 1;
    }
    if (!line.characterRangesValid) {
        line.amlResolverSuitability = 3;
        return NO;
    }
    NSTimeInterval lastBegin = -1.0;
    NSTimeInterval lastEnd = -1.0;
    for (DateLyricsTimedWord *word in line.words) {
        if (word.characterRange.location == NSNotFound || word.isBackground || word.begin < lastBegin || word.end < word.begin || word.begin < lastEnd - 0.05 || word.end < lastEnd) {
            line.amlResolverSuitability = 2;
            return NO;
        }
        lastBegin = word.begin;
        lastEnd = MAX(lastEnd, word.end);
    }
    line.amlResolverSuitability = 1;
    return YES;
}

// only a voice that is sung in order can be lit by a moving edge.
static NSArray<NSDictionary *> *DateLyricsSungUnitsForLine(DateLyricsTimedLine *line) {
    if (!DateLyricsIsLineSuitableForOptimizedResolver(line) && !line.characterRangesValid) return nil;
    if (!line.amlSungUnits) {
        NSMutableArray *parts = [NSMutableArray array];
        for (DateLyricsTimedWord *word in line.words) {
            if (word.characterRange.location == NSNotFound) { parts = nil; break; }
            [parts addObject:@{@"loc": @(word.characterRange.location), @"len": @(word.characterRange.length), @"begin": @(word.begin), @"end": @(word.end), @"bg": @(word.isBackground)}];
        }
        NSArray *voices = DateLyricsSungVoices(parts);
        line.amlSungUnits = (voices ? DateLyricsSungUnits(line.text, voices) : nil) ?: @[];
    }
    return line.amlSungUnits.count ? line.amlSungUnits : nil;
}

// the line with its last words lit in time, when it leaves before they are sung.
static DateLyricsTimedLine *DateLyricsLineLeaving(DateLyricsTimedLine *line, NSTimeInterval leave) {
    NSTimeInterval end = -1.0;
    for (DateLyricsTimedWord *word in line.words) end = MAX(end, word.end);
    if (line.isBreak || !DateLyricsSungHurries(line.begin, end, leave)) return line;
    if (line.amlLeaving && line.amlLeavingAt == leave) return line.amlLeaving;
    DateLyricsTimedLine *leaving = [DateLyricsTimedLine new];
    NSMutableArray<DateLyricsTimedWord *> *words = [NSMutableArray array];
    for (DateLyricsTimedWord *word in line.words) {
        DateLyricsTimedWord *hurried = [DateLyricsTimedWord new];
        hurried.begin = DateLyricsSungHurry(word.begin, line.begin, end, leave);
        hurried.end = DateLyricsSungHurry(word.end, line.begin, end, leave);
        hurried.text = word.text; hurried.separatorBefore = word.separatorBefore;
        hurried.background = word.isBackground; hurried.characterRange = word.characterRange;
        [words addObject:hurried];
    }
    leaving.begin = line.begin; leaving.end = line.end; leaving.text = line.text; leaving.words = words;
    leaving.canonicalMapped = line.canonicalMapped; leaving.isAdlib = line.isAdlib; leaving.whole = line.whole;
    leaving.characterRangesValid = line.characterRangesValid;
    leaving.amlSungUnits = DateLyricsSungUnitsLeaving(DateLyricsSungUnitsForLine(line), line.begin, end, leave) ?: @[];
    leaving.amlResolverSuitability = line.amlResolverSuitability;
    line.amlLeaving = leaving; line.amlLeavingAt = leave;
    return leaving;
}

// the smooth highlight runs slightly ahead of the song, as in apple music.
static double DateLyricsSungLead(DateLyricsTimedLine *line) {
    return !line.isBreak && DateLyricsSungUnitsForLine(line) ? kDateLyricsSungHeadstart : 0.0;
}

static DateLyricsTimedLine *DateLyricsGetFilteredLine(DateLyricsTimedLine *line);
static NSDictionary *DateLyricsMakePayload(NSString *text, NSRange activeRange);
static NSDictionary *DateLyricsMakePayloadWithBackgroundRange(NSString *text, NSRange activeRange, NSRange backgroundRange);
static void DateLyricsSetRangeFields(NSMutableDictionary *payload, NSString *prefix, NSRange range);
static void DateLyricsApplyCurrentLineToAllCoverSheets(void);
static NSSet<_UIAnimatingLabel *> *DateLyricsAttachedDateLabels(void);
static void DateLyricsUpdateSmallLine(_UIAnimatingLabel *label);
static void DateLyricsStopMarquee(_UIAnimatingLabel *label);
static UIView *DateLyricsDetachMarquee(_UIAnimatingLabel *label);
static BOOL DateLyricsStartMarquee(_UIAnimatingLabel *label, CGFloat overflow, NSDictionary *payload);
static void DateLyricsRefreshMarqueeContent(_UIAnimatingLabel *label);

// mixed scores can contain word-timed lines and line-timed fallbacks together.
// timing must be decided per line, not from the whole-score haswordtiming flag.
static BOOL DateLyricsLineHasWordTiming(DateLyricsTimedLine *line) {
    if (!line || line.words.count == 0) return NO;

    for (DateLyricsTimedWord *word in line.words) {
        if (word.text.length > 0 &&
            isfinite(word.begin) &&
            isfinite(word.end) &&
            word.end > word.begin) {
            return YES;
        }
    }

    return NO;
}

static NSDictionary *DateLyricsResolveWordPayloadFullScan(DateLyricsTimedLine *line, NSTimeInterval elapsedTime, NSTimeInterval *nextWordStartOut, BOOL *isLineFinishedOut) {
    NSRange activeRange = NSMakeRange(NSNotFound, 0);
    NSRange backgroundActiveRange = NSMakeRange(NSNotFound, 0);
    NSRange previousForegroundWordRange = NSMakeRange(NSNotFound, 0);
    NSRange previousBackgroundWordRange = NSMakeRange(NSNotFound, 0);
    NSTimeInterval previousForegroundWordEnd = -1.0;
    NSTimeInterval previousBackgroundWordEnd = -1.0;
    NSUInteger previousForegroundSegmentStart = NSNotFound;
    NSUInteger previousBackgroundSegmentStart = NSNotFound;
    NSTimeInterval nextForegroundWordStart = -1.0;
    NSTimeInterval nextBackgroundWordStart = -1.0;
    BOOL previousWordWasBackground = NO;
    BOOL hasPreviousWord = NO;
    NSTimeInterval activeForegroundWordBegin = -1.0;
    NSTimeInterval activeBackgroundWordBegin = -1.0;
    NSUInteger foregroundProgressStart = NSNotFound;
    NSUInteger foregroundProgressEnd = 0;
    NSUInteger completedStart = NSNotFound;
    NSUInteger completedEnd = 0;
    NSRange progressiveRange = NSMakeRange(NSNotFound, 0);
    NSTimeInterval progressiveBegin = -1.0;
    NSTimeInterval progressiveEnd = -1.0;
    NSUInteger activeForegroundCount = 0;
    NSMutableArray<NSDictionary *> *progressSegments = [NSMutableArray array];
    NSMutableArray<NSDictionary *> *completedRanges = [NSMutableArray array];
    NSUInteger backgroundProgressStart = NSNotFound;
    NSUInteger backgroundProgressEnd = 0;
    NSUInteger wordCursor = 0;
    BOOL isLineFinished = YES;
    NSTimeInterval minWordBegin = -1.0;

    for (DateLyricsTimedWord *word in line.words) {
        if (word.end > elapsedTime) isLineFinished = NO;
        if (minWordBegin < 0 || word.begin < minWordBegin) minWordBegin = word.begin;

        wordCursor += word.separatorBefore.length;
        NSRange wordRange = NSMakeRange(wordCursor, word.text.length);
        NSUInteger segmentStart = wordRange.location;
        if (hasPreviousWord && previousWordWasBackground == word.isBackground) {
            segmentStart = word.isBackground ? previousBackgroundSegmentStart : previousForegroundSegmentStart;
        }
        BOOL isActive = elapsedTime >= word.begin && elapsedTime < word.end;
        if (word.end <= elapsedTime && word.text.length > 0) {
            [completedRanges addObject:@{@"loc": @(wordRange.location),
                                         @"len": @(wordRange.length),
                                         @"lane": word.isBackground ? @"background" : @"foreground"}];
        } else if (isActive && word.text.length > 0) {
            [progressSegments addObject:@{@"loc": @(wordRange.location),
                                           @"len": @(wordRange.length),
                                           @"begin": @(word.begin),
                                           @"end": @(word.end),
                                           @"lane": word.isBackground ? @"background" : @"foreground"}];
        }
        if (word.isBackground) {
            if (elapsedTime >= word.begin && backgroundProgressStart == NSNotFound) backgroundProgressStart = wordRange.location;
            if (elapsedTime >= word.begin) backgroundProgressEnd = MAX(backgroundProgressEnd, NSMaxRange(wordRange));
            if (isActive && (backgroundActiveRange.location == NSNotFound || word.begin >= activeBackgroundWordBegin)) {
                backgroundActiveRange = wordRange;
                activeBackgroundWordBegin = word.begin;
            }
            if (word.begin > elapsedTime && (nextBackgroundWordStart < 0 || word.begin < nextBackgroundWordStart)) nextBackgroundWordStart = word.begin;
            if (word.end <= elapsedTime && word.end >= previousBackgroundWordEnd) {
                previousBackgroundWordRange = wordRange;
                previousBackgroundWordEnd = word.end;
                previousBackgroundSegmentStart = segmentStart;
            }
        } else {
            if (isActive) activeForegroundCount++;
            if (word.end <= elapsedTime) {
                if (completedStart == NSNotFound) completedStart = wordRange.location;
                completedEnd = MAX(completedEnd, NSMaxRange(wordRange));
            }
            if (isActive && progressiveRange.location == NSNotFound) {
                progressiveRange = wordRange;
                progressiveBegin = word.begin;
                progressiveEnd = word.end;
            }
            if (elapsedTime >= word.begin && foregroundProgressStart == NSNotFound) foregroundProgressStart = wordRange.location;
            if (elapsedTime >= word.begin) foregroundProgressEnd = MAX(foregroundProgressEnd, NSMaxRange(wordRange));
            if (isActive && (activeRange.location == NSNotFound || word.begin >= activeForegroundWordBegin)) {
                activeRange = wordRange;
                activeForegroundWordBegin = word.begin;
            }
            if (word.begin > elapsedTime && (nextForegroundWordStart < 0 || word.begin < nextForegroundWordStart)) nextForegroundWordStart = word.begin;
            if (word.end <= elapsedTime && word.end >= previousForegroundWordEnd) {
                previousForegroundWordRange = wordRange;
                previousForegroundWordEnd = word.end;
                previousForegroundSegmentStart = segmentStart;
            }
        }
        hasPreviousWord = YES;
        previousWordWasBackground = word.isBackground;
        wordCursor += word.text.length;
    }

    if (activeRange.location == NSNotFound && previousForegroundWordRange.location != NSNotFound &&
        elapsedTime >= previousForegroundWordEnd &&
        (nextForegroundWordStart < 0 || elapsedTime < nextForegroundWordStart) && elapsedTime <= line.end) {
        activeRange = previousForegroundWordRange;
    }
    if (backgroundActiveRange.location == NSNotFound && previousBackgroundWordRange.location != NSNotFound &&
        elapsedTime >= previousBackgroundWordEnd &&
        (nextBackgroundWordStart < 0 || elapsedTime < nextBackgroundWordStart) && elapsedTime <= line.end) {
        backgroundActiveRange = previousBackgroundWordRange;
    }

    NSRange focusForegroundRange = activeRange;
    NSRange focusBackgroundRange = backgroundActiveRange;

    if (foregroundProgressStart != NSNotFound && foregroundProgressEnd > foregroundProgressStart) {
        activeRange = NSMakeRange(foregroundProgressStart, foregroundProgressEnd - foregroundProgressStart);
    }
    if (backgroundProgressStart != NSNotFound && backgroundProgressEnd > backgroundProgressStart) {
        backgroundActiveRange = NSMakeRange(backgroundProgressStart, backgroundProgressEnd - backgroundProgressStart);
    }

    NSTimeInterval nextWordStart = -1.0;
    if (nextForegroundWordStart > elapsedTime) nextWordStart = nextForegroundWordStart;
    if (nextBackgroundWordStart > elapsedTime) {
        if (nextWordStart < 0 || nextBackgroundWordStart < nextWordStart) nextWordStart = nextBackgroundWordStart;
    }
    if (nextWordStartOut) *nextWordStartOut = nextWordStart;
    if (isLineFinishedOut) *isLineFinishedOut = isLineFinished;

    BOOL isLineStarted = (minWordBegin < 0) || (elapsedTime >= minWordBegin);

    NSDictionary *baseWordPayload = DateLyricsMakePayloadWithBackgroundRange(line.text, activeRange, backgroundActiveRange);
    NSMutableDictionary *mutableWordPayload = [(baseWordPayload ?: @{}) mutableCopy];
    if (mutableWordPayload.count > 0) {
        if (activeForegroundCount != 1) progressiveRange = NSMakeRange(NSNotFound, 0);
        mutableWordPayload[@"progressSegments"] = [progressSegments copy];
        mutableWordPayload[@"completedRanges"] = [completedRanges copy];
        mutableWordPayload[@"units"] = DateLyricsSungUnitsForLine(line);
        if (!DateLyricsIsLineSuitableForOptimizedResolver(line)) {
            mutableWordPayload[@"sweeps"] = DateLyricsSungSweeps(mutableWordPayload[@"units"], elapsedTime);
            mutableWordPayload[@"sweep"] = [mutableWordPayload[@"sweeps"] firstObject];
        }
        mutableWordPayload[@"progressActive"] = @(progressSegments.count > 0);
        DateLyricsSetRangeFields(mutableWordPayload, @"focus", focusForegroundRange);
        DateLyricsSetRangeFields(mutableWordPayload, @"focusBg", focusBackgroundRange);
        if (completedStart != NSNotFound && completedEnd > completedStart) {
            mutableWordPayload[@"completedLoc"] = @(completedStart);
            mutableWordPayload[@"completedLen"] = @(completedEnd - completedStart);
        }
        if (progressiveRange.location != NSNotFound && progressiveRange.length > 0) {
            mutableWordPayload[@"progressLoc"] = @(progressiveRange.location);
            mutableWordPayload[@"progressLen"] = @(progressiveRange.length);
            mutableWordPayload[@"progressBegin"] = @(progressiveBegin);
            mutableWordPayload[@"progressEnd"] = @(progressiveEnd);
            mutableWordPayload[@"progressActive"] = @YES;
        }
        mutableWordPayload[@"timed"] = @YES;
        mutableWordPayload[@"wordTimed"] = @YES;
        mutableWordPayload[@"started"] = @(isLineStarted);
        mutableWordPayload[@"finished"] = @(isLineFinished);
        return [mutableWordPayload copy];
    }
    return nil;
}

// these lines are sung in order, so the latest word that has begun holds the focus,
// also through the silence after it. the full scan above does the same.
static void DateLyricsFocusStartedWord(DateLyricsWordResolverState *state, DateLyricsTimedWord *word) {
    state.activeRange = word.characterRange;
    if (word.text.length > 0) state.sweep = @{@"loc": @(word.characterRange.location), @"len": @(word.characterRange.length),
                                              @"begin": @(word.begin), @"end": @(word.end), @"lane": @"foreground"};
    if (state.foregroundProgressStart == NSNotFound) state.foregroundProgressStart = word.characterRange.location;
    state.foregroundProgressEnd = MAX(state.foregroundProgressEnd, NSMaxRange(word.characterRange));
}

static NSDictionary *DateLyricsResolveWordPayloadFastPath(DateLyricsWordResolverState *state, NSTimeInterval elapsedTime, NSTimeInterval *nextWordStartOut, BOOL *isLineFinishedOut) {
    DateLyricsTimedLine *line = state.line;
    if (elapsedTime < state.lastElapsed) {
        state.nextStartIndex = 0;
        [state.completedRanges removeAllObjects];
        [state.progressSegments removeAllObjects];
        state.activeRange = NSMakeRange(NSNotFound, 0);
        state.progressiveRange = NSMakeRange(NSNotFound, 0);
        state.foregroundProgressStart = NSNotFound;
        state.foregroundProgressEnd = 0;
        state.sweep = nil;
        // simple binary search for the first uncompleted word
        NSUInteger low = 0;
        NSUInteger high = line.words.count;
        while (low < high) {
            NSUInteger mid = low + (high - low) / 2;
            if (line.words[mid].end <= elapsedTime) {
                low = mid + 1;
            } else {
                high = mid;
            }
        }
        state.nextStartIndex = low;

        // re-add completed ranges for anything before nextstartindex
        for (NSUInteger i = 0; i < state.nextStartIndex; i++) {
            DateLyricsTimedWord *word = line.words[i];
            if (word.text.length > 0) {
                [state.completedRanges addObject:@{@"loc": @(word.characterRange.location),
                                                   @"len": @(word.characterRange.length),
                                                   @"lane": @"foreground"}];
            }
            DateLyricsFocusStartedWord(state, word);
        }
    }

    state.lastElapsed = elapsedTime;
    BOOL isLineFinished = YES;

    // we only care about words from nextstartindex onwards for progress
    [state.progressSegments removeAllObjects];
    state.progressiveRange = NSMakeRange(NSNotFound, 0);
    NSUInteger newNextStart = state.nextStartIndex;

    for (NSUInteger i = state.nextStartIndex; i < line.words.count; i++) {
        DateLyricsTimedWord *word = line.words[i];
        if (word.end > elapsedTime) isLineFinished = NO;

        BOOL isActive = elapsedTime >= word.begin && elapsedTime < word.end;
        if (word.end <= elapsedTime) {
            if (word.text.length > 0) {
                [state.completedRanges addObject:@{@"loc": @(word.characterRange.location),
                                                   @"len": @(word.characterRange.length),
                                                   @"lane": @"foreground"}];
            }
            newNextStart = i + 1;
        } else if (isActive && word.text.length > 0) {
            [state.progressSegments addObject:@{@"loc": @(word.characterRange.location),
                                                @"len": @(word.characterRange.length),
                                                @"begin": @(word.begin),
                                                @"end": @(word.end),
                                                @"lane": @"foreground"}];
        }

        if (isActive && state.progressiveRange.location == NSNotFound) {
            state.progressiveRange = word.characterRange;
            state.progressiveBegin = word.begin;
            state.progressiveEnd = word.end;
        }
        if (elapsedTime >= word.begin) DateLyricsFocusStartedWord(state, word);
    }

    state.nextStartIndex = newNextStart;

    NSTimeInterval nextWordStart = -1.0;
    for (NSUInteger i = state.nextStartIndex; i < line.words.count; i++) {
        if (line.words[i].begin > elapsedTime) {
            nextWordStart = line.words[i].begin;
            break;
        }
    }

    if (nextWordStartOut) *nextWordStartOut = nextWordStart;
    if (isLineFinishedOut) *isLineFinishedOut = isLineFinished;

    NSRange finalActiveRange = state.activeRange;
    if (state.foregroundProgressStart != NSNotFound && state.foregroundProgressEnd > state.foregroundProgressStart) {
        finalActiveRange = NSMakeRange(state.foregroundProgressStart, state.foregroundProgressEnd - state.foregroundProgressStart);
    }

    // look at the first word of the line, not the first one still to come: the
    // line must not count as "not started" again in the silence between two words.
    BOOL isLineStarted = line.words.count == 0 || elapsedTime >= line.words.firstObject.begin;

    NSDictionary *baseWordPayload = DateLyricsMakePayloadWithBackgroundRange(line.text, finalActiveRange, NSMakeRange(NSNotFound, 0));
    NSMutableDictionary *mutableWordPayload = [(baseWordPayload ?: @{}) mutableCopy];
    if (mutableWordPayload.count > 0) {
        if (state.progressSegments.count != 1) state.progressiveRange = NSMakeRange(NSNotFound, 0);
        mutableWordPayload[@"progressSegments"] = [state.progressSegments copy];
        mutableWordPayload[@"completedRanges"] = [state.completedRanges copy];
        mutableWordPayload[@"progressActive"] = @(state.progressSegments.count > 0);
        // the latest word that has begun, also after it ends: everything before it is sung and
        // everything after it is not, so one moving mask can light the whole line.
        mutableWordPayload[@"sweep"] = state.sweep;
        mutableWordPayload[@"units"] = DateLyricsSungUnitsForLine(line);
        DateLyricsSetRangeFields(mutableWordPayload, @"focus", state.activeRange);
        DateLyricsSetRangeFields(mutableWordPayload, @"focusBg", NSMakeRange(NSNotFound, 0));

        if (state.completedRanges.count > 0) {
            NSUInteger start = [state.completedRanges.firstObject[@"loc"] unsignedIntegerValue];
            NSDictionary *last = state.completedRanges.lastObject;
            NSUInteger end = [last[@"loc"] unsignedIntegerValue] + [last[@"len"] unsignedIntegerValue];
            mutableWordPayload[@"completedLoc"] = @(start);
            mutableWordPayload[@"completedLen"] = @(end - start);
        }

        if (state.progressiveRange.location != NSNotFound && state.progressiveRange.length > 0) {
            mutableWordPayload[@"progressLoc"] = @(state.progressiveRange.location);
            mutableWordPayload[@"progressLen"] = @(state.progressiveRange.length);
            mutableWordPayload[@"progressBegin"] = @(state.progressiveBegin);
            mutableWordPayload[@"progressEnd"] = @(state.progressiveEnd);
            mutableWordPayload[@"progressActive"] = @YES;
        }
        mutableWordPayload[@"timed"] = @YES;
        mutableWordPayload[@"wordTimed"] = @YES;
        mutableWordPayload[@"started"] = @(isLineStarted);
        mutableWordPayload[@"finished"] = @(isLineFinished);
        return [mutableWordPayload copy];
    }
    return nil;
}

static NSTimeInterval DateLyricsStayOfLine(NSInteger index, NSTimeInterval begin, NSTimeInterval nextBegin);
static NSTimeInterval gDateLyricsLineAhead = 0.0; // a line that came in early is asked for by a later time than its words
static NSDictionary *DateLyricsResolvePayload(DateLyricsScore *score, NSTimeInterval elapsedTime, NSInteger *cursorInOut, NSTimeInterval *nextTriggerOut, NSTimeInterval *nextLineTriggerOut, BOOL isPreview) {
    NSTimeInterval wordTime = elapsedTime - gDateLyricsLineAhead;
    if (!score || score.lines.count == 0) {
        if (nextTriggerOut) *nextTriggerOut = -1.0;
        if (nextLineTriggerOut) *nextLineTriggerOut = -1.0;
        return nil;
    }

    id selectedLineID = nil;
    NSTimeInterval nextWordStart = -1.0;
    NSDictionary *wordPayload = nil;

    NSInteger cursorIndex = cursorInOut ? *cursorInOut : -1;
    NSInteger resolvedLineIndex = -1;
    NSArray<DateLyricsTimedLine *> *lines = score.lines;

    // the date owns the slot only before the first lyric. once a line has
    // started, keep the most recent line selected through any later
    // instrumental gap; allowing the resolver to expire it is what made the
    // stock date slip back into the lyric slot mid-song.

    if (cursorIndex >= 0 && cursorIndex < (NSInteger)lines.count) {
        for (NSInteger i = cursorIndex; i < (NSInteger)lines.count; i++) {
            DateLyricsTimedLine *line = DateLyricsGetFilteredLine(lines[i]);
            if (!line) continue;
            if (line.begin > elapsedTime) break;
            // two lines can share one start time, such as a line and its translation or
            // two singers. the first one written in the file is the one to show.
            if (resolvedLineIndex >= 0 && line.begin <= DateLyricsGetFilteredLine(lines[resolvedLineIndex]).begin) continue;
            resolvedLineIndex = i;
        }
    }

    if (resolvedLineIndex < 0) {
        for (NSInteger i = (NSInteger)lines.count - 1; i >= 0; i--) {
            DateLyricsTimedLine *line = DateLyricsGetFilteredLine(lines[i]);
            if (!line) continue;
            if (elapsedTime >= line.begin) {
                resolvedLineIndex = i;
                for (NSInteger j = i - 1; j >= 0; j--) {
                    DateLyricsTimedLine *earlier = DateLyricsGetFilteredLine(lines[j]);
                    if (!earlier) continue;
                    if (earlier.begin != line.begin) break;
                    resolvedLineIndex = j;
                }
                break;
            }
        }
    }

    if (cursorInOut) *cursorInOut = resolvedLineIndex;

    NSTimeInterval upcomingLineBegin = -1.0;
    NSInteger scanStartIndex = (resolvedLineIndex >= 0) ? (resolvedLineIndex + 1) : 0;
    for (NSInteger i = scanStartIndex; i < (NSInteger)lines.count; i++) {
        DateLyricsTimedLine *upcomingLine = DateLyricsGetFilteredLine(lines[i]);
        if (upcomingLine && upcomingLine.begin > elapsedTime) {
            upcomingLineBegin = upcomingLine.begin;
            break;
        }
    }

    if (resolvedLineIndex >= 0) {
        DateLyricsTimedLine *line = DateLyricsGetFilteredLine(lines[resolvedLineIndex]);
        NSTimeInterval stay = upcomingLineBegin >= 0.0 ? DateLyricsStayOfLine(resolvedLineIndex, line.begin, upcomingLineBegin) : 0.0;
        if (stay > 0.0) line = DateLyricsLineLeaving(line, line.begin + stay + DateLyricsSungLead(line));
        if (line && elapsedTime >= line.begin) {

            selectedLineID = @(line.begin);

            // the word position is needed for highlighting and for choosing the visible piece of a
            // split line. always-on needs only one update per line.
            if (!gDateLyricsAlwaysOnDisplay && DateLyricsLineHasWordTiming(line)) {
                BOOL isLineFinished = YES;

                double lead = isPreview ? 0.0 : DateLyricsSungLead(line);
                if (!isPreview && DateLyricsIsLineSuitableForOptimizedResolver(line)) {
                    gDateLyricsWordResolverState = DateLyricsResolverStateFor(gDateLyricsWordResolverState, line, score.trackId);
                    wordPayload = DateLyricsResolveWordPayloadFastPath(gDateLyricsWordResolverState, wordTime + lead, &nextWordStart, &isLineFinished);
                } else {
                    wordPayload = DateLyricsResolveWordPayloadFullScan(line, lead > 0.0 ? wordTime + lead : elapsedTime, &nextWordStart, &isLineFinished);
                }
                if (nextWordStart >= 0.0) nextWordStart -= lead;
                if (lead > 0.0 && wordPayload) {
                    NSMutableDictionary *ahead = [wordPayload mutableCopy];
                    ahead[@"lead"] = @(lead);
                    wordPayload = [ahead copy];
                }

                if (wordPayload) {
                    NSMutableDictionary *mutableWordPayload = [wordPayload mutableCopy];
                    mutableWordPayload[@"lineId"] = selectedLineID;
                    mutableWordPayload[@"lineBegin"] = @(line.begin);
                    mutableWordPayload[@"lineEnd"] = @(line.end);
                    if (line.end > line.begin) mutableWordPayload[@"lineDuration"] = @(line.end - line.begin);
                    wordPayload = [mutableWordPayload copy];
                }
            } else {
                // no word timing. just basic line payload.
                wordPayload = DateLyricsMakePayload(line.text, NSMakeRange(NSNotFound, 0));
                if (wordPayload) {
                    NSMutableDictionary *m = [wordPayload mutableCopy];
                    m[@"timed"] = @YES;
                    m[@"lineId"] = selectedLineID;
                    // some files give only the start of a line. it lasts until the next one then.
                    NSTimeInterval lineEnd = line.end;
                    for (NSInteger i = resolvedLineIndex + 1; lineEnd <= line.begin && i < (NSInteger)lines.count; i++) lineEnd = lines[i].begin;
                    m[@"lineBegin"] = @(line.begin);
                    m[@"lineEnd"] = @(lineEnd);
                    if (lineEnd > line.begin) m[@"lineDuration"] = @(lineEnd - line.begin);
                    // plain timestamps end a line where the next one starts, which can be after a
                    // long break. finish scrolling about when it has been sung.
                    if (!line.words.count && lineEnd > line.begin) m[@"scrollDuration"] = @(MIN(lineEnd - line.begin, MAX(4.0, line.text.length / 8.0)));
                    wordPayload = [m copy];
                }
            }
        }
    }

    if (wordPayload && (lines[resolvedLineIndex].isBreak || lines[resolvedLineIndex].isAdlib)) {
        NSMutableDictionary *marked = [wordPayload mutableCopy];
        marked[lines[resolvedLineIndex].isBreak ? @"break" : @"adlib"] = @YES;
        wordPayload = [marked copy];
    }

    if (upcomingLineBegin >= 0.0 && (nextWordStart < 0 || upcomingLineBegin < nextWordStart)) {
        nextWordStart = upcomingLineBegin;
    }

    NSTimeInterval nextTrigger = -1.0;
    // rounding can put it a hair before now.
    if (nextWordStart >= 0.0) nextTrigger = nextWordStart > wordTime ? nextWordStart : wordTime + 0.001;

    // hold internal gaps, but do not leave the final lyric on screen forever
    // after playback stops or the mediaremote session disappears.
    if (resolvedLineIndex >= 0) {
        DateLyricsTimedLine *resolvedLine = DateLyricsGetFilteredLine(lines[resolvedLineIndex]);
        BOOL hasUpcoming = upcomingLineBegin >= 0.0;
        if (resolvedLine && !hasUpcoming) {
            NSTimeInterval effectiveEnd = resolvedLine.end;
            for (DateLyricsTimedWord *word in resolvedLine.words) effectiveEnd = MAX(effectiveEnd, word.end);
            static const NSTimeInterval kFinalLineGrace = 2.0;
            if (effectiveEnd > resolvedLine.begin) {
                NSTimeInterval expiry = effectiveEnd + kFinalLineGrace;
                if (elapsedTime < expiry) {
                    if (nextTrigger < 0.0 || expiry < nextTrigger) nextTrigger = expiry;
                } else {
                    wordPayload = nil;
                    nextTrigger = -1.0;
                }
            }
        }
    }

    // a long line has scrolled to its end by the time it leaves.
    if (wordPayload && upcomingLineBegin >= 0.0) {
        NSTimeInterval stay = DateLyricsStayOfLine(resolvedLineIndex, [wordPayload[@"lineBegin"] doubleValue], upcomingLineBegin);
        NSTimeInterval scroll = [wordPayload[@"scrollDuration"] ?: wordPayload[@"lineDuration"] doubleValue];
        if (stay > 0.0 && stay < scroll) {
            NSMutableDictionary *leaving = [wordPayload mutableCopy];
            leaving[@"scrollDuration"] = @(stay);
            wordPayload = [leaving copy];
        }
    }

    if (nextTriggerOut) *nextTriggerOut = nextTrigger;
    if (nextLineTriggerOut) *nextLineTriggerOut = upcomingLineBegin;

    return wordPayload;
}

// the ad-lib that stands under the main line, for as many lines as it is sung. a line that came in early brings
// its own along, but one that has more to sing stays. its words follow the song itself.
static NSDictionary *DateLyricsResolveSmallLine(DateLyricsScore *score, NSTimeInterval lineTime, NSTimeInterval wordTime, NSTimeInterval *nextTriggerInOut) {
    NSArray<DateLyricsTimedLine *> *lines = score.smallLines;
    NSUInteger found = NSNotFound, upcoming = 0;
    while (upcoming < lines.count && lines[upcoming].begin <= lineTime) found = upcoming++;
    double (^over)(DateLyricsTimedLine *) = ^double(DateLyricsTimedLine *small) { return small.words.lastObject.end; };
    if (found != NSNotFound && found > 0 && wordTime < over(lines[found - 1]) && wordTime < lines[found].words.firstObject.begin) found--;
    DateLyricsTimedLine *line = found == NSNotFound ? nil : lines[found];
    __block NSTimeInterval next = nextTriggerInOut ? *nextTriggerInOut : -1.0;
    void (^wake)(NSTimeInterval) = ^(NSTimeInterval time) { if (isfinite(time) && time > wordTime && (next < 0.0 || time < next)) next = time; };
    if (upcoming < lines.count) wake(lines[upcoming].begin);
    if (line) {
        wake(line.end);
        wake(over(line));
        if (found + 1 < upcoming) wake(lines[found + 1].words.firstObject.begin);
        if (lineTime >= line.end && wordTime >= over(line)) line = nil;
    }
    NSMutableDictionary *payload = nil;
    if (line.text.length) {
        if (gDateLyricsAlwaysOnDisplay) payload = [@{@"text": line.text} mutableCopy];
        else {
            BOOL finished = NO;
            NSTimeInterval nextWord = -1.0;
            double lead = DateLyricsSungLead(line);
            gDateLyricsSmallResolverState = DateLyricsResolverStateFor(gDateLyricsSmallResolverState, line, score.trackId);
            payload = [DateLyricsResolveWordPayloadFastPath(gDateLyricsSmallResolverState, wordTime + lead, &nextWord, &finished) mutableCopy];
            if (nextWord >= 0.0) wake(MAX(nextWord - lead, wordTime + 0.001));
            if (lead > 0.0) payload[@"lead"] = @(lead);
        }
        payload[@"lineId"] = [NSString stringWithFormat:@"small %.3f", line.words.firstObject.begin];
        payload[@"small"] = @YES;
    }
    if (nextTriggerInOut) *nextTriggerInOut = next;
    return [payload copy];
}

static NSDictionary *DateLyricsWithSmallLine(DateLyricsScore *score, NSDictionary *payload, NSTimeInterval lineTime, NSTimeInterval wordTime, NSTimeInterval *nextTriggerInOut) {
    if (!payload || (!score.smallLines.count && !payload[@"smallLine"])) return payload;
    NSMutableDictionary *both = [payload mutableCopy];
    both[@"smallLine"] = [payload[@"break"] boolValue] ? nil : DateLyricsResolveSmallLine(score, lineTime, wordTime, nextTriggerInOut);
    return [both copy];
}

static BOOL DateLyricsSameMainLine(NSDictionary *payload, NSDictionary *other) {
    if (!payload || !other || [payload[@"smallLine"] isEqual:other[@"smallLine"]]) return NO;
    NSMutableDictionary *one = [payload mutableCopy], *two = [other mutableCopy];
    one[@"smallLine"] = two[@"smallLine"] = nil;
    return [one isEqual:two];
}


@interface DateLyricsWeakBox : NSObject
@property (nonatomic, weak) id object;
@end

@implementation DateLyricsWeakBox
@end

// cached word-wrap result for one lyric line, held on the label it was computed for.
// segments == nil means "measured, does not need splitting".
@interface DateLyricsSplitPlan : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) id lineId;
@property (nonatomic, assign) NSInteger trackId;
@property (nonatomic, assign) CGFloat width;
@property (nonatomic, copy) NSString *fontKey;
@property (nonatomic, strong) NSArray<NSValue *> *segments;
@property (nonatomic, assign) NSUInteger lastIndex;
@end

@implementation DateLyricsSplitPlan
@end

static dispatch_queue_t gLyricsQueue = nil;
static ICURLSession *gSession = nil;
static ICMusicKitRequestContext *gRequestContext = nil;
static NSMutableArray<LyricsTask *> *gLyricsTaskQueue = nil;
static NSMutableSet<NSNumber *> *gPendingLyricsIDs = nil;
// at most two apple requests: a new song can bypass one old download.
static NSMutableSet<LyricsTask *> *gActiveLyricsTasks = nil;
static NSInteger gDateLyricsSelectedStoreID = 0;
static NSInteger gDateLyricsSelectedAdamID = 0;
static NSUInteger gDateLyricsSelectionGeneration = 0;
static NSMutableDictionary<NSNumber *, NSArray<MSVLyricsLine *> *> *gLyricsCache = nil;
static NSMutableDictionary<NSNumber *, NSArray<DateLyricsTimedLine *> *> *gWordLyricsCache = nil;
static NSMutableArray<NSNumber *> *gLyricsCacheOrder = nil;
// transcript-only files are a valid apple response, but they are not useful to
// datelyrics.  remember rejected adam ids for this music process so every
// now-playing update does not refetch the same unsynchronised document.
static NSMutableSet<NSNumber *> *gUnsynchronizedLyricsIDs = nil;
// datelyrics owns score publication; corelyrics owns online requests and tokens.
static NSMutableDictionary<NSNumber *, NSString *> *gMusixmatchPendingTaskIDs = nil;
static NSMutableDictionary<NSNumber *, NSNumber *> *gMusixmatchFailureRetryAfter = nil;
static pthread_mutex_t gLyricsCacheMutex = PTHREAD_MUTEX_INITIALIZER;

// now-playing update dedupe: checked on glyricsqueue before any metadata work.
static NSInteger gLastHandledStoreID = 0;
static NSInteger gLastHandledAdamID = 0;
static BOOL gLastHandledLyricsAvailable = NO;
static NSUInteger gDateLyricsCacheGeneration = 0;
static NSUInteger gDateLyricsMusixmatchGeneration = 0;
static NSUInteger gDateLyricsStyleGeneration = 1;
static const void *kDateLyricsAppliedStyleGenerationKey = &kDateLyricsAppliedStyleGenerationKey;

static NSUInteger gDateLyricsScoreGeneration = 0;
static NSUInteger gDateLyricsLastResolvedScoreGeneration = 0;

static __weak MRNowPlayingPlayerClient *gActivePlayerClient = nil;

static BOOL DateLyricsIsUnsynchronizedLyricsID(NSInteger lyricsAdamID) {
    if (lyricsAdamID <= 0) return NO;
    NSNumber *key = @(lyricsAdamID);
    pthread_mutex_lock(&gLyricsCacheMutex);
    BOOL known = [gUnsynchronizedLyricsIDs containsObject:key];
    pthread_mutex_unlock(&gLyricsCacheMutex);
    return known;
}

static void DateLyricsSetUnsynchronizedLyricsID(NSInteger lyricsAdamID, BOOL unsynchronized) {
    if (lyricsAdamID <= 0) return;
    NSNumber *key = @(lyricsAdamID);
    pthread_mutex_lock(&gLyricsCacheMutex);
    if (unsynchronized) {
        [gUnsynchronizedLyricsIDs addObject:key];
    } else {
        [gUnsynchronizedLyricsIDs removeObject:key];
    }
    pthread_mutex_unlock(&gLyricsCacheMutex);
}

static BOOL gDateLyricsEnabled = YES;
static BOOL gDateLyricsScreenIsOn = YES;
// presentation is independent of backlight power: the date views can remain
// attached while springboard is showing an app underneath the coversheet.
static BOOL gDateLyricsCoverSheetVisible = YES;
static BOOL DateLyricsRenderingActive(void) {
    return gDateLyricsScreenIsOn && (gDateLyricsCoverSheetVisible || gDateLyricsAlwaysOnDisplay);
}
static void DateLyricsSetCoverSheetVisible(BOOL visible);
static BOOL gDateLyricsDisplayWakeInProgress = NO;
static NSUInteger gDateLyricsDisplayModeRequestGeneration = 0;
static BOOL gDateLyricsForceLowercase = NO;
static NSInteger gDateLyricsActiveMarqueeCount = 0;
static NSUInteger gDateLyricsAnchorGeneration = 0;
static NSUInteger gDateLyricsLastResolvedAnchorGeneration = 0;
static BOOL gDateLyricsUseCustomFont = NO;
static NSString *gDateLyricsCustomFontName = @"AvenirNext-Regular";
static double gDateLyricsLineGap = 0.0; // the pause before the line that comes in
static double gDateLyricsLineGapBegin = -1.0; // and which line that is
BOOL gDateLyricsShowAdlibs = YES;
BOOL gDateLyricsBreakDots = YES;
NSInteger gDateLyricsBreakStyle = DateLyricsBreakStyleBars;

// how long a paused line stays before the date comes back.
static const NSTimeInterval gDateLyricsPauseTimeout = 3.0;
static BOOL gDateLyricsMusixmatchEnabled = YES;
static BOOL gDateLyricsLRCLIBEnabled = YES;
static BOOL gDateLyricsMegalobizEnabled = YES;
static BOOL gDateLyricsQQMusicEnabled = YES;
static BOOL gDateLyricsNetEaseEnabled = YES;
static NSArray<NSString *> *gDateLyricsProviderOrder = nil;
static BOOL gDateLyricsRelaxedMatching = NO;
// owned by glyricsqueue, including completions and cancellation barriers.
// owned by the provider queue; external lookups never require music injection.
static NSInteger gDateLyricsSelectedExternalTrack = 0;
static BOOL DateLyricsMusixmatchServiceEnabled(void) {
    return gDateLyricsMusixmatchEnabled &&
           (gDateLyricsProviderOrder == nil || [gDateLyricsProviderOrder containsObject:@"musixmatch"]);
}
static BOOL DateLyricsLRCLIBServiceEnabled(void) {
    return gDateLyricsMusixmatchEnabled &&
           gDateLyricsLRCLIBEnabled &&
           (gDateLyricsProviderOrder == nil || [gDateLyricsProviderOrder containsObject:@"lrclib"]);
}
static BOOL DateLyricsMegalobizServiceEnabled(void) {
    return gDateLyricsMusixmatchEnabled &&
           gDateLyricsMegalobizEnabled &&
           (gDateLyricsProviderOrder == nil || [gDateLyricsProviderOrder containsObject:@"megalobiz"]);
}
static BOOL DateLyricsNetEaseServiceEnabled(void) {
    return gDateLyricsMusixmatchEnabled &&
           gDateLyricsNetEaseEnabled &&
           (gDateLyricsProviderOrder == nil || [gDateLyricsProviderOrder containsObject:@"netease"]);
}
static BOOL DateLyricsQQMusicServiceEnabled(void) {
    return gDateLyricsMusixmatchEnabled &&
           gDateLyricsQQMusicEnabled &&
           (gDateLyricsProviderOrder == nil || [gDateLyricsProviderOrder containsObject:@"qqmusic"]);
}
static NSArray<NSString *> *DateLyricsActiveProviders(void) {
    NSArray<NSString *> *order = gDateLyricsProviderOrder ?: DateLyricsDefaultProviderOrder();
    NSMutableArray<NSString *> *active = [NSMutableArray array];
    for (NSString *key in order) {
        if ([key isEqualToString:@"musixmatch"] && DateLyricsMusixmatchServiceEnabled()) {
            [active addObject:key];
        } else if ([key isEqualToString:@"lrclib"] && DateLyricsLRCLIBServiceEnabled()) {
            [active addObject:key];
        } else if ([key isEqualToString:@"megalobiz"] && DateLyricsMegalobizServiceEnabled()) {
            [active addObject:key];
        } else if ([key isEqualToString:@"netease"] && DateLyricsNetEaseServiceEnabled()) {
            [active addObject:key];
        } else if ([key isEqualToString:@"qqmusic"] && DateLyricsQQMusicServiceEnabled()) {
            [active addObject:key];
        }
    }
    return active;
}

static BOOL DateLyricsProgressiveFillAvailable(void) {
    return !gDateLyricsAlwaysOnDisplay;
}

static BOOL DateLyricsMarqueeAvailable(void) {
    return !gDateLyricsAlwaysOnDisplay;
}

static BOOL DateLyricsTransitionsAvailable(void) {
    return !gDateLyricsAlwaysOnDisplay;
}

static NSHashTable<CSProminentSubtitleDateView *> *gDateLyricsDateViews = nil;
static NSHashTable<UIView *> *gDateLyricsWidgetSlots = nil;
static NSDictionary *gDateLyricsCurrentPayload = nil;

// springboard playback clock
static DateLyricsScore *gDateLyricsCurrentScore = nil;
static NSUInteger gDateLyricsScoreLoadGeneration = 0;
static NSUInteger gDateLyricsScoreLoadAttemptGeneration = NSUIntegerMax;
static void DateLyricsInvalidateScoreLoad(void) {
    ++gDateLyricsScoreLoadGeneration;
    gDateLyricsScoreLoadAttemptGeneration = NSUIntegerMax;
}
static void DateLyricsRequestScoreLoad(void);
static NSDictionary *gDateLyricsLocalAnchor = nil; // { elapsed, rate, athosttime, trackid }
static NSDictionary *gDateLyricsStagedAnchor = nil;
// external apps (Spotify...) publish a position that lags at start/seek and catches up
// later. measured at the first pause after such an anchor, then applied to the next ones.
static NSTimeInterval gDateLyricsExternalLead = 0.0;
static dispatch_source_t gDateLyricsTicker = nil;
static NSUInteger gDateLyricsTickerGeneration = 0;
static NSTimeInterval gDateLyricsTickerDeadline = 0.0;
static dispatch_source_t gDateLyricsPauseHideTimer = nil;
static NSTimeInterval gDateLyricsPauseHideDeadline = 0.0;
static NSInteger gDateLyricsResolverCursor = -1;
static double DateLyricsElapsedAt(NSTimeInterval time);
static NSTimeInterval DateLyricsMonotonicTime(void);
// bumped when a render-affecting payload, track, or preference changes. labels
// use it to avoid rebuilding the same attributed string on every uikit layout.
static NSUInteger gDateLyricsRenderGeneration = 1;
// mediaremote's authoritative clock can arrive a few milliseconds behind our
// extrapolated anchor. keep only the lyric-resolution clock monotonic within one
// track; the anchor itself remains untouched so playback and real seeks stay true.
static NSInteger gDateLyricsLastResolvedTrackId = 0;
static NSTimeInterval gDateLyricsLastResolvedElapsed = -1.0;

static BOOL gDateLyricsLastResolutionWasBackwardSeek = NO;
// a line comes in before it is sung, so that it is there in time. see datelyricslinelead.
static const NSTimeInterval kDateLyricsLineTransitionLead = 0.05;
static NSTimeInterval DateLyricsLeadForNextLine(NSInteger index, NSTimeInterval nextBegin, double *pause) {
    NSArray<DateLyricsTimedLine *> *lines = gDateLyricsCurrentScore.lines;
    DateLyricsTimedLine *line = index >= 0 && index < (NSInteger)lines.count ? DateLyricsGetFilteredLine(lines[index]) : nil;
    NSTimeInterval end = -1.0;
    for (DateLyricsTimedWord *word in line.words) end = MAX(end, word.end);
    // some files give only the start of a line. it lasts until the next one then.
    if (line && end < 0.0) end = line.end > line.begin ? MIN(line.end, nextBegin) : nextBegin;
    double gap = line ? MAX(0.0, nextBegin - end) : 1.0;
    if (pause) *pause = gap;
    // the picture of a break ends by itself, right at the next line.
    if (index >= 0 && index < (NSInteger)lines.count && lines[index].isBreak) return kDateLyricsLineTransitionLead;
    for (NSInteger i = index + 1; i < (NSInteger)lines.count && lines[i].begin <= nextBegin; i++)
        if (lines[i].isBreak && lines[i].begin == nextBegin) return kDateLyricsLineTransitionLead;
    return DateLyricsLineLead(line ? line.begin : -HUGE_VAL, line ? end : -HUGE_VAL, nextBegin, DateLyricsLineChangeLength(gap));
}
/// how long from now until the line after this one comes in.
static NSTimeInterval DateLyricsRoomForLine(NSDictionary *payload) {
    NSArray<DateLyricsTimedLine *> *lines = gDateLyricsCurrentScore.lines;
    NSInteger index = gDateLyricsResolverCursor;
    double rate = [gDateLyricsLocalAnchor[@"rate"] doubleValue], begin = [payload[@"lineBegin"] doubleValue];
    if (rate <= 0.0 || index < 0 || index >= (NSInteger)lines.count || lines[index].begin != begin) return HUGE_VAL;
    for (NSInteger i = index + 1; i < (NSInteger)lines.count; i++) {
        DateLyricsTimedLine *next = DateLyricsGetFilteredLine(lines[i]);
        if (next && next.begin > begin)
            return (next.begin - DateLyricsLeadForNextLine(index, next.begin, NULL) - DateLyricsElapsedAt(DateLyricsMonotonicTime())) / rate - 0.02;
    }
    return HUGE_VAL;
}
/// how long a line is on screen in its own time. 0 if nothing has to know.
static NSTimeInterval DateLyricsStayOfLine(NSInteger index, NSTimeInterval begin, NSTimeInterval nextBegin) {
    if (!DateLyricsTransitionsAvailable()) return 0.0;
    return nextBegin - DateLyricsLeadForNextLine(index, nextBegin, NULL) - begin;
}
static NSDictionary *gDateLyricsEarlyLinePayload = nil;
static NSTimeInterval gDateLyricsEarlyLineBegin = -1.0;
static NSTimeInterval gDateLyricsEarlyLineLight = 0.0; // how much earlier than that its light starts
static NSTimeInterval gDateLyricsEarlyLineNextTrigger = -1.0;
static NSInteger gDateLyricsEarlyLineTrackId = 0;
static void DateLyricsClearEarlyLinePreview(void) {
    gDateLyricsEarlyLinePayload = nil;
    gDateLyricsEarlyLineBegin = -1.0;
    gDateLyricsEarlyLineNextTrigger = -1.0;
    gDateLyricsEarlyLineTrackId = 0;
}
static void DateLyricsScheduleTicker(void);
static void DateLyricsCancelPauseHideTimer(void);
static void DateLyricsSchedulePauseHideTimer(void);
static void DateLyricsRequestNowPlayingInfo(void);
static void DateLyricsRequestAODRefresh(NSString *reason);
static CSProminentSubtitleDateView *DateLyricsFindAncestorDateView(UIView *view);
static NSDictionary *DateLyricsCurrentRenderablePayload(void);

// ios draws the always-on pictures ahead of time and shows each one at its moment. it asks us
// when the lyric changes and then has every picture drawn for its own date.
static BOOL gDateLyricsAODAsked = NO;               // ios has asked for our times at least once
static BOOL gDateLyricsAODServed = NO;              // it has them since the display dimmed this time
static NSTimeInterval gDateLyricsAODBegan = 0;
static NSTimeInterval gDateLyricsAODEntry = 0.7;    // how long our way into always-on may take
static BOOL gDateLyricsFrameActive = NO;            // the labels show such a picture, not the live line
static NSDictionary *gDateLyricsFramePayload = nil;
static NSMutableArray<NSDictionary *> *gDateLyricsAODTable = nil; // the times ios has: {date, elapsed}
static NSDictionary *gDateLyricsAODStamp = nil;     // what they were worked out from
static NSTimeInterval gDateLyricsAODHandoffEnd = 0; // until then the fill into always-on is running
static BOOL gDateLyricsAODDrawnInHandoff = NO;
static BOOL gDateLyricsAODRedrawSeen = NO;         // ios has redrawn the screen since it was locked
static BOOL DateLyricsAODNative(void);
static void DateLyricsCheckAODTimes(void);
static NSArray *DateLyricsAODDates(NSDateInterval *interval, BOOL startOver);
static BOOL DateLyricsDrawAODFrame(NSDate *date);
static void DateLyricsAskForNewAODPictures(NSString *reason);
static void DateLyricsClearFrozenMarquee(_UIAnimatingLabel *label);

static NSTimeInterval DateLyricsMonotonicTime(void) {
    return clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1e9;
}


static NSTimeInterval DateLyricsCurrentRenderElapsed(void) {
    NSDictionary *anchor = gDateLyricsLocalAnchor;
    if (!anchor) return -1.0;
    NSTimeInterval elapsed = [anchor[@"elapsed"] doubleValue];
    NSTimeInterval host = [anchor[@"atHostTime"] doubleValue];
    double rate = MAX(0.0, [anchor[@"rate"] doubleValue]);
    NSTimeInterval current = elapsed + MAX(0.0, DateLyricsMonotonicTime() - host) * rate;
    NSInteger trackID = [anchor[@"trackId"] integerValue];
    if (rate > 0.0 && !gDateLyricsLastResolutionWasBackwardSeek &&
        trackID == gDateLyricsLastResolvedTrackId && gDateLyricsLastResolvedElapsed >= 0.0 &&
        current < gDateLyricsLastResolvedElapsed &&
        gDateLyricsLastResolvedElapsed - current <= 0.15) {
        current = gDateLyricsLastResolvedElapsed;
    }
    return current;
}


static void DateLyricsSuspendPauseHideTimer(void) {
    if (gDateLyricsPauseHideTimer) {
        dispatch_source_cancel(gDateLyricsPauseHideTimer);
        gDateLyricsPauseHideTimer = nil;
    }
}

static void DateLyricsCancelPauseHideTimer(void) {
    DateLyricsSuspendPauseHideTimer();
    gDateLyricsPauseHideDeadline = 0.0;
}

// while a finger drags the player's bar the lyric follows it. ios moves the song only after the
// finger lifts, so until then our clock is a pretend one that stands still.
static BOOL gDateLyricsScrubbing = NO;
static NSDictionary *gDateLyricsScrubReal = nil;         // ios's own clock, until it has moved as well
static NSTimeInterval gDateLyricsScrubSettleUntil = 0.0; // after lifting: how long ios may take
static NSUInteger gDateLyricsScrubGeneration = 0;
static BOOL DateLyricsScrubRestore(void);

static void DateLyricsSchedulePauseHideTimer(void) {
    NSDictionary *payload = gDateLyricsCurrentPayload;
    if (![payload[@"text"] isKindOfClass:NSString.class] || [payload[@"text"] length] == 0) {
        // expiry removes the payload. retain its deadline so later display or
        // aod mode changes cannot start a fresh pause interval and reveal it.
        DateLyricsSuspendPauseHideTimer();
        return;
    }

    // repeated paused anchors are expected; do not reset the delay every time
    // mediaremote refreshes the same zero-rate position.
    if (gDateLyricsPauseHideTimer) return;

    NSTimeInterval now = DateLyricsMonotonicTime();
    if (gDateLyricsPauseHideDeadline <= 0.0)
        gDateLyricsPauseHideDeadline = now + gDateLyricsPauseTimeout;
    // remember expiry while asleep, but never wake the process to hide text on
    // a black display. the resolver checks this same deadline on wake. on always-on ios
    // already has the picture without the lyric.
    if (!DateLyricsRenderingActive() || DateLyricsAODNative()) return;
    NSTimeInterval delay = MAX(0.0, gDateLyricsPauseHideDeadline - now);
    if (delay <= 0.0) {
        gDateLyricsCurrentPayload = nil;
        gDateLyricsRenderGeneration++;
        DateLyricsApplyCurrentLineToAllCoverSheets();
        if (gDateLyricsAlwaysOnDisplay) DateLyricsRequestAODRefresh(@"pause timeout");
        return;
    }

    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    gDateLyricsPauseHideTimer = timer;
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), DISPATCH_TIME_FOREVER, 0);
    dispatch_source_set_event_handler(timer, ^{
        if (gDateLyricsPauseHideTimer != timer) return;
        gDateLyricsPauseHideTimer = nil;
        dispatch_source_cancel(timer);

        if ([gDateLyricsLocalAnchor[@"rate"] floatValue] <= 0.0f &&
            [gDateLyricsCurrentPayload[@"text"] isKindOfClass:NSString.class]) {
            gDateLyricsCurrentPayload = nil;
            gDateLyricsRenderGeneration++;
            DateLyricsApplyCurrentLineToAllCoverSheets();
            if (gDateLyricsAlwaysOnDisplay) DateLyricsRequestAODRefresh(@"pause timeout");
        }
    });
    dispatch_resume(timer);
}

static void DateLyricsClearNowPlaying(void);

static void DateLyricsCancelTicker(void) {
    if (gDateLyricsTicker) {
        dispatch_source_cancel(gDateLyricsTicker);
        gDateLyricsTicker = nil;
    }
    gDateLyricsTickerDeadline = 0.0;
}

// publishes what is playing (track, position, rate) to a tiny file so the preferences pane can
// show the current lyric for the song you are listening to, in step with the lock screen.  only
// written when the anchor actually changes (play / pause / seek / track change), never per tick;
// the reader extrapolates the position from the wall-clock time it was written.
static NSUInteger gDateLyricsLastPublishedGeneration = NSUIntegerMax;
static BOOL gDateLyricsLastPublishedHadAnchor = NO;
static void DateLyricsPublishNowPlayingState(void) {
    if (gDateLyricsScrubbing) return;
    NSDictionary *anchor = gDateLyricsLocalAnchor;
    BOOL hasAnchor = anchor != nil;
    if (hasAnchor == gDateLyricsLastPublishedHadAnchor &&
        gDateLyricsAnchorGeneration == gDateLyricsLastPublishedGeneration) return;
    gDateLyricsLastPublishedHadAnchor = hasAnchor;
    gDateLyricsLastPublishedGeneration = gDateLyricsAnchorGeneration;

    NSDictionary *state;
    NSTimeInterval wall = [[NSDate date] timeIntervalSince1970];
    if (hasAnchor) {
        double rate = MAX(0.0, [anchor[@"rate"] doubleValue]);
        double elapsedNow = [anchor[@"elapsed"] doubleValue] +
            MAX(0.0, DateLyricsMonotonicTime() - [anchor[@"atHostTime"] doubleValue]) * rate;
        state = @{@"trackId": anchor[@"trackId"] ?: @0, @"elapsed": @(elapsedNow), @"rate": @(rate), @"wall": @(wall)};
    } else {
        state = @{@"trackId": @0, @"elapsed": @0, @"rate": @0, @"wall": @(wall)};
    }
    static dispatch_queue_t queue = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("com.shalamand3r.datelyrics.nowplaying", DISPATCH_QUEUE_SERIAL); });
    dispatch_async(queue, ^{
        NSString *dir = DateLyricsSharedDirectory;
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSData *data = [NSJSONSerialization dataWithJSONObject:state options:0 error:nil];
        [data writeToFile:[dir stringByAppendingPathComponent:@"nowplaying.json"] atomically:YES];
    });
}

// after a pause or a late report the clock may run slightly ahead, so that sung words never go
// back. nothing else corrects that, so give the lead back at 5% of the playing time.
static void DateLyricsReleaseClockLead(void) {
    NSDictionary *anchor = gDateLyricsLocalAnchor;
    double lead = [anchor[@"slip"] doubleValue], rate = [anchor[@"rate"] doubleValue];
    if (lead <= 0.0 || rate <= 0.0) return;
    NSTimeInterval now = DateLyricsMonotonicTime();
    double back = MIN(lead, MAX(0.0, now - [anchor[@"slipAt"] doubleValue]) * rate * 0.05);
    if (back <= 0.0) return;
    NSMutableDictionary *next = [anchor mutableCopy];
    next[@"elapsed"] = @([anchor[@"elapsed"] doubleValue] - back);
    next[@"slip"] = @(lead - back);
    next[@"slipAt"] = @(now);
    gDateLyricsLocalAnchor = [next copy];
}

static void DateLyricsScheduleTicker(void) {
    DateLyricsReleaseClockLead();
    // metadata updates still drive the settings preview while an app is open.
    // this bridge is generation-deduplicated and never needs a hidden-view timer.
    if (gDateLyricsScreenIsOn) DateLyricsPublishNowPlayingState();
    if (!DateLyricsRenderingActive()) {
        DateLyricsCancelTicker();
        DateLyricsSuspendPauseHideTimer();
        // preserve the pause deadline without an off-screen timer. the lyrics of a song that
        // changed in the dark are not loaded yet, but its pause counts all the same.
        if (!gDateLyricsEnabled || !gDateLyricsLocalAnchor ||
            [gDateLyricsLocalAnchor[@"rate"] floatValue] > 0.0f) DateLyricsCancelPauseHideTimer();
        else if (gDateLyricsPauseHideDeadline <= 0.0)
            gDateLyricsPauseHideDeadline = DateLyricsMonotonicTime() + gDateLyricsPauseTimeout;
        return;
    }
    DateLyricsCheckAODTimes();
    DateLyricsRequestScoreLoad();

    if (!gDateLyricsEnabled || !gDateLyricsCurrentScore || !gDateLyricsLocalAnchor) {
        DateLyricsCancelTicker();
        if (gDateLyricsEnabled && gDateLyricsLocalAnchor && [gDateLyricsLocalAnchor[@"rate"] floatValue] <= 0.0f)
            DateLyricsSuspendPauseHideTimer();
        else DateLyricsCancelPauseHideTimer();
        return;
    }

    if (gDateLyricsDateViews.count == 0 && gDateLyricsWidgetSlots.count == 0) {
        DateLyricsCancelTicker();
        DateLyricsSuspendPauseHideTimer();
        return;
    }

    float rate = MAX(0.0f, [gDateLyricsLocalAnchor[@"rate"] floatValue]);
    BOOL anchorChanged = gDateLyricsAnchorGeneration != gDateLyricsLastResolvedAnchorGeneration;
    gDateLyricsLastResolvedAnchorGeneration = gDateLyricsAnchorGeneration;

    NSTimeInterval anchorElapsed = [gDateLyricsLocalAnchor[@"elapsed"] doubleValue];
    NSTimeInterval atHostTime = [gDateLyricsLocalAnchor[@"atHostTime"] doubleValue];
    NSTimeInterval nowHost = DateLyricsMonotonicTime();

    // a zero-rate anchor is a pause. resolve it once so the lock screen cannot
    // keep displaying a payload selected by the old, running anchor, then stop.
    NSTimeInterval rawCurrentElapsed = anchorElapsed + ((nowHost - atHostTime) * rate);
    NSTimeInterval currentElapsed = rawCurrentElapsed;
    if (!isfinite(currentElapsed) || !isfinite(rate)) {
        DateLyricsCancelTicker();
        DateLyricsCancelPauseHideTimer();
        return;
    }

    // ignore small backward anchor corrections at line boundaries to avoid
    // flashing the previous line. larger backward moves remain real seeks.
    NSInteger trackId = [gDateLyricsLocalAnchor[@"trackId"] integerValue];
    BOOL isExplicitSeek = [gDateLyricsLocalAnchor[@"seek"] boolValue];
    if (isExplicitSeek) {
        // one resolution only. the anchor now lives for minutes at a time, so a
        // sticky flag makes every later tick look like a seek: no early line
        // transitions, and jitter resetting split segments to the first one.
        NSMutableDictionary *consumed = [gDateLyricsLocalAnchor mutableCopy];
        consumed[@"seek"] = @NO;
        gDateLyricsLocalAnchor = [consumed copy];
    }
    BOOL movedBackwardBySeek = NO;
    BOOL trackChanged = trackId != gDateLyricsLastResolvedTrackId;
    BOOL scoreChanged = gDateLyricsScoreGeneration != gDateLyricsLastResolvedScoreGeneration;
    if (trackChanged || scoreChanged) {
        if (trackChanged) {
            gDateLyricsLastResolvedTrackId = trackId;
        }
        gDateLyricsLastResolvedScoreGeneration = gDateLyricsScoreGeneration;
        gDateLyricsLastResolvedElapsed = -1.0;
        gDateLyricsRenderGeneration++;
    }
    if (gDateLyricsLastResolvedElapsed >= 0.0) {
        NSTimeInterval backwards = gDateLyricsLastResolvedElapsed - currentElapsed;
        movedBackwardBySeek = isExplicitSeek && backwards > 0.001;

        if (!trackChanged && !scoreChanged && !isExplicitSeek && backwards > 0.0 && backwards <= 0.35) {
            currentElapsed = gDateLyricsLastResolvedElapsed;
        }
    }
    gDateLyricsLastResolvedElapsed = currentElapsed;
    gDateLyricsLastResolutionWasBackwardSeek = movedBackwardBySeek;

    // a seek, pause, track swap, or score replacement invalidates a pending
    // early line.  in particular, never carry an early forward payload across
    // a backward scrub: the normal resolver must be allowed to produce the
    // reverse transition immediately.
    if (trackChanged ||
        scoreChanged ||
        isExplicitSeek ||
        movedBackwardBySeek ||
        rate <= 0.0f) {
        DateLyricsClearEarlyLinePreview();

        if (rate <= 0.0f && !isExplicitSeek && !movedBackwardBySeek && !trackChanged && !scoreChanged) {
            NSDictionary *displayed = gDateLyricsCurrentPayload;
            NSTimeInterval lineBegin = [displayed[@"lineBegin"] doubleValue];
            if (displayed[@"lineId"] && lineBegin > rawCurrentElapsed &&
                (lineBegin - rawCurrentElapsed) <= 1.25) {
                // asked for again, because always-on leaves out the words.
                NSInteger cursor = gDateLyricsResolverCursor;
                NSDictionary *line = DateLyricsResolvePayload(gDateLyricsCurrentScore, lineBegin + 0.001, &cursor, NULL, NULL, YES);
                NSMutableDictionary *held = [([line[@"lineId"] isEqual:displayed[@"lineId"]] ? line : displayed) mutableCopy];
                for (NSString *k in @[@"loc",@"len",@"bgLoc",@"bgLen",@"focusLoc",@"focusLen",
                                      @"focusBgLoc",@"focusBgLen",@"completedLoc",@"completedLen",
                                      @"progressLoc",@"progressLen",@"progressBegin",@"progressEnd",
                                      @"progressSegments",@"completedRanges",@"sweep",@"sweeps",@"units"]) {
                    [held removeObjectForKey:k];
                }
                held[@"progressActive"] = @NO;
                held[@"started"] = @NO;
                held[@"finished"] = @NO;
                gDateLyricsEarlyLinePayload = [held copy];
                gDateLyricsEarlyLineBegin = lineBegin;
                gDateLyricsEarlyLineNextTrigger = lineBegin;
                gDateLyricsEarlyLineLight = 0.0;
                gDateLyricsEarlyLineTrackId = trackId;
            }
        }
    }

    NSTimeInterval nextTrigger = -1.0;
    NSTimeInterval nextLineTrigger = -1.0;
    NSDictionary *payload = nil;
    BOOL usingEarlyLine = NO;
    NSTimeInterval lineLead = 0.0;

    // hold the previewed line until its real timestamp.  without this small
    // state machine, the next scheduled word tick would resolve against the
    // actual clock and briefly snap back to the previous line until then.
    NSTimeInterval resolveAt = currentElapsed;
    BOOL earlyLine = gDateLyricsEarlyLinePayload && gDateLyricsEarlyLineTrackId == trackId && !isExplicitSeek;
    // always-on shows it like any other line.
    if (earlyLine && !gDateLyricsAlwaysOnDisplay && gDateLyricsEarlyLineBegin - gDateLyricsEarlyLineLight > currentElapsed) {
        payload = gDateLyricsEarlyLinePayload;
        nextTrigger = gDateLyricsEarlyLineNextTrigger;
        usingEarlyLine = YES;
    } else {
        if (gDateLyricsEarlyLinePayload && currentElapsed >= gDateLyricsEarlyLineBegin) {
            DateLyricsClearEarlyLinePreview();
        } else if (earlyLine) {
            resolveAt = gDateLyricsEarlyLineBegin; // its light is on its way, the line itself is not due yet
        }

        gDateLyricsLineAhead = resolveAt - currentElapsed;
        payload = DateLyricsResolvePayload(gDateLyricsCurrentScore, resolveAt,
                                           &gDateLyricsResolverCursor, &nextTrigger, &nextLineTrigger, NO);
        gDateLyricsLineAhead = 0.0;

        // only the line comes early, its words do not.
        double pause = 0.0;
        lineLead = nextLineTrigger > resolveAt ? DateLyricsLeadForNextLine(gDateLyricsResolverCursor, nextLineTrigger, &pause) : 0.0;
        NSTimeInterval leadWindow = lineLead;
        if (DateLyricsTransitionsAvailable() && rate > 0.0f && !isExplicitSeek && !movedBackwardBySeek &&
            nextLineTrigger > currentElapsed &&
            (nextLineTrigger - currentElapsed) <= leadWindow + 0.002) {
            NSInteger previewCursor = gDateLyricsResolverCursor;
            NSTimeInterval ignoredNextLineTrigger = -1.0;
            NSDictionary *previewPayload = DateLyricsResolvePayload(gDateLyricsCurrentScore,
                                                                      nextLineTrigger + 0.001,
                                                                      &previewCursor,
                                                                      NULL,
                                                                      &ignoredNextLineTrigger, YES);
            id currentLineID = payload[@"lineId"];
            id previewLineID = previewPayload[@"lineId"];
            if (previewPayload && previewLineID && ![previewLineID isEqual:currentLineID]) {
                NSMutableDictionary *earlyPayload = [previewPayload mutableCopy];
                // resolve the line identity at its real boundary, but keep
                // word highlighting on the real clock.  the preview therefore
                // enters as an upcoming/dim line and the first syllable is
                // applied by the normal tick at the exact timestamp.
                if ([earlyPayload[@"wordTimed"] boolValue]) {
                    [earlyPayload removeObjectForKey:@"loc"];
                    [earlyPayload removeObjectForKey:@"len"];
                    [earlyPayload removeObjectForKey:@"bgLoc"];
                    [earlyPayload removeObjectForKey:@"bgLen"];
                    [earlyPayload removeObjectForKey:@"focusLoc"];
                    [earlyPayload removeObjectForKey:@"focusLen"];
                    [earlyPayload removeObjectForKey:@"focusBgLoc"];
                    [earlyPayload removeObjectForKey:@"focusBgLen"];
                    [earlyPayload removeObjectForKey:@"completedLoc"];
                    [earlyPayload removeObjectForKey:@"completedLen"];
                    [earlyPayload removeObjectForKey:@"progressLoc"];
                    [earlyPayload removeObjectForKey:@"progressLen"];
                    [earlyPayload removeObjectForKey:@"progressBegin"];
                    [earlyPayload removeObjectForKey:@"progressEnd"];
                    [earlyPayload removeObjectForKey:@"progressSegments"];
                    [earlyPayload removeObjectForKey:@"completedRanges"];
                    [earlyPayload removeObjectForKey:@"sweep"];
                    [earlyPayload removeObjectForKey:@"sweeps"];
                    [earlyPayload removeObjectForKey:@"units"];
                    earlyPayload[@"progressActive"] = @NO;
                    earlyPayload[@"started"] = @NO;
                    earlyPayload[@"finished"] = @NO;
                }
                gDateLyricsEarlyLinePayload = [earlyPayload copy];
                gDateLyricsEarlyLineBegin = gDateLyricsLineGapBegin = nextLineTrigger;
                gDateLyricsLineGap = pause;
                // always wake at the true boundary. resolving the preview 1 ms
                // into the line can already consume a first syllable whose
                // begin time equals line.begin; scheduling its reported next
                // trigger would then skip straight to syllable two.
                gDateLyricsEarlyLineLight = previewCursor >= 0 && previewCursor < (NSInteger)gDateLyricsCurrentScore.lines.count
                    ? DateLyricsSungLead(DateLyricsGetFilteredLine(gDateLyricsCurrentScore.lines[previewCursor])) : 0.0;
                gDateLyricsEarlyLineNextTrigger = nextLineTrigger - gDateLyricsEarlyLineLight;
                gDateLyricsEarlyLineTrackId = trackId;
                gDateLyricsResolverCursor = previewCursor;
                payload = gDateLyricsEarlyLinePayload;
                nextTrigger = gDateLyricsEarlyLineNextTrigger;
                usingEarlyLine = YES;
            }
        }
    }


    if (rate <= 0.0f && gDateLyricsPauseHideDeadline > 0.0 &&
        DateLyricsMonotonicTime() >= gDateLyricsPauseHideDeadline) payload = nil;
    payload = DateLyricsWithSmallLine(gDateLyricsCurrentScore, payload, usingEarlyLine ? gDateLyricsEarlyLineBegin + 0.001 : resolveAt, currentElapsed, &nextTrigger);
    BOOL payloadChanged = ![gDateLyricsCurrentPayload isEqual:payload];
    if (payloadChanged && !trackChanged && !scoreChanged && !movedBackwardBySeek && !anchorChanged && !gDateLyricsAlwaysOnDisplay &&
        DateLyricsSameMainLine(gDateLyricsCurrentPayload, payload)) {
        // the main line goes on by itself.
        gDateLyricsCurrentPayload = [payload copy];
        for (_UIAnimatingLabel *label in DateLyricsAttachedDateLabels()) DateLyricsUpdateSmallLine(label);
    } else if (payloadChanged ||
        trackChanged ||
        scoreChanged ||
        movedBackwardBySeek ||
        (anchorChanged && (DateLyricsProgressiveFillAvailable() || gDateLyricsActiveMarqueeCount > 0 || payload[@"break"]))) {
        gDateLyricsCurrentPayload = [payload copy];
        gDateLyricsRenderGeneration++;
        DateLyricsApplyCurrentLineToAllCoverSheets();
        if (gDateLyricsAlwaysOnDisplay && payloadChanged &&
            [gDateLyricsBacklightEnvironment respondsToSelector:@selector(invalidateContentForReason:)]) {
            // ask the native aod scheduler for a new snapshot only when the
            // displayed line changes. never hold a continuous-render assertion.
            DateLyricsRequestAODRefresh(@"line changed");
        }
    }

    if (rate <= 0.0f) {
        DateLyricsCancelTicker();
        if (!gDateLyricsScrubbing) DateLyricsSchedulePauseHideTimer();
        return;
    }

    DateLyricsCancelPauseHideTimer();

    // a completed score has no future edge. anchors/score notifications restart us. on always-on
    // ios knows when every line starts, so nothing has to wake up for the next one.
    if (nextTrigger < 0.0 || DateLyricsAODNative()) {
        DateLyricsCancelTicker();
        return;
    }

    NSTimeInterval delay = 100.0;
    if (nextTrigger >= 0.0) {
        delay = MAX(0.0, (nextTrigger - currentElapsed) / rate);
        // the next line may have to come in before the next word of this one ends.
        if (DateLyricsTransitionsAvailable() && !usingEarlyLine && lineLead > 0.0) {
            NSTimeInterval untilLine = (nextLineTrigger - lineLead - currentElapsed) / rate;
            if (untilLine > 0.0) delay = MIN(delay, untilLine);
            else if (isExplicitSeek) delay = 0.0; // it should be on its way already
        }
    }
    if (!isfinite(delay)) { DateLyricsCancelTicker(); return; }
    // bound the nanosecond conversion even for a malformed far-future score.
    delay = MIN(86400.0, MAX(0.008, delay));
    if (!gDateLyricsTicker) {
        gDateLyricsTicker = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        NSUInteger generation = ++gDateLyricsTickerGeneration;
        dispatch_source_set_event_handler(gDateLyricsTicker, ^{
            // ignore events queued by a source cancelled on pause/detach. an anchor can
            // also rearm this source before an old event runs; honour the new deadline.
            if (!gDateLyricsTicker || generation != gDateLyricsTickerGeneration) return;
            NSTimeInterval remaining = gDateLyricsTickerDeadline - DateLyricsMonotonicTime();
            if (remaining > 0.001) {
                dispatch_source_set_timer(gDateLyricsTicker,
                    dispatch_time(DISPATCH_TIME_NOW, (int64_t)(remaining * NSEC_PER_SEC)),
                    DISPATCH_TIME_FOREVER, 0);
                return;
            }
            DateLyricsScheduleTicker();
        });
        // arm before resuming the initially suspended source.
        gDateLyricsTickerDeadline = DateLyricsMonotonicTime() + delay;
        dispatch_source_set_timer(gDateLyricsTicker,
            dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), DISPATCH_TIME_FOREVER, 0);
        dispatch_resume(gDateLyricsTicker);
        return;
    }
    gDateLyricsTickerDeadline = DateLyricsMonotonicTime() + delay;
    dispatch_source_set_timer(gDateLyricsTicker,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                              DISPATCH_TIME_FOREVER, 0);
}

static void DateLyricsUpdateWidgetDateView(UIView *widgetSlot);
static _UIAnimatingLabel *DateLyricsFindAnimatingLabel(UIView *view);

// only for systems that never ask for our times. it throws away every picture ios has prepared,
// the clock included, so doing it for each line makes the time jump.
static void DateLyricsRequestAODRefresh(NSString *reason) {
    // the first question can take a few seconds. until then the display still shows the live label.
    if (gDateLyricsAODAsked || DateLyricsMonotonicTime() - gDateLyricsAODBegan < 8.0 || !gDateLyricsAODEnabled || !DateLyricsRenderingActive() || !gDateLyricsAlwaysOnDisplay || ![gDateLyricsBacklightEnvironment respondsToSelector:@selector(invalidateContentForReason:)]) return;
    [gDateLyricsBacklightEnvironment invalidateContentForReason:[@"DateLyrics " stringByAppendingString:reason]];
}

static BOOL DateLyricsForceApplyDateLabel(_UIAnimatingLabel *label);
static BOOL DateLyricsApplyDateLabel(_UIAnimatingLabel *label);
static void DateLyricsRemoveSmallLine(UILabel *label, BOOL moves);
static void DateLyricsRestoreSystemDateLabel(_UIAnimatingLabel *label);
static void DateLyricsInvalidateLabelRenderCache(_UIAnimatingLabel *label);
static BOOL DateLyricsHasRenderableLyricPayload(void);
static const void *kDateLyricsForcedWidgetDateVisibleKey = &kDateLyricsForcedWidgetDateVisibleKey;
static const void *kDateLyricsOriginalHiddenKey = &kDateLyricsOriginalHiddenKey;
static const void *kDateLyricsRestoringStockDateKey = &kDateLyricsRestoringStockDateKey;
static const void *kDateLyricsLabelShowingLyricKey = &kDateLyricsLabelShowingLyricKey;
static const void *kDateLyricsLastRenderedAttrTextKey = &kDateLyricsLastRenderedAttrTextKey;
static const void *kDateLyricsLastRenderedTextKey = &kDateLyricsLastRenderedTextKey;
static const void *kDateLyricsRenderCacheKey = &kDateLyricsRenderCacheKey;
static const void *kDateLyricsAnimatingTransitionKey = &kDateLyricsAnimatingTransitionKey;
static const void *kDateLyricsMarqueeActiveKey = &kDateLyricsMarqueeActiveKey;
static const void *kDateLyricsMarqueeLineIdKey = &kDateLyricsMarqueeLineIdKey;
static const void *kDateLyricsMarqueeSkippedLineIdKey = &kDateLyricsMarqueeSkippedLineIdKey;
static const void *kDateLyricsMarqueeContainerKey = &kDateLyricsMarqueeContainerKey;
static const void *kDateLyricsMarqueeContentLabelKey = &kDateLyricsMarqueeContentLabelKey;
static const void *kDateLyricsMarqueeTrackKey = &kDateLyricsMarqueeTrackKey;
static const void *kDateLyricsMarqueeFrozenKey = &kDateLyricsMarqueeFrozenKey;
static const void *kDateLyricsMarqueeOriginKey = &kDateLyricsMarqueeOriginKey;
static const void *kDateLyricsMarqueeDurationKey = &kDateLyricsMarqueeDurationKey;
static const void *kDateLyricsMarqueeHoldKey = &kDateLyricsMarqueeHoldKey;

static const void *kDateLyricsMarqueeAnchorGenerationKey = &kDateLyricsMarqueeAnchorGenerationKey;
static const void *kDateLyricsTransitionGenerationKey = &kDateLyricsTransitionGenerationKey;
static const void *kDateLyricsOriginalClipsToBoundsKey = &kDateLyricsOriginalClipsToBoundsKey;
static const void *kDateLyricsOriginalFontKey = &kDateLyricsOriginalFontKey;
static const void *kDateLyricsOriginalTextColorKey = &kDateLyricsOriginalTextColorKey;
static const void *kDateLyricsAdlibLineKey = &kDateLyricsAdlibLineKey; // the label shows an ad-lib, which is dimmer
static const void *kDateLyricsOriginalNumberOfLinesKey = &kDateLyricsOriginalNumberOfLinesKey;
static const void *kDateLyricsOriginalAdjustsFontSizeKey = &kDateLyricsOriginalAdjustsFontSizeKey;

static const void *kDateLyricsOriginalLineBreakModeKey = &kDateLyricsOriginalLineBreakModeKey;
static const void *kDateLyricsOriginalAttributedTextKey = &kDateLyricsOriginalAttributedTextKey;
static const void *kDateLyricsOriginalTextKey = &kDateLyricsOriginalTextKey;
// set once on the specific label we drive, so the _uianimatinglabel setter hooks
// can early-out with a single lookup instead of walking the superview chain on
// every text assignment in springboard.
static const void *kDateLyricsIsDateLabelKey = &kDateLyricsIsDateLabelKey;
// weak-boxed cache of the label a date view owns, so we stop re-running a
// recursive subview search on every layout pass.
static const void *kDateLyricsCachedLabelKey = &kDateLyricsCachedLabelKey;
// cached widget host view. widget containers can lay out many times per second;
// retain the positive recursive lookup while the host remains in the subtree.
static const void *kDateLyricsCachedWidgetHostKey = &kDateLyricsCachedWidgetHostKey;
// cached datelyricssplitplan for the line currently on the label.
static const void *kDateLyricsSplitPlanKey = &kDateLyricsSplitPlanKey;
// latched (grow-only) wrap width for the label. see datelyricssplitavailablewidth.
static const void *kDateLyricsSplitWidthKey = &kDateLyricsSplitWidthKey;
static const void *kDateLyricsSplitWindowWidthKey = &kDateLyricsSplitWindowWidthKey;
static const void *kDateLyricsOriginalMinimumScaleKey = &kDateLyricsOriginalMinimumScaleKey;
// frame the label is pinned to for the duration of a line transition.
static const void *kDateLyricsFrozenFrameKey = &kDateLyricsFrozenFrameKey;
static const void *kDateLyricsGlyphCacheKey = &kDateLyricsGlyphCacheKey;
static const void *kDateLyricsProgressSlotPoolKey = &kDateLyricsProgressSlotPoolKey;
static const void *kDateLyricsBreakPictureKey = &kDateLyricsBreakPictureKey;
static const void *kDateLyricsSmallLineKey = &kDateLyricsSmallLineKey;
static const void *kDateLyricsProgressFrozenKey = &kDateLyricsProgressFrozenKey;
static const void *kDateLyricsDisplayMorphKey = &kDateLyricsDisplayMorphKey;
static const void *kDateLyricsMarqueeWakeRejoinKey = &kDateLyricsMarqueeWakeRejoinKey;

static const void *kDateLyricsMarqueeFrozenSettledPhaseKey = &kDateLyricsMarqueeFrozenSettledPhaseKey;
// static copy of the outgoing line. keeping the real label live allows
// syllable colours to update while the line transition is still running.
static const void *kDateLyricsOutgoingSnapshotKey = &kDateLyricsOutgoingSnapshotKey;
// distinguishes our own lyric content writes from springboard's stock date
// updates. the latter must not replace an active lyric during wake/layout.
static const void *kDateLyricsApplyingLyricContentKey = &kDateLyricsApplyingLyricContentKey;

static const void *kDateLyricsMarqueeRunGenerationKey = &kDateLyricsMarqueeRunGenerationKey;

static const NSUInteger kDateLyricsMaxMemoryCacheEntries = 40;
// apple's files need the internet to come back, so keep more of them. scores are rebuilt locally.
static const NSUInteger kDateLyricsMaxAppleFiles = 500, kDateLyricsMaxScoreFiles = 100;

static BOOL DateLyricsIsSpringBoardHost(void) {
    static BOOL isSpringBoard = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *bundleIdentifier = [NSBundle mainBundle].bundleIdentifier;
        NSString *processName = [NSProcessInfo processInfo].processName;
        isSpringBoard = [bundleIdentifier isEqualToString:@"com.apple.springboard"] ||
                        [processName isEqualToString:@"SpringBoard"];
    });
    return isSpringBoard;
}

static BOOL DateLyricsIsMusicHost(void) {
    static BOOL isMusic = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *bundleIdentifier = [NSBundle mainBundle].bundleIdentifier;
        NSString *processName = [NSProcessInfo processInfo].processName;
        isMusic = [bundleIdentifier isEqualToString:@"com.apple.Music"] ||
                  [processName isEqualToString:@"Music"];
    });
    return isMusic;
}

static NSString *gDateLyricsStorefrontCountryCode = nil;
static id gDateLyricsStorefrontController = nil;  // must outlive the async call

static NSString *DateLyricsStorefront(void);
static void DateLyricsProcessNowPlayingClient(MRNowPlayingPlayerClient *client);
static void DateLyricsRefreshStorefront(void) {
    Class cls = NSClassFromString(@"SKCloudServiceController");
    if (!cls) return;
    if (!gDateLyricsStorefrontController) gDateLyricsStorefrontController = [[cls alloc] init];
    [gDateLyricsStorefrontController requestStorefrontCountryCodeWithCompletionHandler:^(NSString *code, NSError *error) {
        NSString *normalized = (code.length == 2) ? code.lowercaseString : nil;
        if (!normalized || !gLyricsQueue) return;
        dispatch_async(gLyricsQueue, ^{
            NSString *used = DateLyricsStorefront();
            gDateLyricsStorefrontCountryCode = normalized;
            if ([normalized isEqualToString:used]) return;
            gLastHandledStoreID = 0;  // force a refetch on the right storefront
            pthread_mutex_lock(&gLyricsCacheMutex);
            [gUnsynchronizedLyricsIDs removeAllObjects]; // "not found" was about the other country
            pthread_mutex_unlock(&gLyricsCacheMutex);
            MRNowPlayingPlayerClient *client = gActivePlayerClient;
            if (!client) return;
            gDateLyricsSelectedStoreID = 0; // ignore the answer to a request already sent to the wrong one
            DateLyricsProcessNowPlayingClient(client);
        });
    }];
}

static NSString *DateLyricsStorefront(void) {
    if (gDateLyricsStorefrontCountryCode.length == 2) return gDateLyricsStorefrontCountryCode;
    NSString *countryCode = [NSLocale currentLocale].countryCode;
    return (countryCode.length == 2) ? countryCode.lowercaseString : @"us";
}

static NSString *DateLyricsPreferredLocale(void) {
    NSString *locale = [NSLocale preferredLanguages].firstObject;
    if (![locale isKindOfClass:NSString.class] || locale.length == 0) return @"en-US";
    return [locale stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]] ?: @"en-US";
}

static NSTimeInterval DateLyricsParseTimeString(NSString *value) {
    if (![value isKindOfClass:NSString.class] || value.length == 0) return 0;
    NSArray<NSString *> *parts = [value componentsSeparatedByString:@":"];
    if (parts.count == 1) return value.doubleValue;
    if (parts.count == 2) return (parts[0].doubleValue * 60.0) + parts[1].doubleValue;
    if (parts.count == 3) return (parts[0].doubleValue * 3600.0) + (parts[1].doubleValue * 60.0) + parts[2].doubleValue;
    return 0;
}


static NSDictionary *DateLyricsMakePayload(NSString *text, NSRange activeRange) {
    if (![text isKindOfClass:NSString.class] || text.length == 0) return nil;
    NSMutableDictionary *payload = [@{ @"text": text } mutableCopy];
    if (activeRange.location != NSNotFound && NSMaxRange(activeRange) <= text.length) {
        payload[@"loc"] = @(activeRange.location);
        payload[@"len"] = @(activeRange.length);
    }

    return payload;
}

static NSDictionary *DateLyricsMakePayloadWithBackgroundRange(NSString *text, NSRange activeRange, NSRange backgroundRange) {
    NSDictionary *basePayload = DateLyricsMakePayload(text, activeRange);
    NSMutableDictionary *payload = nil;
    if (basePayload) {
        payload = [basePayload mutableCopy];
    }
    if (payload.count == 0) return nil;
    if (backgroundRange.location != NSNotFound && NSMaxRange(backgroundRange) <= text.length) {
        payload[@"bgLoc"] = @(backgroundRange.location);
        payload[@"bgLen"] = @(backgroundRange.length);
    }

    return payload;
}

static void DateLyricsSetRangeFields(NSMutableDictionary *payload, NSString *prefix, NSRange range) {
    if (![payload isKindOfClass:NSMutableDictionary.class] || prefix.length == 0) return;

    NSString *locKey = [prefix stringByAppendingString:@"Loc"];
    NSString *lenKey = [prefix stringByAppendingString:@"Len"];
    if (range.location != NSNotFound && range.length > 0) {
        payload[locKey] = @(range.location);
        payload[lenKey] = @(range.length);
    } else {
        [payload removeObjectForKey:locKey];
        [payload removeObjectForKey:lenKey];
    }
}

static NSRange DateLyricsRangeFromPayload(NSDictionary *payload, NSString *prefix, NSUInteger textLength) {
    if (![payload isKindOfClass:NSDictionary.class] || ![prefix isKindOfClass:NSString.class]) return NSMakeRange(NSNotFound, 0);
    NSString *locKey = nil;
    NSString *lenKey = nil;
    if ([prefix isEqualToString:@""]) {
        locKey = @"loc";
        lenKey = @"len";
    } else {
        locKey = [prefix stringByAppendingString:@"Loc"];
        lenKey = [prefix stringByAppendingString:@"Len"];
    }

    NSNumber *locNum = payload[locKey];
    NSNumber *lenNum = payload[lenKey];
    if (![locNum isKindOfClass:NSNumber.class] || ![lenNum isKindOfClass:NSNumber.class]) {
        return NSMakeRange(NSNotFound, 0);
    }

    NSUInteger loc = locNum.unsignedIntegerValue;
    NSUInteger len = lenNum.unsignedIntegerValue;
    NSRange range = NSMakeRange(loc, len);
    if (loc == NSNotFound || len == 0 || NSMaxRange(range) > textLength) {
        return NSMakeRange(NSNotFound, 0);
    }
    return range;
}


static void DateLyricsApplyCurrentLineToAllCoverSheets(void) {
    if (!DateLyricsRenderingActive()) return;
    if (gDateLyricsDateViews) {
        for (CSProminentSubtitleDateView *dateView in gDateLyricsDateViews) {
            if (![dateView isKindOfClass:UIView.class]) continue;
            if (DateLyricsApplyDateLabel(DateLyricsFindAnimatingLabel(dateView))) [dateView setNeedsLayout];
        }
    }
    if (gDateLyricsWidgetSlots) {
        for (UIView *widgetSlot in gDateLyricsWidgetSlots) {
            if (![widgetSlot isKindOfClass:UIView.class]) continue;
            DateLyricsUpdateWidgetDateView(widgetSlot);
        }
    }
}


static NSDictionary *DateLyricsAODPayload(double elapsed);
static double DateLyricsAODNow(void);
static NSDictionary *DateLyricsCurrentRenderablePayload(void) {
    if (gDateLyricsFrameActive) return gDateLyricsFramePayload;
    // while locking, until ios draws its first picture: already show what will be on it.
    // without those pictures nobody would come for the next part, so the line is shown whole then.
    if (gDateLyricsAlwaysOnDisplay && gDateLyricsCurrentPayload && !gDateLyricsCurrentPayload[@"break"] &&
        (gDateLyricsAODAsked || DateLyricsMonotonicTime() - gDateLyricsAODBegan < 8.0)) {
        NSDictionary *next = DateLyricsAODPayload(DateLyricsAODNow());
        if (next[@"part"] && [next[@"lineId"] isEqual:gDateLyricsCurrentPayload[@"lineId"]]) return next;
    }
    return gDateLyricsCurrentPayload;
}

static UIColor *DateLyricsBaseTextColorForLabel(_UIAnimatingLabel *label) {
    // _uianimatinglabel can adopt the first foreground colour from an
    // attributed string as its textcolor. a fully-dim incoming lyric would
    // therefore poison the base colour for every later syllable on that line.
    // always derive filled/dimmed colours from the stock colour captured before
    // datelyrics first took ownership of the label.
    UIColor *textColor = objc_getAssociatedObject(label, kDateLyricsOriginalTextColorKey);
    if (![textColor isKindOfClass:UIColor.class]) textColor = label.textColor;
    if (![textColor isKindOfClass:UIColor.class]) textColor = UIColor.whiteColor;
    if ([textColor respondsToSelector:@selector(resolvedColorWithTraitCollection:)]) {
        textColor = [textColor resolvedColorWithTraitCollection:label.traitCollection];
    }
    if ([objc_getAssociatedObject(label, kDateLyricsAdlibLineKey) boolValue])
        textColor = [textColor colorWithAlphaComponent:CGColorGetAlpha(textColor.CGColor) * DateLyricsAdlibAlpha];
    return textColor;
}


// the same letters in another colour. dim ones stay dim and clear ones clear.
static NSAttributedString *DateLyricsRecolored(NSAttributedString *letters, UIColor *color) {
    NSMutableAttributedString *result = [letters mutableCopy];
    CGFloat full = CGColorGetAlpha(color.CGColor);
    [letters enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(0, letters.length) options:0
                     usingBlock:^(UIColor *old, NSRange range, __unused BOOL *stop) {
        CGFloat alpha = old ? CGColorGetAlpha(old.CGColor) : full;
        BOOL dim = alpha < full - 0.01;
        [result addAttribute:NSForegroundColorAttributeName value:dim ? [color colorWithAlphaComponent:alpha] : color range:range];
    }];
    return result;
}

static void DateLyricsApplyLabelContent(_UIAnimatingLabel *label, NSString *displayText, NSAttributedString *attrDisplayText, BOOL layoutNeeded) {
    if (![label isKindOfClass:UILabel.class]) return;

    NSAttributedString *content = attrDisplayText;
    if (!content) {
        UIColor *textColor = DateLyricsBaseTextColorForLabel(label);
        NSMutableAttributedString *cleanStr = [[NSMutableAttributedString alloc] initWithString:displayText ?: @""];
        [cleanStr addAttribute:NSStrokeWidthAttributeName value:@0 range:NSMakeRange(0, cleanStr.length)];
        [cleanStr addAttribute:NSForegroundColorAttributeName value:textColor range:NSMakeRange(0, cleanStr.length)];
        content = cleanStr;
    }
    // equal letters can still carry the old karaoke colours. aod needs the
    // clean, fully filled attributes even when its current line stays the same.
    if ([label.attributedText isEqualToAttributedString:content]) return;

    BOOL wasApplying = [objc_getAssociatedObject(label, kDateLyricsApplyingLyricContentKey) boolValue];
    objc_setAssociatedObject(label, kDateLyricsApplyingLyricContentKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    label.attributedText = content;

    objc_setAssociatedObject(label, kDateLyricsApplyingLyricContentKey, @(wasApplying), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    [label setNeedsDisplay];
    if (layoutNeeded) {
        [label setNeedsLayout];
    }
}

static UIFont *DateLyricsConfiguredFontForLabel(_UIAnimatingLabel *label) {
    UIFont *originalFont = objc_getAssociatedObject(label, kDateLyricsOriginalFontKey);
    UIFont *baseFont = originalFont ?: label.font ?: [UIFont systemFontOfSize:34.0 weight:UIFontWeightSemibold];
    if (!gDateLyricsUseCustomFont || gDateLyricsCustomFontName.length == 0) {
        return baseFont;
    }

    UIFont *customFont = [UIFont fontWithName:gDateLyricsCustomFontName size:baseFont.pointSize];
    return customFont ?: baseFont;
}

static CGFloat DateLyricsMeasuredLineWidth(NSString *text, UIFont *font) {
    if (![text isKindOfClass:NSString.class] || text.length == 0 || ![font isKindOfClass:UIFont.class]) return 0.0;
    NSString *measureText = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (measureText.length == 0) return 0.0;

    CGRect rect = [measureText boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)
                                            options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                         attributes:@{ NSFontAttributeName: font }
                                            context:nil];
    return ceil(CGRectGetWidth(rect));
}

// only complete, balanced groups are annotations. a regex cannot handle nested
// groups, and an unmatched opener must not hide the rest of a lyric or title.
static NSArray<NSValue *> *DateLyricsBracketedRanges(NSString *text, BOOL includeBraces) {
    NSMutableArray<NSNumber *> *stack = [NSMutableArray array];
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
    for (NSUInteger index = 0; index < text.length; index++) {
        unichar character = [text characterAtIndex:index];
        // chinese, japanese and korean lyrics write the same marks at full width.
        if (character >= 0xFF08 && character <= 0xFF5D && strchr("()[]{}", character - 0xFEE0)) character -= 0xFEE0;
        if (character == '(' || character == '[' || (includeBraces && character == '{')) {
            [stack addObject:@(index)];
            continue;
        }
        unichar opener = character == ')' ? '(' : character == ']' ? '[' : (includeBraces && character == '}') ? '{' : 0;
        if (opener == 0 || stack.count == 0) continue;
        NSUInteger start = stack.lastObject.unsignedIntegerValue;
        unichar opened = [text characterAtIndex:start];
        if (opened != opener && opened != opener + 0xFEE0) {
            [stack removeAllObjects];
            continue;
        }
        [stack removeLastObject];
        if (stack.count == 0) [ranges addObject:[NSValue valueWithRange:NSMakeRange(start, index - start + 1)]];
    }
    return ranges;
}

static NSString *DateLyricsCollapseWhitespace(NSString *text) {
    static NSRegularExpression *spaces;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        spaces = [NSRegularExpression regularExpressionWithPattern:@"\\s+" options:0 error:nil];
    });
    NSString *collapsed = [spaces stringByReplacingMatchesInString:text options:0
        range:NSMakeRange(0, text.length) withTemplate:@" "];
    return [collapsed stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *DateLyricsTextExcludingIndexes(NSString *text, NSRange range, NSIndexSet *excluded) {
    NSMutableString *result = [NSMutableString string];
    __block NSUInteger cursor = range.location;
    [excluded enumerateRangesInRange:range options:0 usingBlock:^(NSRange removed, __unused BOOL *stop) {
        [result appendString:[text substringWithRange:NSMakeRange(cursor, removed.location - cursor)]];
        cursor = NSMaxRange(removed);
    }];
    [result appendString:[text substringWithRange:NSMakeRange(cursor, NSMaxRange(range) - cursor)]];
    return result;
}

// the letters of the ad-libs of a line: background words and everything in brackets.
static NSIndexSet *DateLyricsAdlibLetters(DateLyricsTimedLine *line, NSString **sourceOut) {
    NSMutableString *source = [NSMutableString string];
    NSMutableIndexSet *letters = [NSMutableIndexSet indexSet];
    for (DateLyricsTimedWord *word in line.words) {
        [source appendString:word.separatorBefore ?: @""];
        if (word.isBackground) [letters addIndexesInRange:NSMakeRange(source.length, word.text.length)];
        [source appendString:word.text ?: @""];
    }
    if (line.words.count == 0) [source appendString:line.text ?: @""];
    for (NSValue *value in DateLyricsBracketedRanges(source, NO)) [letters addIndexesInRange:value.rangeValue];
    if (sourceOut) *sourceOut = source;
    return letters;
}

static DateLyricsTimedLine *DateLyricsComputeFilteredLine(DateLyricsTimedLine *origLine) {
    if (!origLine) return nil;
    if (gDateLyricsShowAdlibs || origLine.whole) return origLine;

    NSString *source = nil;
    NSIndexSet *excluded = DateLyricsAdlibLetters(origLine, &source);
    if (excluded.count == 0) return origLine;

    DateLyricsTimedLine *filteredLine = [DateLyricsTimedLine new];
    filteredLine.begin = origLine.begin;
    filteredLine.end = origLine.end;
    if (origLine.words.count == 0) {
        filteredLine.text = DateLyricsCollapseWhitespace(DateLyricsTextExcludingIndexes(source, NSMakeRange(0, source.length), excluded));
        filteredLine.words = @[];
        return filteredLine.text.length > 0 ? filteredLine : nil;
    }
    NSMutableArray<DateLyricsTimedWord *> *filteredWords = [NSMutableArray array];
    NSMutableString *newText = [NSMutableString string];
    NSMutableString *pendingSeparator = [NSMutableString string];
    NSUInteger cursor = 0;
    for (DateLyricsTimedWord *word in origLine.words) {
        NSRange separatorRange = NSMakeRange(cursor, word.separatorBefore.length);
        cursor = NSMaxRange(separatorRange);
        NSRange wordRange = NSMakeRange(cursor, word.text.length);
        cursor = NSMaxRange(wordRange);
        [pendingSeparator appendString:DateLyricsTextExcludingIndexes(source, separatorRange, excluded)];
        if (word.isBackground) continue;
        NSString *wordText = DateLyricsTextExcludingIndexes(source, wordRange, excluded);
        if (wordText.length == 0) continue;
        DateLyricsTimedWord *newWord = [DateLyricsTimedWord new];
        newWord.begin = word.begin;
        newWord.end = word.end;
        newWord.text = wordText;
        if (filteredWords.count == 0) {
            NSUInteger start = 0;
            while (start < pendingSeparator.length && [NSCharacterSet.whitespaceAndNewlineCharacterSet characterIsMember:[pendingSeparator characterAtIndex:start]]) start++;
            newWord.separatorBefore = [pendingSeparator substringFromIndex:start];
        } else {
            BOOL onlyWhitespace = [pendingSeparator stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length == 0;
            newWord.separatorBefore = onlyWhitespace && pendingSeparator.length > 0 ? @" " : [pendingSeparator copy];
        }
        [pendingSeparator setString:@""];
        [filteredWords addObject:newWord];
        [newText appendString:newWord.separatorBefore];
        [newText appendString:newWord.text];
    }
    NSString *tail = [pendingSeparator stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (tail.length > 0 && filteredWords.count > 0) {
        filteredWords.lastObject.text = [filteredWords.lastObject.text stringByAppendingString:tail];
        [newText appendString:tail];
    }
    if ([newText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length == 0 || filteredWords.count == 0) return nil;
    filteredLine.words = filteredWords;
    filteredLine.text = newText;
    filteredLine.begin = filteredWords.firstObject.begin;
    filteredLine.end = filteredWords.lastObject.end;
    DateLyricsAssignCharacterRanges(filteredLine);
    return filteredLine;
}

// scores are immutable after loading. cache the filtered result because line
// selection visits it on every tick; changing showadlibs invalidates the cache.
// store an identity flag instead of retaining the original line through itself.
static DateLyricsTimedLine *DateLyricsGetFilteredLine(DateLyricsTimedLine *origLine) {
    if (!origLine || (origLine.isBreak && !gDateLyricsBreakDots)) return nil;
    if (origLine.amlCachedFilteredValid && origLine.amlCachedFilteredAdlibs == gDateLyricsShowAdlibs) {
        return origLine.amlCachedFilteredReturnsOriginal ? origLine : origLine.amlCachedFiltered;
    }

    DateLyricsTimedLine *filtered = DateLyricsComputeFilteredLine(origLine);
    BOOL returnsOriginal = filtered == origLine;
    origLine.amlCachedFiltered = returnsOriginal ? nil : filtered;
    origLine.amlCachedFilteredReturnsOriginal = returnsOriginal;
    origLine.amlCachedFilteredAdlibs = gDateLyricsShowAdlibs;
    origLine.amlCachedFilteredValid = YES;
    return filtered;
}

static NSString *DateLyricsStripParentheses(NSString *text) {
    if (!text) return nil;
    if (gDateLyricsShowAdlibs) return text;
    NSArray<NSValue *> *ranges = DateLyricsBracketedRanges(text, NO);
    if (!ranges.count) return text; // every letter as it is, or the line would not be found again
    NSMutableString *stripped = [text mutableCopy];
    for (NSValue *value in ranges.reverseObjectEnumerator) {
        [stripped deleteCharactersInRange:value.rangeValue];
    }
    [stripped setString:DateLyricsCollapseWhitespace(stripped)];
    return stripped.length > 0 ? stripped : nil;
}

// latch a stable wrapping width: labels and date views shrink with their text.
// only allow growth (such as a wider host) so short segments cannot trigger
// repeated rewraps. a conservative width may split a line earlier. turning the
// phone starts over, because the sideways date slot is much narrower.
static CGFloat DateLyricsSplitAvailableWidth(UILabel *label) {
    CGFloat screenWidth = [UIScreen mainScreen].bounds.size.width;

    // only the date view is latched. a bogus reading from some other ancestor could
    // poison the latch permanently, and since the latch never shrinks, too wide
    // would mean lines silently stop splitting at all.
    CGFloat measured = 0.0;
    Class dateClass = NSClassFromString(@"CSProminentSubtitleDateView");
    if (dateClass) {
        UIView *view = label.superview;
        while ([view isKindOfClass:UIView.class]) {
            if ([view isKindOfClass:dateClass]) {
                measured = CGRectGetWidth(view.bounds);
                break;
            }
            view = view.superview;
        }
    }

    if (measured > 1.0) {
        if (measured > screenWidth) measured = screenWidth;
        CGFloat windowWidth = CGRectGetWidth(label.window.bounds);
        if (windowWidth > 1.0 && fabs([objc_getAssociatedObject(label, kDateLyricsSplitWindowWidthKey) doubleValue] - windowWidth) > 0.5) {
            objc_setAssociatedObject(label, kDateLyricsSplitWindowWidthKey, @(windowWidth), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(label, kDateLyricsSplitWidthKey, nil, OBJC_ASSOCIATION_ASSIGN);
        }
        NSNumber *latched = objc_getAssociatedObject(label, kDateLyricsSplitWidthKey);
        CGFloat width = latched ? (CGFloat)latched.doubleValue : 0.0;
        if (measured > width + 0.5) {
            width = measured;
            objc_setAssociatedObject(label, kDateLyricsSplitWidthKey, @(width), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (width > 1.0) return width;
    }

    // date view not found yet (label not installed, or class renamed on a newer os).
    // fall back without latching so a transient bad value is not made permanent.
    NSNumber *latched = objc_getAssociatedObject(label, kDateLyricsSplitWidthKey);
    if (latched.doubleValue > 1.0) return (CGFloat)latched.doubleValue;
    return screenWidth - 60.0;
}

// every place where a line can be broken, and its end.
static NSArray<NSNumber *> *DateLyricsLineBreaks(NSString *text) {
    // break after the last space between two words, so an opening quote or bracket stays
    // with its word. scripts without spaces break where the next word starts.
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSMutableArray<NSNumber *> *breaks = [NSMutableArray array];
    __block NSUInteger previousEnd = NSNotFound;
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                             options:NSStringEnumerationByWords
                          usingBlock:^(__unused NSString *substring, NSRange substringRange, __unused NSRange enclosingRange, __unused BOOL *stop) {
        if (previousEnd != NSNotFound) {
            NSRange space = [text rangeOfCharacterFromSet:whitespace options:NSBackwardsSearch
                range:NSMakeRange(previousEnd, substringRange.location - previousEnd)];
            NSUInteger place = space.location == NSNotFound ? substringRange.location : NSMaxRange(space);
            while (space.location == NSNotFound && place > previousEnd && [@"「『（【《〈〔［｛“‘([{" rangeOfString:[text substringWithRange:NSMakeRange(place - 1, 1)]].length) place--;
            [breaks addObject:@(place)];
        }
        previousEnd = NSMaxRange(substringRange);
    }];
    [breaks addObject:@(text.length)];
    return breaks;
}

// greedy word wrap. returns nil when the text fits on one line or cannot be split
// (a single word wider than the available width).
static NSArray<NSValue *> *DateLyricsComputeSegments(NSString *text, UIFont *font, CGFloat maxWidth) {
    if (DateLyricsMeasuredLineWidth(text, font) <= maxWidth) return nil;
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSArray<NSNumber *> *breaks = DateLyricsLineBreaks(text);
    if (breaks.count < 2) return nil;

    // measure up to each break, punctuation included, and keep the last one that fits.
    NSMutableArray<NSValue *> *segmentRanges = [NSMutableArray array];
    NSUInteger segmentStart = 0, lastFit = 0;
    for (NSNumber *value in breaks) {
        NSUInteger end = value.unsignedIntegerValue;
        NSString *candidate = [text substringWithRange:NSMakeRange(segmentStart, end - segmentStart)];
        if (DateLyricsMeasuredLineWidth(candidate, font) <= maxWidth) { lastFit = end; continue; }
        if (lastFit <= segmentStart) return nil;
        [segmentRanges addObject:[NSValue valueWithRange:NSMakeRange(segmentStart, lastFit - segmentStart)]];
        segmentStart = lastFit;
        candidate = [text substringWithRange:NSMakeRange(segmentStart, end - segmentStart)];
        if (DateLyricsMeasuredLineWidth(candidate, font) > maxWidth) return nil;
        lastFit = end;
    }
    [segmentRanges addObject:[NSValue valueWithRange:NSMakeRange(segmentStart, text.length - segmentStart)]];
    if (segmentRanges.count < 2) return nil;

    // segments break at the *start* of the next word, so every one but the last
    // carries a trailing space ("break down the door like a "), which throws the
    // centring off by a space width. only the length shrinks, never the location,
    // so highlight offsets, measured from range.location, are unaffected.
    NSMutableArray<NSValue *> *trimmed = [NSMutableArray arrayWithCapacity:segmentRanges.count];
    for (NSValue *value in segmentRanges) {
        NSRange range = value.rangeValue;
        while (range.length > 0 && [whitespace characterIsMember:[text characterAtIndex:NSMaxRange(range) - 1]]) {
            range.length -= 1;
        }
        if (range.length > 0) [trimmed addObject:[NSValue valueWithRange:range]];
    }
    if (trimmed.count < 2) return nil;

    return trimmed;
}

static NSDictionary *DateLyricsSplitPayloadForLabel(NSDictionary *payload, UILabel *label, UIFont *baseFont) {
    if (gDateLyricsAlwaysOnDisplay || !(gDateLyricsSplitLongLines || [payload[@"small"] boolValue])) return nil;
    // artificial segments follow syllable focus. a line-synced-only score has
    // no word focus to choose the active segment, so keep it as one line and
    // let uilabel scale down to the configured minimum, then truncate its tail.
    if (![payload[@"wordTimed"] boolValue]) return nil;

    NSString *text = payload[@"text"];
    if (![text isKindOfClass:NSString.class] || text.length == 0) return nil;

    UIFont *measureFont = [baseFont isKindOfClass:UIFont.class] ? baseFont : nil;
    if (!measureFont) return nil;

    CGFloat maxWidth = DateLyricsSplitAvailableWidth(label);
    if (maxWidth <= 1.0) return nil;
    if ([payload[@"small"] boolValue]) maxWidth /= DateLyricsAdlibShrink; // its letters are made that much larger

    id lineId = payload[@"lineId"];
    NSString *fontKey = [NSString stringWithFormat:@"%@|%.2f", measureFont.fontName, measureFont.pointSize];

    // the segmentation is computed once per line and then reused verbatim for the
    // rest of that line. recomputing it every syllable tick meant any jitter in the
    // measured width silently produced a different set of segments mid-line, which
    // read as a spurious line change and fired another transition.
    DateLyricsSplitPlan *plan = objc_getAssociatedObject(label, kDateLyricsSplitPlanKey);
    NSInteger trackId = [gDateLyricsLocalAnchor[@"trackId"] integerValue];
    BOOL planMatches = plan
        && [plan.text isEqualToString:text]
        && [plan.fontKey isEqualToString:fontKey]
        && plan.trackId == trackId
        && fabs(plan.width - maxWidth) < 0.5
        && (plan.lineId == lineId || [plan.lineId isEqual:lineId]);

    if (!planMatches) {
        plan = [DateLyricsSplitPlan new];
        plan.text = text;
        plan.lineId = lineId;
        plan.trackId = trackId;
        plan.width = maxWidth;
        plan.fontKey = fontKey;
        plan.segments = DateLyricsComputeSegments(text, measureFont, maxWidth);
        plan.lastIndex = 0;
        objc_setAssociatedObject(label, kDateLyricsSplitPlanKey, plan, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // segments == nil is a cached "this line does not need splitting", so we do not
    // re-measure it on every tick either.
    NSArray<NSValue *> *segmentRanges = plan.segments;
    if (segmentRanges.count < 2) return nil;

    NSRange highlightRange = DateLyricsRangeFromPayload(payload, @"", text.length);
    NSRange backgroundRange = DateLyricsRangeFromPayload(payload, @"bg", text.length);
    NSRange focusRange = DateLyricsRangeFromPayload(payload, @"focus", text.length);
    NSRange focusBackgroundRange = DateLyricsRangeFromPayload(payload, @"focusBg", text.length);

    NSUInteger targetIndex = plan.lastIndex;
    for (NSUInteger idx = 0; idx < segmentRanges.count; idx++) {
        NSRange segmentRange = [segmentRanges[idx] rangeValue];
        BOOL containsHighlight = focusRange.location != NSNotFound && NSIntersectionRange(segmentRange, focusRange).length > 0;
        BOOL containsBackground = focusBackgroundRange.location != NSNotFound && NSIntersectionRange(segmentRange, focusBackgroundRange).length > 0;
        if (containsHighlight || containsBackground) {
            targetIndex = idx;
            break;
        }
    }

    // keep the split segment monotonic through word-timing gaps.
    // allow a real backward seek to select an earlier segment; before the
    // first word, segment zero is the only unambiguous choice.
    if (gDateLyricsLastResolutionWasBackwardSeek &&
        focusRange.location == NSNotFound && focusBackgroundRange.location == NSNotFound) {
        targetIndex = 0;
    } else if (!gDateLyricsLastResolutionWasBackwardSeek && targetIndex < plan.lastIndex) {
        targetIndex = plan.lastIndex;
    }
    if (targetIndex >= segmentRanges.count) targetIndex = segmentRanges.count - 1;
    plan.lastIndex = targetIndex;

    NSRange targetRange = [segmentRanges[targetIndex] rangeValue];
    NSString *segmentText = [text substringWithRange:targetRange];
    if (segmentText.length == 0) return nil;

    NSMutableDictionary *splitPayload = [payload mutableCopy];
    splitPayload[@"text"] = segmentText;
    splitPayload[@"splitApplied"] = @YES;
    // each segment is presented as its own line, so give it its own identity.
    // line-change detection otherwise falls back to comparing the rendered text,
    // which treats two consecutive segments with identical wording (a repeated
    // "na na na") as unchanged and skips the transition between them.
    splitPayload[@"lineId"] = [NSString stringWithFormat:@"%@#%lu", lineId ?: @"", (unsigned long)targetIndex];

    if (highlightRange.location != NSNotFound) {
        NSRange intersection = NSIntersectionRange(targetRange, highlightRange);
        if (intersection.length > 0) {
            splitPayload[@"loc"] = @(intersection.location - targetRange.location);
            splitPayload[@"len"] = @(intersection.length);
        } else {
            [splitPayload removeObjectForKey:@"loc"];
            [splitPayload removeObjectForKey:@"len"];
        }
    }

    if (backgroundRange.location != NSNotFound) {
        NSRange intersection = NSIntersectionRange(targetRange, backgroundRange);
        if (intersection.length > 0) {
            splitPayload[@"bgLoc"] = @(intersection.location - targetRange.location);
            splitPayload[@"bgLen"] = @(intersection.length);
        } else {
            [splitPayload removeObjectForKey:@"bgLoc"];
            [splitPayload removeObjectForKey:@"bgLen"];
        }
    }

    NSRange completedRange = DateLyricsRangeFromPayload(payload, @"completed", text.length);
    if (completedRange.location != NSNotFound) {
        NSRange intersection = NSIntersectionRange(targetRange, completedRange);
        if (intersection.length > 0) {
            splitPayload[@"completedLoc"] = @(intersection.location - targetRange.location);
            splitPayload[@"completedLen"] = @(intersection.length);
        } else {
            [splitPayload removeObjectForKey:@"completedLoc"];
            [splitPayload removeObjectForKey:@"completedLen"];
        }
    }

    NSRange progressRange = DateLyricsRangeFromPayload(payload, @"progress", text.length);
    if (progressRange.location != NSNotFound) {
        NSRange intersection = NSIntersectionRange(targetRange, progressRange);
        if (intersection.length > 0) {
            splitPayload[@"progressLoc"] = @(intersection.location - targetRange.location);
            splitPayload[@"progressLen"] = @(intersection.length);
        } else {
            [splitPayload removeObjectForKey:@"progressLoc"];
            [splitPayload removeObjectForKey:@"progressLen"];
            splitPayload[@"progressActive"] = @NO;
        }
    }

    NSArray *completedRanges = payload[@"completedRanges"];
    if ([completedRanges isKindOfClass:NSArray.class]) {
        NSMutableArray *remapped = [NSMutableArray array];
        for (NSDictionary *entry in completedRanges) {
            NSRange sourceRange = NSMakeRange([entry[@"loc"] unsignedIntegerValue], [entry[@"len"] unsignedIntegerValue]);
            NSRange intersection = NSIntersectionRange(targetRange, sourceRange);
            if (intersection.length > 0) {
                NSMutableDictionary *mapped = [entry mutableCopy];
                mapped[@"loc"] = @(intersection.location - targetRange.location);
                mapped[@"len"] = @(intersection.length);
                [remapped addObject:mapped];
            }
        }
        splitPayload[@"completedRanges"] = remapped;
    }

    NSDictionary *sweep = payload[@"sweep"];
    if (sweep) {
        NSRange intersection = NSIntersectionRange(targetRange, NSMakeRange([sweep[@"loc"] unsignedIntegerValue], [sweep[@"len"] unsignedIntegerValue]));
        NSMutableDictionary *mapped = [sweep mutableCopy];
        mapped[@"loc"] = @(intersection.location - targetRange.location);
        mapped[@"len"] = @(intersection.length);
        splitPayload[@"sweep"] = intersection.length > 0 ? mapped : nil;
        splitPayload[@"units"] = DateLyricsSungUnitsInRange(payload[@"units"], targetRange);
        if (payload[@"sweeps"]) {
            splitPayload[@"sweeps"] = DateLyricsSungSweepsInUnits(payload[@"sweeps"], splitPayload[@"units"]);
            splitPayload[@"sweep"] = [splitPayload[@"sweeps"] firstObject];
        }
    }

    NSArray *progressSegments = payload[@"progressSegments"];
    if ([progressSegments isKindOfClass:NSArray.class]) {
        NSMutableArray *remapped = [NSMutableArray array];
        for (NSDictionary *entry in progressSegments) {
            NSRange sourceRange = NSMakeRange([entry[@"loc"] unsignedIntegerValue], [entry[@"len"] unsignedIntegerValue]);
            NSRange intersection = NSIntersectionRange(targetRange, sourceRange);
            if (intersection.length > 0) {
                NSMutableDictionary *mapped = [entry mutableCopy];
                mapped[@"loc"] = @(intersection.location - targetRange.location);
                mapped[@"len"] = @(intersection.length);
                [remapped addObject:mapped];
            }
        }
        splitPayload[@"progressSegments"] = remapped;
    }

    return splitPayload;
}

static NSDictionary *DateLyricsPayloadByApplyingLowercaseSafely(NSDictionary *payload) {
    NSString *text = payload[@"text"];
    if (![text isKindOfClass:NSString.class]) return payload;
    // the turkish dotted capital i turns into two characters, which would move every
    // highlight range after it. a plain i keeps the length.
    NSString *lowercase = [text stringByReplacingOccurrencesOfString:@"\u0130" withString:@"i"].lowercaseString;
    if ([lowercase isEqualToString:text] || lowercase.length != text.length) {
        return payload;
    }
    NSMutableDictionary *result = [payload mutableCopy];
    result[@"text"] = lowercase;
    return result;
}

@interface DateLyricsProgressOverlaySlot : NSObject
@property (nonatomic, strong) UILabel *overlayLabel;
@property (nonatomic, strong) CAGradientLayer *maskLayer;
@property (nonatomic, copy) NSString *lane;
@property (nonatomic, assign) NSUInteger laneIndex;
@property (nonatomic, copy) NSString *segmentIdentity;
@property (nonatomic, copy) NSString *litText;
@property (nonatomic, assign) NSRange litRange;
@property (nonatomic, strong) UIColor *litColor;
@property (nonatomic, weak) UIView *renderTarget;
@property (nonatomic, assign) BOOL inUse;
@property (nonatomic, strong) DateLyricsSungLine *sungLine; // the overlay is plain colour then, seen through its letters
@end

@implementation DateLyricsProgressOverlaySlot
@end

// while the letters of a line move on their own, the label's own ones are clear.
static const void *kDateLyricsHiddenLettersKey = &kDateLyricsHiddenLettersKey;
static const void *kDateLyricsSungLineIdKey = &kDateLyricsSungLineIdKey;
static NSAttributedString *DateLyricsClearText(NSString *text);

static BOOL DateLyricsLettersAreHidden(UILabel *label) {
    NSAttributedString *real = objc_getAssociatedObject(label, kDateLyricsHiddenLettersKey), *now = real ? label.attributedText : nil;
    if (!now.length || ![now.string isEqualToString:real.string]) return NO;
    UIColor *color = [now attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
    return color && CGColorGetAlpha(color.CGColor) < 0.01;
}

static NSAttributedString *DateLyricsLetters(UILabel *label) {
    return DateLyricsLettersAreHidden(label) ? objc_getAssociatedObject(label, kDateLyricsHiddenLettersKey) : label.attributedText;
}

static void DateLyricsSetLetters(UILabel *label, NSAttributedString *letters) {
    id wasApplying = objc_getAssociatedObject(label, kDateLyricsApplyingLyricContentKey);
    objc_setAssociatedObject(label, kDateLyricsApplyingLyricContentKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    label.attributedText = letters;
    objc_setAssociatedObject(label, kDateLyricsApplyingLyricContentKey, wasApplying, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void DateLyricsHideLetters(UILabel *label) {
    if (DateLyricsLettersAreHidden(label) || !label.attributedText.length) return;
    NSAttributedString *real = [label.attributedText copy];
    NSMutableAttributedString *clear = [real mutableCopy];
    [clear addAttribute:NSForegroundColorAttributeName value:UIColor.clearColor range:NSMakeRange(0, clear.length)];
    objc_setAssociatedObject(label, kDateLyricsHiddenLettersKey, real, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    DateLyricsSetLetters(label, clear);
}

static void DateLyricsShowLetters(UILabel *label) {
    if (DateLyricsLettersAreHidden(label)) DateLyricsSetLetters(label, objc_getAssociatedObject(label, kDateLyricsHiddenLettersKey));
    objc_setAssociatedObject(label, kDateLyricsHiddenLettersKey, nil, OBJC_ASSOCIATION_ASSIGN);
}

static DateLyricsSungLine *DateLyricsSungLineForLabel(UILabel *owner) {
    for (DateLyricsProgressOverlaySlot *slot in objc_getAssociatedObject(owner, kDateLyricsProgressSlotPoolKey))
        if (slot.sungLine) return slot.sungLine;
    return nil;
}

static void DateLyricsRemoveProgressOverlay(UILabel *label) {
    id pool = objc_getAssociatedObject(label, kDateLyricsProgressSlotPoolKey);
    if ([pool isKindOfClass:NSArray.class]) {
        for (id item in pool) {
            if (![item isKindOfClass:DateLyricsProgressOverlaySlot.class]) continue;
            DateLyricsProgressOverlaySlot *slot = item;
            CAGradientLayer *mask = slot.maskLayer;
            UILabel *overlay = slot.overlayLabel;
            if (slot.sungLine) {
                [slot.sungLine removeFromSuperview];
                slot.sungLine = nil;
                if ([slot.renderTarget isKindOfClass:UILabel.class]) DateLyricsShowLetters((UILabel *)slot.renderTarget);
            }
            if ([mask isKindOfClass:CAGradientLayer.class]) [mask removeAllAnimations];
            if ([overlay isKindOfClass:UIView.class]) {
                [overlay.layer removeAllAnimations];
                overlay.layer.mask = nil;
                [overlay removeFromSuperview];
            }
            slot.segmentIdentity = nil;
            slot.renderTarget = nil;
            slot.inUse = NO;
            slot.overlayLabel = nil;
            slot.maskLayer = nil;
        }
    }
    objc_setAssociatedObject(label, kDateLyricsProgressSlotPoolKey, nil, OBJC_ASSOCIATION_ASSIGN);
}


@interface DateLyricsGlyphLayoutCache : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, assign) CGSize boundsSize;
@property (nonatomic, assign) NSTextAlignment alignment;
@property (nonatomic, assign) NSLineBreakMode lineBreakMode;
@property (nonatomic, strong) NSTextStorage *textStorage;
@property (nonatomic, strong) NSLayoutManager *layoutManager;
@property (nonatomic, strong) NSTextContainer *textContainer;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSValue *> *rects;
@end
@implementation DateLyricsGlyphLayoutCache
@end

static CGRect DateLyricsProgressGlyphRect(NSString *text, UIFont *font, NSRange range, UILabel *label) {
    if (range.location == NSNotFound || range.length == 0 || range.location + range.length > text.length) return CGRectZero;

    DateLyricsGlyphLayoutCache *cache = objc_getAssociatedObject(label, kDateLyricsGlyphCacheKey);
    BOOL match = cache != nil &&
                 [cache.text isEqualToString:text] &&
                 [cache.font isEqual:font] &&
                 CGSizeEqualToSize(cache.boundsSize, label.bounds.size) &&
                 cache.alignment == label.textAlignment &&
                 cache.lineBreakMode == label.lineBreakMode;

    if (!match) {
        cache = [DateLyricsGlyphLayoutCache new];
        cache.text = [text copy];
        cache.font = font;
        cache.boundsSize = label.bounds.size;
        cache.alignment = label.textAlignment;
        cache.lineBreakMode = label.lineBreakMode;
        cache.rects = [NSMutableDictionary dictionary];

        NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
        paragraph.alignment = label.textAlignment;
        paragraph.lineBreakMode = label.lineBreakMode;
        cache.textStorage = [[NSTextStorage alloc] initWithString:text attributes:@{
            NSFontAttributeName: font,
            NSParagraphStyleAttributeName: paragraph
        }];
        cache.layoutManager = [NSLayoutManager new];
        cache.textContainer = [[NSTextContainer alloc] initWithSize:label.bounds.size];
        cache.textContainer.lineFragmentPadding = 0.0;
        cache.textContainer.maximumNumberOfLines = 1;
        cache.textContainer.lineBreakMode = label.lineBreakMode;

        [cache.layoutManager addTextContainer:cache.textContainer];
        [cache.textStorage addLayoutManager:cache.layoutManager];

        objc_setAssociatedObject(label, kDateLyricsGlyphCacheKey, cache, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    NSString *rangeKey = NSStringFromRange(range);
    NSValue *cachedValue = cache.rects[rangeKey];
    if (cachedValue) {
        return [cachedValue CGRectValue];
    }

    NSRange glyphRange = [cache.layoutManager glyphRangeForCharacterRange:range actualCharacterRange:NULL];
    CGRect rect = [cache.layoutManager boundingRectForGlyphRange:glyphRange inTextContainer:cache.textContainer];
    cache.rects[rangeKey] = [NSValue valueWithCGRect:rect];
    return rect;
}


static void DateLyricsHideProgressOverlays(UILabel *ownerLabel) {
    if (DateLyricsSungLineForLabel(ownerLabel)) {
        DateLyricsRemoveProgressOverlay(ownerLabel);
        objc_setAssociatedObject(ownerLabel, kDateLyricsSungLineIdKey, nil, OBJC_ASSOCIATION_ASSIGN);
        return;
    }
    NSMutableArray<DateLyricsProgressOverlaySlot *> *pool = objc_getAssociatedObject(ownerLabel, kDateLyricsProgressSlotPoolKey);
    for (DateLyricsProgressOverlaySlot *slot in pool) {
        slot.inUse = NO;
        slot.overlayLabel.hidden = YES;
    }
}

#pragma mark - breaks that follow the music

static NSHashTable<CALayer *> *gDateLyricsBreakPictures = nil;
static BOOL gDateLyricsMusicWanted = NO;      // the player was asked to tell how loud the song is
static BOOL gDateLyricsMusicChecking = NO;
static BOOL gDateLyricsMusicSilent = NO;
static NSTimeInterval gDateLyricsMusicHeardAt = 0;

// only a picture that moves on a lit lock screen needs to know.
static BOOL DateLyricsMusicIsNeeded(void) {
    if (!gDateLyricsEnabled || !DateLyricsRenderingActive() || gDateLyricsAlwaysOnDisplay || gDateLyricsScrubbing ||
        [gDateLyricsLocalAnchor[@"rate"] doubleValue] <= 0.0) return NO;
    for (CALayer *picture in gDateLyricsBreakPictures)
        if (picture.superlayer && [[picture valueForKey:@"dlEars"] count] && ([[picture valueForKey:@"dlPlaying"] integerValue] & 3) == 1) return YES;
    return NO;
}

static void DateLyricsTellMusicWanted(BOOL wanted) {
    static int token = NOTIFY_TOKEN_INVALID;
    if (token == NOTIFY_TOKEN_INVALID && notify_register_check(kDateLyricsMusicWantedNotification, &token) != NOTIFY_STATUS_OK) return;
    notify_set_state(token, wanted);
    notify_post(kDateLyricsMusicWantedNotification);
}

// no word for a moment, or a long silence, as with a speaker the phone cannot listen in on:
// the picture moves by itself again.
static void DateLyricsCheckMusic(void) {
    gDateLyricsMusicChecking = NO;
    if (!gDateLyricsMusicWanted) return;
    double patience = gDateLyricsMusicSilent ? 3.0 : 0.5, left = gDateLyricsMusicHeardAt + patience - DateLyricsMonotonicTime();
    BOOL heard = NO;
    for (CALayer *picture in gDateLyricsBreakPictures) {
        if (![picture valueForKey:@"dlHeard"]) continue;
        if (left <= 0) DateLyricsBreakUnhear(picture, 0.6);
        else heard = YES;
    }
    if (!heard) return;
    gDateLyricsMusicChecking = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((left + 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ DateLyricsCheckMusic(); });
}

static void DateLyricsUpdateMusic(void) {
    BOOL needed = DateLyricsMusicIsNeeded();
    if (needed == gDateLyricsMusicWanted) return;
    gDateLyricsMusicWanted = needed;
    DateLyricsTellMusicWanted(needed);
    if (!needed) return;
    // a picture that was held by a pause goes on from there, if the music does.
    gDateLyricsMusicHeardAt = DateLyricsMonotonicTime();
    gDateLyricsMusicSilent = NO;
    if (!gDateLyricsMusicChecking) DateLyricsCheckMusic();
}

static void DateLyricsMusicReceived(uint64_t message) {
    if (!gDateLyricsMusicWanted) return;
    if (!DateLyricsMusicIsNeeded()) { DateLyricsUpdateMusic(); return; }
    NSTimeInterval now = DateLyricsMonotonicTime(), since = now - gDateLyricsMusicHeardAt;
    gDateLyricsMusicHeardAt = now;
    gDateLyricsMusicSilent = message == 0;
    float levels[DateLyricsMusicCount];
    DateLyricsMusicUnpack(message, levels);
    // each step lasts about as long as it takes until the next word comes.
    double takes = MIN(0.12, MAX(0.05, since * 1.1));
    for (CALayer *picture in gDateLyricsBreakPictures)
        if (picture.superlayer) DateLyricsBreakHear(picture, levels, DateLyricsMusicCount, takes);
    if (!gDateLyricsMusicChecking) DateLyricsCheckMusic();
}

static void DateLyricsRemoveBreakPicture(UILabel *label) {
    CALayer *picture = objc_getAssociatedObject(label, kDateLyricsBreakPictureKey);
    if (!picture) return;
    [picture removeFromSuperlayer];
    [gDateLyricsBreakPictures removeObject:picture];
    objc_setAssociatedObject(label, kDateLyricsBreakPictureKey, nil, OBJC_ASSOCIATION_ASSIGN);
    DateLyricsUpdateMusic();
}

static NSAttributedString *DateLyricsClearText(NSString *text) {
    return [[NSAttributedString alloc] initWithString:text ?: @"" attributes:@{NSForegroundColorAttributeName: UIColor.clearColor}];
}

static void DateLyricsPlaceBreakPicture(UILabel *label) {
    CALayer *picture = objc_getAssociatedObject(label, kDateLyricsBreakPictureKey);
    if (!picture) return;
    CGFloat width = CGRectGetWidth(label.bounds), room = MAX(0, width - CGRectGetWidth(picture.bounds)) / 2;
    // sideways, ios puts the date at the edge.
    BOOL toLeft = label.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat side = label.textAlignment == NSTextAlignmentCenter ? 0 :
        label.textAlignment == NSTextAlignmentLeft ? -1 : label.textAlignment == NSTextAlignmentRight ? 1 : toLeft ? 1 : -1;
    DateLyricsBreakPlace(picture, CGPointMake(width / 2 + side * room, CGRectGetMidY(label.bounds)), width);
}

// the picture stands where the words would. their own letters are clear during a break.
static void DateLyricsShowBreakPicture(UILabel *label, NSDictionary *payload, UIFont *font, UIColor *color) {
    CALayer *picture = objc_getAssociatedObject(label, kDateLyricsBreakPictureKey);
    if (!picture) {
        picture = [CALayer layer];
        [label.layer addSublayer:picture];
        objc_setAssociatedObject(label, kDateLyricsBreakPictureKey, picture, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gDateLyricsBreakPictures) gDateLyricsBreakPictures = [NSHashTable weakObjectsHashTable];
        [gDateLyricsBreakPictures addObject:picture];
    }
    double begin = [payload[@"lineBegin"] doubleValue], length = MAX(1.0, [payload[@"lineEnd"] doubleValue] - begin);
    DateLyricsBreakBuild(picture, gDateLyricsBreakStyle, font.pointSize, color, length);
    DateLyricsPlaceBreakPicture(label);

    double elapsed = DateLyricsCurrentRenderElapsed() - begin;
    if (gDateLyricsAlwaysOnDisplay) {
        // still, one third further each time. a picture for later says itself which third it is.
        double third = length / DateLyricsBreakDots;
        double from = payload[@"part"] ? [payload[@"part"] doubleValue] - begin : floor(MIN(MAX(elapsed / third, 0.0), DateLyricsBreakDots - 1.0)) * third;
        // without ios asking for pictures nothing comes after this one, so it is a full one.
        // at the first lock its question may still be on the way.
        BOOL more = gDateLyricsAODAsked || DateLyricsMonotonicTime() - gDateLyricsAODBegan < 8.0;
        double still = more ? from + third : length;
        if (DateLyricsBreakIsLanding(picture, still)) return;
        // locking: slow down into the still picture, before ios draws its own.
        if ([picture valueForKey:@"dlPlaying"] && !gDateLyricsFrameActive) DateLyricsBreakLand(picture, still, gDateLyricsAODEntry * 0.9);
        else {
            // a break that began on always-on also starts moving slowly when the phone wakes.
            if (![picture valueForKey:@"dlRest"]) [picture setValue:@0 forKey:@"dlRest"];
            DateLyricsBreakPose(picture, still, YES);
        }
        DateLyricsUpdateMusic();
        return;
    }
    BOOL calm = UIAccessibilityIsReduceMotionEnabled() || NSProcessInfo.processInfo.lowPowerModeEnabled;
    double rate = MAX(0.0, [gDateLyricsLocalAnchor[@"rate"] doubleValue]);
    if ([picture valueForKey:@"dlRest"]) DateLyricsBreakRise(picture, elapsed, rate, calm, 0.6);
    else DateLyricsBreakPlay(picture, elapsed, rate, calm, NO);
    DateLyricsUpdateMusic();
}


#pragma mark - the small line

static void DateLyricsUpdateProgressOverlay(_UIAnimatingLabel *ownerLabel, UILabel *renderTargetLabel,
                                            NSDictionary *payload, NSString *text, UIFont *font, UIColor *textColor,
                                            BOOL progressiveEligible);
static BOOL DateLyricsTextIsRightToLeft(NSString *text);

static const CGFloat kDateLyricsAODSmallest = 0.55; // how small a long line may get on always-on

@interface DateLyricsSmallLine : UILabel
@property (nonatomic, copy) NSDictionary *payload;
@property (nonatomic, strong) NSString *lineId;
@property (nonatomic, strong) NSString *above; // the main line when it was last drawn
@property (nonatomic, strong) NSAttributedString *letters;
@property (nonatomic, strong) UIFont *mainFont;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, assign) NSUInteger generation;
@property (nonatomic, assign) BOOL still; // drawn for always-on
@end
@implementation DateLyricsSmallLine
@end

static NSTimeInterval gDateLyricsCoverSheetSince = 0.0;

/// a lock screen that just appeared shows everything where it belongs at once, unless the main line moves as well.
static BOOL DateLyricsSmallLineMoves(UILabel *label) {
    BOOL settled = DateLyricsMonotonicTime() - gDateLyricsCoverSheetSince >= 0.6 || [objc_getAssociatedObject(label, kDateLyricsAnimatingTransitionKey) boolValue];
    return label.window && settled && !gDateLyricsDisplayWakeInProgress && gDateLyricsScreenIsOn && DateLyricsTransitionsAvailable() && !gDateLyricsFrameActive && UIView.areAnimationsEnabled;
}

static CGFloat DateLyricsWholePixels(CGFloat value) {
    CGFloat scale = MAX(1.0, UIScreen.mainScreen.scale);
    return round(value * scale) / scale;
}

// the clock is right under the date, so everything in the date's place goes up a little and gets smaller to make
// room. that is around the edge the text is aligned to.
static void DateLyricsRoomForSmallLine(UILabel *label, UIView *home, CGFloat lineHeight, BOOL moves) {
    CGRect place = CGRectMake(label.center.x - CGRectGetWidth(label.bounds) / 2.0, label.center.y, CGRectGetWidth(label.bounds), 0.0);
    CGFloat edge = label.textAlignment == NSTextAlignmentLeft ? CGRectGetMinX(place) : label.textAlignment == NSTextAlignmentRight ? CGRectGetMaxX(place) : CGRectGetMidX(place);
    BOOL small = lineHeight > 0.0;
    DateLyricsMakeRoom(home.layer, CGPointMake(edge, label.center.y), small ? DateLyricsWholePixels(lineHeight * DateLyricsAdlibLift) : 0.0, small ? DateLyricsAdlibShrink : 1.0, moves);
}

// it goes with its main line, if that leaves too.
static void DateLyricsDropSmallLine(DateLyricsSmallLine *line, BOOL moves, BOOL alone) {
    void (^gone)(BOOL) = ^(__unused BOOL finished) {
        DateLyricsRemoveProgressOverlay(line);
        [line removeFromSuperview];
    };
    if (!moves || !line.window) { gone(YES); return; }
    DateLyricsSmallLineLeaves(line, alone, line.mainFont.lineHeight, gone);
}

static NSString *DateLyricsMainLineOfLabel(UILabel *label) {
    return [objc_getAssociatedObject(label, @selector(previousLineId)) description] ?: @"";
}

/// the ad-lib goes on while the main line changes.
static BOOL DateLyricsSmallLineStays(UILabel *label) {
    DateLyricsSmallLine *line = objc_getAssociatedObject(label, kDateLyricsSmallLineKey);
    return line.superview && [line.lineId isEqual:DateLyricsCurrentRenderablePayload()[@"smallLine"][@"lineId"]];
}

static void DateLyricsRemoveSmallLine(UILabel *label, BOOL moves) {
    DateLyricsSmallLine *line = objc_getAssociatedObject(label, kDateLyricsSmallLineKey);
    if (!line) return;
    objc_setAssociatedObject(label, kDateLyricsSmallLineKey, nil, OBJC_ASSOCIATION_ASSIGN);
    DateLyricsRoomForSmallLine(label, line.superview, 0.0, moves);
    DateLyricsDropSmallLine(line, moves, [line.above isEqual:DateLyricsMainLineOfLabel(label)]);
}

/// the date's place is hidden for a widget next, so the small line has to leave together with the main one.
static UIView *DateLyricsSmallLineLeavesWith(UILabel *label, UIView *leaving) {
    DateLyricsSmallLine *line = objc_getAssociatedObject(label, kDateLyricsSmallLineKey);
    UIView *home = line.superview;
    if (!home) return leaving;
    UIView *both = [UIView new];
    both.userInteractionEnabled = NO;
    both.layer.anchorPoint = home.layer.anchorPoint;
    both.bounds = home.bounds;
    both.frame = home.bounds;
    both.layer.sublayerTransform = home.layer.sublayerTransform;
    objc_setAssociatedObject(label, kDateLyricsSmallLineKey, nil, OBJC_ASSOCIATION_ASSIGN);
    DateLyricsRoomForSmallLine(label, home, 0.0, NO);
    [both addSubview:leaving];
    [both addSubview:line];
    return both;
}

// right under the main line, wherever ios puts that. it keeps its own size while the place gets smaller.
static void DateLyricsPlaceSmallLine(UILabel *label, DateLyricsSmallLine *line, BOOL moves) {
    UIFont *font = line.font, *mainFont = line.mainFont;
    CGFloat width = CGRectGetWidth(label.bounds), wide = width / DateLyricsAdlibShrink, side = (wide - width) / 2.0;
    CGRect bounds = CGRectMake(0.0, 0.0, wide, ceil(font.lineHeight));
    CGPoint center = CGPointMake(label.center.x + (label.textAlignment == NSTextAlignmentLeft ? side : label.textAlignment == NSTextAlignmentRight ? -side : 0.0),
                                 label.center.y + mainFont.lineHeight * DateLyricsAdlibBelow / DateLyricsAdlibShrink + font.lineHeight / 2.0);
    if (!CGRectEqualToRect(line.bounds, bounds)) line.bounds = bounds;
    if (!CGPointEqualToPoint(line.center, center)) line.center = center;
    DateLyricsRoomForSmallLine(label, line.superview, mainFont.lineHeight, moves);
}

static void DateLyricsUpdateSmallLine(_UIAnimatingLabel *label) {
    DateLyricsSmallLine *line = objc_getAssociatedObject(label, kDateLyricsSmallLineKey);
    BOOL showing = gDateLyricsEnabled && DateLyricsRenderingActive() && [objc_getAssociatedObject(label, kDateLyricsLabelShowingLyricKey) boolValue];
    NSDictionary *payload = showing ? DateLyricsCurrentRenderablePayload()[@"smallLine"] : nil;
    UIView *home = label.superview;
    CGFloat width = CGRectGetWidth(label.bounds);
    BOOL moves = DateLyricsSmallLineMoves(label), still = gDateLyricsAlwaysOnDisplay;
    // during a change the main line may still be on its way to the newest one. it asks again when it is there,
    // and only an ad-lib that is there already goes on by itself until then.
    NSString *mainId = DateLyricsMainLineOfLabel(label), *wantedId = [DateLyricsCurrentRenderablePayload()[@"lineId"] description], *lineId = payload[@"lineId"];
    BOOL same = line && line.superview == home && [line.lineId isEqual:lineId];
    if (showing && moves && !same && mainId.length && wantedId && ![mainId isEqualToString:wantedId] && ![mainId hasPrefix:[wantedId stringByAppendingString:@"#"]]) return;
    if (!payload || !home || width < 1.0) { DateLyricsRemoveSmallLine(label, moves); return; }

    UIFont *mainFont = DateLyricsConfiguredFontForLabel(label);
    UIColor *color = DateLyricsBaseTextColorForLabel(label);
    if (![objc_getAssociatedObject(label, kDateLyricsAdlibLineKey) boolValue])
        color = [color colorWithAlphaComponent:CGColorGetAlpha(color.CGColor) * DateLyricsAdlibAlpha];
    BOOL sameStyle = same && line.still == still && [line.mainFont isEqual:mainFont] && [line.color isEqual:color] &&
        line.textAlignment == label.textAlignment && fabs(CGRectGetWidth(line.bounds) * DateLyricsAdlibShrink - width) < 0.5;
    if (sameStyle && line.generation == gDateLyricsRenderGeneration && (line.payload == payload || [line.payload isEqual:payload])) {
        line.above = mainId;
        DateLyricsPlaceSmallLine(label, line, moves);
        return;
    }

    BOOL comes = !same;
    if (comes) {
        if (line) DateLyricsDropSmallLine(line, moves && line.superview == home, [line.above isEqual:mainId]);
        line = [DateLyricsSmallLine new];
        line.lineId = lineId;
        line.userInteractionEnabled = NO;
        line.clipsToBounds = NO;
        [home addSubview:line];
        objc_setAssociatedObject(label, kDateLyricsSmallLineKey, line, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSDictionary *shown = gDateLyricsForceLowercase ? DateLyricsPayloadByApplyingLowercaseSafely(payload) : payload;
    UIFont *font = [mainFont fontWithSize:mainFont.pointSize * DateLyricsAdlibSize / DateLyricsAdlibShrink];
    CGFloat wide = DateLyricsMeasuredLineWidth(shown[@"text"], font) + 1.0, room = width / DateLyricsAdlibShrink;
    if (wide > room) font = [font fontWithSize:font.pointSize * MAX(0.8, room / wide)];
    // still too long: in parts, as with split long lines. always-on shows it whole in smaller letters.
    shown = DateLyricsSplitPayloadForLabel(shown, line, font) ?: shown;
    NSString *text = shown[@"text"];
    BOOL timed = !still, fills = timed && !DateLyricsTextIsRightToLeft(text) &&
        label.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionLeftToRight;
    NSMutableAttributedString *letters = [[NSMutableAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: font,
        NSForegroundColorAttributeName: timed ? DateLyricsUnsungColor(color) : color}];
    NSRange lit = NSMakeRange([shown[@"loc"] unsignedIntegerValue], [shown[@"len"] unsignedIntegerValue]);
    if (timed && !fills && shown[@"loc"] && lit.length && NSMaxRange(lit) <= text.length) [letters addAttribute:NSForegroundColorAttributeName value:color range:lit];

    BOOL otherLook = !comes && (line.still != still || ![line.letters.string isEqualToString:text]);
    line.payload = payload;
    line.above = mainId;
    line.mainFont = mainFont;
    line.color = color;
    line.generation = gDateLyricsRenderGeneration;
    line.still = still;
    void (^draw)(void) = ^{
        [UIView performWithoutAnimation:^{
            if (![line.letters isEqualToAttributedString:letters] || line.textAlignment != label.textAlignment) {
                DateLyricsRemoveProgressOverlay(line);
                line.font = font;
                line.textAlignment = label.textAlignment;
                line.lineBreakMode = still ? NSLineBreakByTruncatingTail : NSLineBreakByClipping;
                line.adjustsFontSizeToFitWidth = still;
                line.minimumScaleFactor = still ? kDateLyricsAODSmallest : 0.0;
                DateLyricsSetLetters(line, letters);
                line.letters = letters;
            }
            DateLyricsPlaceSmallLine(label, line, moves);
            DateLyricsUpdateProgressOverlay((_UIAnimatingLabel *)line, line, shown, text, font, color, fills && shown[@"sweep"] != nil);
        }];
    };
    if (otherLook && line.window && !gDateLyricsFrameActive && UIView.areAnimationsEnabled)
        [UIView transitionWithView:line duration:still ? gDateLyricsAODEntry : 0.3 options:UIViewAnimationOptionTransitionCrossDissolve animations:draw completion:nil];
    else draw();
    if (!comes || !moves) return;
    DateLyricsSmallLineArrives(line);
}

// shared inertia constants: pause decelerates, resume accelerates, for the fill and the
// marquee alike, so a transport change never reads as a hard edge on either.
static const NSTimeInterval kDateLyricsPauseSettleDuration = 0.20;
static const NSTimeInterval kDateLyricsScrubGlide = 0.10;
static const NSTimeInterval kDateLyricsResumeRampDuration  = 0.18;

// fraction of the remaining travel covered after fraction u of the remaining time when
// velocity ramps linearly 0 -> v over the first `ramp` of the time, then stays constant,
// and the total still lands exactly on 1.  u in [0,1], ramp in [0,1].
static double DateLyricsEaseInProfile(double u, double ramp) {
    u = MIN(MAX(u, 0.0), 1.0);
    if (ramp <= 0.0) return u;
    ramp = MIN(ramp, 1.0);
    double v = 1.0 / (1.0 - ramp * 0.5);
    if (u < ramp) return v * u * u / (2.0 * ramp);
    return v * (ramp * 0.5 + (u - ramp));
}

// resume from the actual coast speed when play is pressed before settling.
// integrate a short linear velocity ramp and normalise to the word deadline.
static double DateLyricsResumeProgress(double u, double ramp, double initialSpeed) {
    u = MIN(1.0, MAX(0.0, u)); ramp = MIN(1.0, MAX(0.0, ramp));
    if (ramp <= 0) return u;
    initialSpeed = MIN(2.0, MAX(0.0, initialSpeed));
    double steady = (1.0 - initialSpeed*ramp*0.5) / (1.0-ramp*0.5);
    if (u < ramp) return initialSpeed*u + (steady-initialSpeed)*u*u/(2*ramp);
    return (initialSpeed+steady)*ramp*0.5 + steady*(u-ramp);
}

static NSArray *DateLyricsCaptureFillMotion(CAGradientLayer *mask, NSString *key, CGFloat *velocity);

// exact quadratic ease-out as a bezier timing function (y = 1-(1-t)^2).
static CAMediaTimingFunction *DateLyricsQuadEaseOut(void) {
    return [CAMediaTimingFunction functionWithControlPoints:1.0f/3.0f :2.0f/3.0f :2.0f/3.0f :1.0f];
}

// the fill animation carries its target and steady edge velocity as tags so pause and reuse
// logic never have to reverse-engineer them from cabasic- vs cakeyframeanimation internals.
static id DateLyricsAnimTag(CAAnimation *anim, NSString *key) {
    if (!anim) return nil;
    @try { return [anim valueForKey:key]; } @catch (__unused NSException *e) { return nil; }
}

// the nearest letter before or after a word, as a fraction of the line. the fill may fade
// across the space around a word, but not dim or light its neighbours.
static CGFloat DateLyricsNeighbourEdge(NSString *text, UIFont *font, NSRange range, BOOL after, UILabel *target, CGFloat width) {
    NSCharacterSet *letters = NSCharacterSet.whitespaceAndNewlineCharacterSet.invertedSet;
    NSRange side = after ? NSMakeRange(NSMaxRange(range), text.length - NSMaxRange(range)) : NSMakeRange(0, range.location);
    NSRange letter = [text rangeOfCharacterFromSet:letters options:after ? 0 : NSBackwardsSearch range:side];
    CGRect rect = DateLyricsProgressGlyphRect(text, font, letter, target);
    if (CGRectIsEmpty(rect)) return after ? 1.0 : 0.0;
    return MIN(1.0, MAX(0.0, (after ? CGRectGetMinX(rect) : CGRectGetMaxX(rect)) / width));
}

// gradient stops once the fill has travelled to `head`. the soft part trails the head and
// stays between the end of the previous word (floor) and the start of the next (limit).
static NSArray *DateLyricsSweepLocations(CGFloat head, CGFloat feather, CGFloat floor, CGFloat limit) {
    CGFloat edge = MIN(limit, head);
    return @[@0.0, @(MIN(edge, MAX(floor, head - feather))), @(edge), @1.0];
}

// one animation without a limit pulls the whole screen back to full speed, so the fill and the
// scroll of a line both carry one. a slow, soft edge looks the same at 30.
static void DateLyricsLimitFrameRate(CAAnimation *animation, CGFloat pointsPerSecond) {
    BOOL fast = pointsPerSecond > 100.0 && !NSProcessInfo.processInfo.lowPowerModeEnabled;
    animation.preferredFrameRateRange = fast ? CAFrameRateRangeMake(30, 60, 60) : CAFrameRateRangeMake(20, 60, 30);
}

static NSArray *DateLyricsShiftedLocations(NSArray *locations, CGFloat delta) {
    if (locations.count != 4) return locations;
    CGFloat edge = MIN(1.0, (CGFloat)[locations[2] doubleValue] + delta);
    CGFloat soft = MAX(0.0, MIN(edge, (CGFloat)[locations[1] doubleValue] + delta));
    return @[locations[0], @(soft), @(edge), locations[3]];
}

static void DateLyricsUpdateProgressOverlay(_UIAnimatingLabel *ownerLabel, UILabel *renderTargetLabel,
                                            NSDictionary *payload, NSString *text, UIFont *font, UIColor *textColor,
                                            BOOL progressiveEligible) {
    if (!progressiveEligible || ![text isKindOfClass:NSString.class] || text.length == 0) {
        DateLyricsHideProgressOverlays(ownerLabel);
        return;
    }

    NSDictionary *sweep = payload[@"sweep"];
    NSArray *segments = payload[@"sweeps"] ?: sweep ? @[sweep] : payload[@"progressSegments"];
    if (![segments isKindOfClass:NSArray.class] || segments.count == 0) {
        NSNumber *loc = payload[@"progressLoc"], *len = payload[@"progressLen"];
        if (loc && len && [payload[@"progressActive"] boolValue]) {
            segments = @[@{@"loc": loc, @"len": len,
                            @"begin": payload[@"progressBegin"] ?: @0,
                            @"end": payload[@"progressEnd"] ?: @0,
                            @"lane": @"foreground"}];
        } else {
            DateLyricsHideProgressOverlays(ownerLabel);
            return;
        }
    }

    NSMutableArray<DateLyricsProgressOverlaySlot *> *pool = objc_getAssociatedObject(ownerLabel, kDateLyricsProgressSlotPoolKey);
    if (!pool) {
        pool = [NSMutableArray array];
        objc_setAssociatedObject(ownerLabel, kDateLyricsProgressSlotPoolKey, pool, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // check if overlays belong to another superview (e.g., from old marquee)
    for (DateLyricsProgressOverlaySlot *slot in pool) {
        if (slot.inUse && slot.overlayLabel.superview && slot.renderTarget != renderTargetLabel) {
            DateLyricsRemoveProgressOverlay(ownerLabel);
            pool = [NSMutableArray array];
            objc_setAssociatedObject(ownerLabel, kDateLyricsProgressSlotPoolKey, pool, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            break;
        }
    }

    NSTimeInterval elapsed = DateLyricsCurrentRenderElapsed() + [payload[@"lead"] doubleValue];
    double rate = MAX(0.0, [gDateLyricsLocalAnchor[@"rate"] doubleValue]);

    // every gradient stop below is a fraction of this width.  before the render
    // target has been laid out it is 0, which would clamp start to 1.0 and span
    // to 0 -- a mask that reveals nothing -- and, worse, would still record a
    // segment identity, so the next tick would treat that garbage as continuous
    // state.  leave the overlays alone and retry on the next tick instead.
    CGFloat width = CGRectGetWidth(renderTargetLabel.bounds);
    if (width < 1.0) {
        return;
    }

    // a line that is sung in order moves the way it does in apple music. any other keeps still letters.
    NSArray<NSDictionary *> *units = sweep ? payload[@"units"] : nil;
    DateLyricsSungLine *sung = DateLyricsSungLineForLabel(ownerLabel);
    if (sung && ![sung showsText:text font:font units:units inLabel:renderTargetLabel]) {
        DateLyricsRemoveProgressOverlay(ownerLabel);
        sung = nil;
    }
    BOOL jump = NO;
    if (!sung && units.count) {
        sung = [[DateLyricsSungLine alloc] initWithLabel:renderTargetLabel text:text font:font units:units];
        if (sung) {
            DateLyricsRemoveProgressOverlay(ownerLabel); // slots of the other kind
            // a line that only moved to another place, such as its scrolling track, has its syllables up already.
            jump = payload[@"lineId"] && [payload[@"lineId"] isEqual:objc_getAssociatedObject(ownerLabel, kDateLyricsSungLineIdKey)];
            objc_setAssociatedObject(ownerLabel, kDateLyricsSungLineIdKey, payload[@"lineId"], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [renderTargetLabel addSubview:sung];
        }
    }
    pool = objc_getAssociatedObject(ownerLabel, kDateLyricsProgressSlotPoolKey);
    if (!pool) {
        pool = [NSMutableArray array];
        objc_setAssociatedObject(ownerLabel, kDateLyricsProgressSlotPoolKey, pool, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (sung) {
        if (![sung.color isEqual:textColor]) sung.color = textColor;
        DateLyricsHideLetters(renderTargetLabel);
        // the light around the letters reaches past the label.
        if (renderTargetLabel == ownerLabel) ownerLabel.clipsToBounds = NO;
    }
    UIView *overlayHome = sung ?: renderTargetLabel;

    // mark all slots unused
    for (DateLyricsProgressOverlaySlot *slot in pool) {
        slot.inUse = NO;
    }

    NSMutableDictionary *laneCounts = [NSMutableDictionary dictionary];

    for (NSUInteger index = 0; index < segments.count; index++) {
        NSDictionary *segment = segments[index];
        NSRange range = NSMakeRange([segment[@"loc"] unsignedIntegerValue], [segment[@"len"] unsignedIntegerValue]);
        if (range.length == 0 || NSMaxRange(range) > text.length) continue;

        NSString *lane = segment[@"lane"] ?: @"foreground";
        NSUInteger laneIndex = [laneCounts[lane] unsignedIntegerValue];
        laneCounts[lane] = @(laneIndex + 1);

        DateLyricsProgressOverlaySlot *slot = nil;
        for (DateLyricsProgressOverlaySlot *s in pool) {
            if ([s.lane isEqualToString:lane] && s.laneIndex == laneIndex) {
                slot = s;
                break;
            }
        }
        if (!slot) {
            for (DateLyricsProgressOverlaySlot *s in pool) {
                if (!s.inUse) {
                    slot = s;
                    break;
                }
            }
        }
        if (!slot) {
            slot = [DateLyricsProgressOverlaySlot new];
            slot.overlayLabel = [UILabel new];
            slot.overlayLabel.userInteractionEnabled = NO;
            slot.overlayLabel.backgroundColor = UIColor.clearColor;
            slot.overlayLabel.numberOfLines = 1;
            slot.overlayLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

            slot.maskLayer = [CAGradientLayer layer];
            slot.maskLayer.startPoint = CGPointMake(0.0, 0.5);
            slot.maskLayer.endPoint = CGPointMake(1.0, 0.5);
            slot.maskLayer.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor,
                                      (id)UIColor.clearColor.CGColor, (id)UIColor.clearColor.CGColor];
            slot.maskLayer.locations = @[@0.0, @0.0, @0.0, @1.0];
            slot.maskLayer.actions = @{ @"locations": [NSNull null],
                                        @"bounds":    [NSNull null],
                                        @"position":  [NSNull null] };

            slot.overlayLabel.layer.mask = slot.maskLayer;
            [pool addObject:slot];
        }

        slot.inUse = YES;
        slot.lane = lane;
        slot.laneIndex = laneIndex;
        slot.renderTarget = renderTargetLabel;
        slot.sungLine = sung;
        slot.overlayLabel.hidden = NO;

        UILabel *overlay = slot.overlayLabel;
        CAGradientLayer *mask = slot.maskLayer;
        DateLyricsSungVoice *voice = sung.voices.firstObject;
        for (DateLyricsSungVoice *other in sung.voices) if ([other.lane isEqual:lane]) voice = other;
        CGRect overlayFrame = voice ? voice.brightFrame : renderTargetLabel.bounds;

        if (!CGRectEqualToRect(overlay.frame, overlayFrame)) overlay.frame = overlayFrame;
        // a swept line is bright from end to end and drawn once; only its mask moves. lines
        // with overlapping voices show just the active word and are redrawn for each.
        NSRange lit = sweep ? NSMakeRange(0, text.length) : range;
        if (segment[@"voiceLoc"]) lit = NSIntersectionRange(lit, NSMakeRange([segment[@"voiceLoc"] unsignedIntegerValue], [segment[@"voiceLen"] unsignedIntegerValue]));
        if (sung) {
            if (![slot.litColor isEqual:textColor]) overlay.backgroundColor = DateLyricsColorOver(textColor, YES);
            slot.litColor = textColor;
        } else if (![slot.litText isEqualToString:text] || !NSEqualRanges(slot.litRange, lit) || ![slot.litColor isEqual:textColor] ||
            ![overlay.font isEqual:font] || overlay.textAlignment != renderTargetLabel.textAlignment ||
            overlay.lineBreakMode != renderTargetLabel.lineBreakMode) {
            overlay.font = font;
            overlay.textAlignment = renderTargetLabel.textAlignment;
            overlay.lineBreakMode = renderTargetLabel.lineBreakMode;
            NSMutableAttributedString *overlayText = [[NSMutableAttributedString alloc] initWithString:text];
            // must match the font datelyricsprogressglyphrect measured with, explicitly.
            // leaving it to uilabel's attributed-text font fallback lets the overlay
            // render at different metrics than the mask window was computed for.
            [overlayText addAttribute:NSFontAttributeName value:font range:NSMakeRange(0, text.length)];
            [overlayText addAttribute:NSForegroundColorAttributeName value:UIColor.clearColor range:NSMakeRange(0, text.length)];
            [overlayText addAttribute:NSStrokeWidthAttributeName value:@0 range:NSMakeRange(0, text.length)];
            [overlayText addAttribute:NSForegroundColorAttributeName value:DateLyricsColorOver(textColor, YES) range:lit];
            overlay.attributedText = overlayText;
            slot.litText = text; slot.litRange = lit; slot.litColor = textColor;
        }

        CGRect glyphRect = DateLyricsProgressGlyphRect(text, font, range, renderTargetLabel);
        if (CGRectIsEmpty(glyphRect)) {
            overlay.hidden = YES;
            slot.inUse = NO;
            continue;
        }

        CGFloat start = MIN(MAX(CGRectGetMinX(glyphRect) / width, 0.0), 1.0);
        CGFloat span = MIN(MAX(CGRectGetWidth(glyphRect) / width, 0.0), 1.0 - start);
        NSTimeInterval begin = [segment[@"begin"] doubleValue];
        NSTimeInterval end = [segment[@"end"] doubleValue];
        NSUInteger syllable = voice ? DateLyricsSungIndex(voice.units, begin) : NSNotFound;
        double fraction = end > begin ? MIN(MAX((elapsed - begin) / (end - begin), 0.0), 1.0) : 1.0;
        CGFloat feather = MIN(8.0 / width, MAX(1.0 / width, span * 0.5));
        CGFloat revealTravel = span + feather;
        if (syllable != NSNotFound) {
            // from where the light waited to where this syllable takes it.
            start = voice.heads[syllable].doubleValue / width;
            revealTravel = voice.heads[syllable + 1].doubleValue / width - start;
            feather = DateLyricsSungFeather(font) / width;
        }
        CGFloat edge = MIN(1.0, start + revealTravel * fraction);
        CGFloat softStart = MAX(0.0, edge - feather);

        NSArray *from = @[@0.0, @(softStart), @(edge), @1.0];

        CGFloat finalSolidEnd = MIN(1.0, start + span);
        CGFloat finalEdge = MIN(1.0, finalSolidEnd + feather);

        NSArray *to = @[@0.0, @(finalSolidEnd), @(finalEdge), @1.0];

        CGFloat head = start + revealTravel * fraction, lastHead = start + revealTravel;
        CGFloat floor = 0.0, limit = 1.0;
        if (syllable != NSNotFound) {
            from = DateLyricsSweepLocations(head, feather, floor, limit);
            to = DateLyricsSweepLocations(lastHead, feather, floor, limit);
            edge = [from[2] doubleValue];
            finalEdge = [to[2] doubleValue];
        } else if (sweep) {
            floor = MIN(start, DateLyricsNeighbourEdge(text, font, range, NO, renderTargetLabel, width));
            limit = MAX(finalSolidEnd, DateLyricsNeighbourEdge(text, font, range, YES, renderTargetLabel, width));
            from = DateLyricsSweepLocations(head, feather, floor, limit);
            to = DateLyricsSweepLocations(lastHead, feather, floor, limit);
            edge = [from[2] doubleValue];
            finalEdge = [to[2] doubleValue];
        }

        CGRect maskFrame = voice ? voice.lightFrame : overlay.bounds;
        if (!CGRectEqualToRect(mask.frame, maskFrame)) mask.frame = maskFrame;

        if (overlay.superview != overlayHome) {
            [overlayHome addSubview:overlay];
        }

        CAGradientLayer *maskPresentation = (CAGradientLayer *)mask.presentationLayer;
        NSArray *modelBefore = [mask.locations copy];
        NSArray *presentationBefore = [maskPresentation.locations copy];
        BOOL animationBefore = [mask animationForKey:@"DateLyricsProgressFill"] != nil;

        NSString *segmentID = [NSString stringWithFormat:@"%@|%@|%@|%.3f|%.3f",
                               payload[@"lineId"] ?: @"-", segment[@"loc"] ?: @0, segment[@"len"] ?: @0, begin, end];
        NSString *oldSegmentID = slot.segmentIdentity;

        BOOL sameSegment = [oldSegmentID isEqualToString:segmentID];
        BOOL isFrozen = [objc_getAssociatedObject(mask, kDateLyricsProgressFrozenKey) boolValue];

        // a seek can stay inside one dot or a long held word. start over from the right place then;
        // smaller differences are the coast after a pause or the clock being corrected.
        NSArray *shown = presentationBefore.count == 4 ? presentationBefore : animationBefore ? nil : modelBefore;
        if (sameSegment && shown.count == 4 && revealTravel > 0.0 &&
            fabs([shown[2] doubleValue] - edge) / revealTravel * (end - begin) > 0.6) sameSegment = NO;

        // the finger moves in small steps. glide from one to the next, in either direction.
        if (gDateLyricsScrubbing) {
            BOOL sameText = sameSegment || (sweep && [oldSegmentID hasPrefix:[NSString stringWithFormat:@"%@|", payload[@"lineId"] ?: @"-"]]);
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            [mask removeAnimationForKey:@"DateLyricsProgressFill"];
            [mask removeAnimationForKey:@"DateLyricsProgressSettle"];
            mask.locations = from;
            if (sameText && presentationBefore.count == 4) {
                CABasicAnimation *glide = [CABasicAnimation animationWithKeyPath:@"locations"];
                glide.fromValue = presentationBefore;
                glide.toValue = from;
                glide.duration = kDateLyricsScrubGlide;
                glide.timingFunction = DateLyricsQuadEaseOut();
                [mask addAnimation:glide forKey:@"DateLyricsProgressSettle"];
            }
            [CATransaction commit];
            objc_setAssociatedObject(mask, kDateLyricsProgressFrozenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            slot.segmentIdentity = segmentID;
            continue;
        }

        // pause: hold where the pixels are, easing to a stop instead of cutting dead.
        // lane-agnostic on purpose: foreground syllables and ad-libs go through the same code.
        if (sameSegment && rate <= 0.0) {
            if (!isFrozen) {
                CAAnimation *running = [mask animationForKey:@"DateLyricsProgressFill"];
                CGFloat velocity = 0;
                NSArray *held = DateLyricsCaptureFillMotion(mask, @"DateLyricsProgressFill", &velocity);
                if (held.count != 4) held = from;

                // glide: an ease-out whose initial speed equals the fill's current speed
                // travels velocity*t/2, never past the end of the word.
                NSArray *settled = held;
                NSTimeInterval glide = 0.0;
                CGFloat finalEdgeLimit = (CGFloat)[to[2] doubleValue];
                CGFloat heldEdge = (CGFloat)[held[2] doubleValue];
                if (running && velocity > 0.0 && held.count == 4) {
                    CGFloat distance = MIN(finalEdgeLimit - heldEdge, velocity * kDateLyricsPauseSettleDuration * 0.5);
                    if (distance > 0.0005) {
                        settled = DateLyricsShiftedLocations(held, distance);
                        glide = MIN(kDateLyricsPauseSettleDuration, 2 * distance / velocity);
                    }
                }

                [CATransaction begin];
                [CATransaction setDisableActions:YES];
                [mask removeAnimationForKey:@"DateLyricsProgressFill"];
                [mask removeAnimationForKey:@"DateLyricsProgressSettle"];
                mask.locations = settled;
                if (glide > 0.0) {
                    CABasicAnimation *stop = [CABasicAnimation animationWithKeyPath:@"locations"];
                    stop.fromValue = held;
                    stop.toValue = settled;
                    stop.duration = glide;
                    stop.beginTime = [mask convertTime:CACurrentMediaTime() fromLayer:nil];
                    stop.timingFunction = DateLyricsQuadEaseOut();
                    [mask addAnimation:stop forKey:@"DateLyricsProgressSettle"];
                }
                [CATransaction commit];
                objc_setAssociatedObject(mask, kDateLyricsProgressFrozenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            continue;
        }

        BOOL resumingFromPause = sameSegment && isFrozen;
        objc_setAssociatedObject(mask, kDateLyricsProgressFrozenKey, nil, OBJC_ASSOCIATION_ASSIGN);

        // how far the held edge sits ahead of where the clock says it should be.  after a
        // pause glide this is the ~0.1 s of travel the coast overshot by.
        CGFloat leadEdge = 0.0, resumeVelocity = 0.0;

        // never un-light a glyph inside one segment. absorbs clock jitter at a
        // transport boundary and the ~0.0007 geometry wobble.
        if (sameSegment) {
            CGFloat visibleVelocity = 0;
            NSArray *held = DateLyricsCaptureFillMotion(mask, @"DateLyricsProgressFill", &visibleVelocity);
            if (resumingFromPause) resumeVelocity = MAX(0.0, visibleVelocity);
            // with no presentation layer yet (an overlay whose animation was added in this
            // very run-loop turn, e.g. the second apply right after a scrub lands mid-word)
            // the model value is the animation's end state, not where the fill is.  using it
            // as the "never un-light" floor jumped the whole word to fully lit and cancelled
            // its animation.  only trust the model when nothing is animating.
            if (held.count != 4 && !animationBefore) held = mask.locations;
            if (held.count == 4) {
                CGFloat heldEdge = (CGFloat)[held[2] doubleValue];
                if (heldEdge > edge && heldEdge <= finalEdge + 0.0001) {
                    leadEdge = heldEdge - edge;
                    edge = heldEdge;
                    softStart = MAX(0.0, edge - feather);
                    from = @[@0.0, @(softStart), @(edge), @1.0];
                    if (sweep) {
                        // at the limit only the soft stop still tells how far the fill has come.
                        head = MAX(edge, edge >= limit - 0.0001 ? (CGFloat)[held[1] doubleValue] + feather : 0.0);
                        from = DateLyricsSweepLocations(head, feather, floor, limit);
                    }
                }
            }
        }

        BOOL moves = sweep ? head < lastHead - 0.0001 : edge < finalEdge - 0.0001;
        BOOL animate = rate > 0.0 && moves && (end - elapsed) / rate > 1.0 / 60.0;
        // less than a frame is left: finish the word now. nothing else runs before the next one.
        if (sweep && rate > 0.0 && !animate) from = to;
        BOOL reusedAnimation = NO;

        if (sameSegment && animationBefore && animate) {
            CAAnimation *existing = [mask animationForKey:@"DateLyricsProgressFill"];
            // if the target gradient is the same, reuse the animation in flight
            NSArray *existingTarget = DateLyricsAnimTag(existing, @"dlTarget");
            if (existingTarget && [existingTarget isEqual:to]) {
                // the in-flight fill must still land where the clock says the word ends;
                // a seek or rate change inside the word makes it early/late, so rebuild.
                double plannedRemaining = (end - elapsed) / rate;
                double flyingRemaining = [DateLyricsAnimTag(existing, @"dlEndMedia") doubleValue] - CACurrentMediaTime();
                // normal anchor adjustments move this by 0.1-0.3s; rebuilding on those replaces the
                // pause glide / resume ramp with a plain fill. only a real seek or rate change.
                reusedAnimation = fabs(plannedRemaining - flyingRemaining) < 0.6;
            }
        }

        if (!reusedAnimation) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            [mask removeAnimationForKey:@"DateLyricsProgressFill"];
            [mask removeAnimationForKey:@"DateLyricsProgressSettle"];
            mask.locations = animate ? to : from;
            if (animate) {
                NSTimeInterval duration = MAX(0.0, (end - elapsed) / rate);
                CGFloat travel = sweep ? lastHead - head : (CGFloat)([to[2] doubleValue] - [from[2] doubleValue]);
                NSArray *(^stopsAt)(double) = ^NSArray *(double progress) {
                    if (sweep) return DateLyricsSweepLocations(head + (lastHead - head) * progress, feather, floor, limit);
                    NSMutableArray *stops = [NSMutableArray arrayWithCapacity:4];
                    for (NSUInteger k = 0; k < 4; k++) {
                        double f = [from[k] doubleValue], tt = [to[k] doubleValue];
                        [stops addObject:@(f + (tt - f) * progress)];
                    }
                    return stops;
                };
                CAAnimation *fill = nil;
                double rampFraction = 0.0, initialSpeed = 0.0;

                // resume accelerates from rest over a short ramp, then holds a constant speed
                // that still lands exactly on the word's end.  anything else starts the fill at
                // full speed on the very first frame after a pause.
                NSTimeInterval holdTime = 0.0;
                if (resumingFromPause && duration > 0.15) {
                    // the pause glide left the edge slightly ahead of the song.  hold still for
                    // exactly as long as the clock needs to reach it (at the word's natural
                    // speed), then accelerate from rest and still land on the word's end.
                    CGFloat naturalVelocity = duration > 0.0 ? (travel + leadEdge) / duration : 0.0;
                    if (resumeVelocity <= 0.0001 && leadEdge > 0.0005 && naturalVelocity > 0.0) {
                        holdTime = MIN(MIN((NSTimeInterval)(leadEdge / naturalVelocity), 0.30), duration * 0.5);
                    }
                    NSTimeInterval active = duration - holdTime;
                    NSTimeInterval ramp = MIN(kDateLyricsResumeRampDuration, active * 0.5);
                    rampFraction = active > 0.0 ? ramp / active : 0.0;
                    initialSpeed = travel > 0.0001 ? MIN(2.0, resumeVelocity * active / travel) : 0.0;
                    NSInteger steps = (NSInteger)MIN(120.0, MAX(12.0, ceil(duration / 0.016)));
                    NSMutableArray *values = [NSMutableArray arrayWithCapacity:(NSUInteger)steps + 1];
                    for (NSInteger i = 0; i <= steps; i++) {
                        NSTimeInterval t = duration * ((double)i / (double)steps);
                        double progress = t <= holdTime ? 0.0
                            : DateLyricsResumeProgress((t - holdTime) / active, rampFraction, initialSpeed);
                        [values addObject:stopsAt(progress)];
                    }
                    CAKeyframeAnimation *keyed = [CAKeyframeAnimation animationWithKeyPath:@"locations"];
                    keyed.values = values;
                    keyed.calculationMode = kCAAnimationLinear;
                    keyed.duration = duration;
                    fill = keyed;
                } else if (sweep && (head - feather < floor - 0.0001 || lastHead > limit + 0.0001)) {
                    // syllables of one word touch, so the soft part first grows out of the
                    // previous one and is then squeezed against the next one.
                    NSMutableArray *values = [NSMutableArray array], *times = [NSMutableArray array];
                    double bends[] = {0.0, (floor + feather - head) / travel, (limit - head) / travel, 1.0};
                    if (bends[1] > bends[2]) { double t = bends[1]; bends[1] = bends[2]; bends[2] = t; }
                    for (NSUInteger i = 0; i < 4; i++) {
                        double t = MIN(1.0, MAX(0.0, bends[i]));
                        if (times.count && t - [times.lastObject doubleValue] < 0.0001) continue;
                        [times addObject:@(t)];
                        [values addObject:stopsAt(t)];
                    }
                    CAKeyframeAnimation *keyed = [CAKeyframeAnimation animationWithKeyPath:@"locations"];
                    keyed.values = values;
                    keyed.keyTimes = times;
                    keyed.calculationMode = kCAAnimationLinear;
                    keyed.duration = duration;
                    fill = keyed;
                } else {
                    CABasicAnimation *basic = [CABasicAnimation animationWithKeyPath:@"locations"];
                    basic.fromValue = from;
                    basic.toValue = to;
                    basic.duration = duration;
                    basic.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
                    fill = basic;
                }
                fill.removedOnCompletion = NO;
                fill.fillMode = kCAFillModeBoth;
                // steady-state edge velocity, tagged so a later pause can derive its glide.
                NSTimeInterval activeTime = duration - holdTime;
                double steadyVelocity = activeTime > 0.0 ? travel * (1.0 - initialSpeed*rampFraction*0.5) / (activeTime * (1.0 - rampFraction * 0.5)) : 0.0;
                [fill setValue:to forKey:@"dlTarget"];
                [fill setValue:@(steadyVelocity) forKey:@"dlEdgeVelocity"];
                // when this fill reaches the word's end (media time), so a line that is being
                // transitioned out can keep filling to that same finish.
                CFTimeInterval fillStart = CACurrentMediaTime();
                fill.beginTime = [mask convertTime:fillStart fromLayer:nil];
                [fill setValue:@(fillStart + duration) forKey:@"dlEndMedia"];
                // a pause that lands during the hold must not glide: nothing is moving yet.
                [fill setValue:@(fillStart + holdTime) forKey:@"dlHoldUntil"];
                DateLyricsLimitFrameRate(fill, steadyVelocity * width);
                [mask addAnimation:fill forKey:@"DateLyricsProgressFill"];
            }
            [CATransaction commit];
        }

        slot.segmentIdentity = segmentID;

    }

    for (DateLyricsProgressOverlaySlot *slot in pool) {
        if (!slot.inUse) slot.overlayLabel.hidden = YES;
    }
    [sung singAt:elapsed moving:rate > 0.0 && !gDateLyricsScrubbing jump:jump];

}


// a brief visual bridge between the live karaoke label and the fully lit aod
// line. the underlying lyric clock/renderer continues to own the actual content.
static NSTimeInterval DateLyricsMarqueeHoldForLine(NSTimeInterval timelineDuration, CGFloat overflow);
static NSTimeInterval DateLyricsScrollDuration(NSDictionary *payload) {
    NSNumber *limited = payload[@"scrollDuration"];
    return MAX(0.0, limited ? limited.doubleValue : [payload[@"lineEnd"] doubleValue] - [payload[@"lineBegin"] doubleValue]);
}
static CGFloat DateLyricsMarqueeHandoffWakeX(NSTimeInterval phase, NSTimeInterval entryPhase, NSTimeInterval timelineDuration, NSTimeInterval holdDuration, CGFloat overflow, double rate, CGFloat startX, NSTimeInterval duration);
static CGFloat DateLyricsMarqueeHandoffWakeMotionX(NSTimeInterval phase, NSTimeInterval entryPhase, NSTimeInterval timelineDuration, NSTimeInterval holdDuration, CGFloat overflow, double rate, CGFloat startX, CGFloat startVelocity, NSTimeInterval duration);
static CGFloat DateLyricsMarqueeWakePhaseX(double phase, double entryPhase, double timeline, double hold, CGFloat overflow, double rate, CGFloat start, CGFloat velocity, double duration);

// measure the live foreground fill in full-line coordinates for a scrolling
// wake bridge. the stock label's truncated/right-aligned viewport cannot do it.
static CGFloat DateLyricsWakeTrackFillEdge(UILabel *target, NSDictionary *payload, double elapsed) {
    CGFloat width = CGRectGetWidth(target.bounds);
    NSString *text = target.attributedText.string ?: target.text;
    if (width <= 1 || !text.length) return 0;
    CGFloat edge = 0;
    elapsed += [payload[@"lead"] doubleValue];
    NSArray *units = payload[@"units"];
    if (units.count && !units.firstObject[@"voice"] && [payload[@"text"] isEqual:text]) {
        if (DateLyricsSungIndex(units, elapsed) == NSNotFound) return 0;
        NSArray *heads = DateLyricsSungHeads(units, target.font, ^CGRect(NSRange r) { return DateLyricsProgressGlyphRect(text, target.font, r, target); });
        if (heads) return MIN(1.0, MAX(0.0, DateLyricsSungHeadAt(units, heads, elapsed) / width));
    }
    for (NSDictionary *range in payload[@"completedRanges"]) {
        if ([range[@"lane"] isEqual:@"background"]) continue;
        NSRange r = NSMakeRange([range[@"loc"] unsignedIntegerValue], [range[@"len"] unsignedIntegerValue]);
        if (!r.length || r.location > text.length || r.length > text.length-r.location) continue;
        CGRect rect = DateLyricsProgressGlyphRect(text, target.font, r, target);
        edge = MAX(edge, CGRectGetMaxX(rect)/width);
    }
    for (NSDictionary *segment in payload[@"progressSegments"]) {
        if ([segment[@"lane"] isEqual:@"background"]) continue;
        NSRange r = NSMakeRange([segment[@"loc"] unsignedIntegerValue], [segment[@"len"] unsignedIntegerValue]);
        if (!r.length || r.location > text.length || r.length > text.length-r.location) continue;
        CGRect rect = DateLyricsProgressGlyphRect(text, target.font, r, target);
        if (CGRectIsEmpty(rect)) continue;
        double begin = [segment[@"begin"] doubleValue], end = [segment[@"end"] doubleValue];
        double fraction = end > begin ? MIN(1.0, MAX(0.0, (elapsed-begin)/(end-begin))) : 1.0;
        CGFloat start = MIN(1.0, MAX(0.0, CGRectGetMinX(rect)/width));
        CGFloat span = MIN(1.0-start, MAX(0.0, CGRectGetWidth(rect)/width));
        CGFloat feather = MIN(8.0/width, MAX(1.0/width, span*0.5));
        edge = MAX(edge, start + (span+feather)*fraction);
    }
    return MIN(1.0, MAX(0.0, edge));
}

// forecast only the line already on screen. the stateless word resolver can
// cross syllable boundaries without advancing the live cursor or split plan.
static NSDictionary *DateLyricsWakeFillPayload(UILabel *target, double elapsed) {
    NSDictionary *payload = gDateLyricsCurrentPayload;
    if (gDateLyricsCurrentScore.trackId == [gDateLyricsLocalAnchor[@"trackId"] integerValue]) {
        NSArray<DateLyricsTimedLine *> *lines = gDateLyricsCurrentScore.lines;
        for (NSUInteger i = 0; i < lines.count; i++) {
            DateLyricsTimedLine *line = DateLyricsGetFilteredLine(lines[i]), *after = nil;
            if (!line || ![payload[@"lineId"] isEqual:@(line.begin)]) continue;
            // awake, the last words are lit in time for the next line.
            for (NSUInteger k = i + 1; k < lines.count && !after; k++) {
                DateLyricsTimedLine *next = DateLyricsGetFilteredLine(lines[k]);
                if (next.begin > line.begin) after = next;
            }
            if (after && DateLyricsTransitionsAvailable())
                line = DateLyricsLineLeaving(line, after.begin - DateLyricsLeadForNextLine(i, after.begin, NULL) + DateLyricsSungLead(line));
            double lead = DateLyricsSungLead(line);
            NSMutableDictionary *found = [DateLyricsResolveWordPayloadFullScan(line, elapsed + lead, NULL, NULL) mutableCopy];
            if (lead > 0.0) found[@"lead"] = @(lead);
            payload = found ?: payload;
            break;
        }
    }
    if (gDateLyricsForceLowercase) payload = DateLyricsPayloadByApplyingLowercaseSafely(payload);
    NSString *text = payload[@"text"];
    NSString *visibleText = target.attributedText.string ?: target.text;
    if ([text isEqualToString:visibleText]) return payload;

    DateLyricsSplitPlan *plan = objc_getAssociatedObject(target, kDateLyricsSplitPlanKey);
    if (!gDateLyricsSplitLongLines || ![plan.text isEqualToString:text] ||
        plan.trackId != [gDateLyricsLocalAnchor[@"trackId"] integerValue] ||
        plan.lastIndex >= plan.segments.count) return nil;
    NSRange visible = [plan.segments[plan.lastIndex] rangeValue];
    if (visible.location > text.length || visible.length > text.length - visible.location ||
        ![[text substringWithRange:visible] isEqualToString:visibleText]) return nil;
    NSMutableDictionary *mapped = [payload mutableCopy];
    mapped[@"text"] = visibleText;
    for (NSString *key in @[@"completedRanges", @"progressSegments"]) {
        NSMutableArray *ranges = [NSMutableArray array];
        for (NSDictionary *entry in payload[key]) {
            NSRange range = NSMakeRange([entry[@"loc"] unsignedIntegerValue], [entry[@"len"] unsignedIntegerValue]);
            if (range.location > text.length || range.length > text.length - range.location) continue;
            NSRange intersection = NSIntersectionRange(visible, range);
            if (!intersection.length) continue;
            NSMutableDictionary *part = [entry mutableCopy];
            part[@"loc"] = @(intersection.location - visible.location);
            part[@"len"] = @(intersection.length);
            [ranges addObject:part];
        }
        mapped[key] = ranges;
    }
    mapped[@"units"] = DateLyricsSungUnitsInRange(payload[@"units"], visible);
    if (payload[@"sweeps"]) {
        mapped[@"sweeps"] = DateLyricsSungSweepsInUnits(payload[@"sweeps"], mapped[@"units"]);
        mapped[@"sweep"] = [mapped[@"sweeps"] firstObject];
    }
    return mapped;
}

// one display transition owns one window. new lyrics inherit its remaining
// time instead of making the outgoing line race a predicted lyric boundary.
// a moment after locking, usually 0.85 s, ios redraws the screen itself. the way in is done just
// before that, or the two show up as a flash. every lock measures it for the next one.

static NSTimeInterval DateLyricsAODEntryForRedraw(NSTimeInterval redraw, NSTimeInterval current) {
    if (redraw < 0.3 || redraw > 1.5) return current; // a quick relock, or not this redraw
    return MIN(0.7, MAX(0.45, redraw - 0.15));
}

static NSTimeInterval DateLyricsDisplayHandoffDuration(CFTimeInterval deadline, CFTimeInterval now) {
    return deadline > 0 ? MIN(0.85, MAX(0.0, deadline - now)) : 0.85;
}

@interface DateLyricsDisplayMorph : NSObject
@property (nonatomic, weak) _UIAnimatingLabel *label;
@property (nonatomic, strong) UIView *snapshot;
@property (nonatomic, strong) id lineID;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) CGFloat edge;
@property (nonatomic, assign) BOOL wordTimed;
@property (nonatomic, strong) UIView *marqueeTrack;
@property (nonatomic, strong) UILabel *marqueeFill;
@property (nonatomic, assign) CGFloat marqueeX;
@property (nonatomic, assign) CGFloat marqueeVelocity;
@property (nonatomic, assign) CGFloat scale;     // smaller on always-on when the line is long. zero means full size
@property (nonatomic, assign) CGFloat clipLeft;  // the piece of the line that shows, while only a piece does
@property (nonatomic, assign) CGFloat clipRight;
@property (nonatomic, strong) CALayer *clip;
@property (nonatomic, copy) NSString *shown;     // what the label itself says. text is always the whole line
@property (nonatomic, assign) BOOL capturedMarquee;
@property (nonatomic, assign) BOOL interrupted;
@property (nonatomic, assign) BOOL enteringAOD;
@property (nonatomic, assign) NSInteger trackID;
@property (nonatomic, assign) CFTimeInterval deadline;
@property (nonatomic, strong) CAGradientLayer *fillMask;
@property (nonatomic, copy) NSDictionary<NSString *, NSDictionary *> *laneStarts;
@property (nonatomic, strong) DateLyricsSungLine *sung; // the lit line itself, which then takes the place of both labels
@property (nonatomic, copy) NSDictionary<NSString *, CAGradientLayer *> *laneMasks;
@end
@implementation DateLyricsDisplayMorph
@end

// a line that starts in the last moments of a hand-off comes in the normal way: its own fill would
// have to rush across in a few frames.
static BOOL DateLyricsDisplayMorphCanContinue(DateLyricsDisplayMorph *morph) {
    return morph && DateLyricsRenderingActive() && gDateLyricsEnabled && gDateLyricsAODEnabled &&
        morph.enteringAOD == gDateLyricsAlwaysOnDisplay &&
        morph.trackID == [gDateLyricsLocalAnchor[@"trackId"] integerValue] &&
        morph.deadline > CACurrentMediaTime() + 0.25;
}

static void DateLyricsCancelDisplayMorph(_UIAnimatingLabel *label) {
    DateLyricsDisplayMorph *morph = objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey);
    [morph.snapshot.layer removeAllAnimations];
    [morph.marqueeTrack.layer removeAllAnimations];
    [morph.fillMask removeAllAnimations];
    for (CAGradientLayer *mask in morph.laneMasks.allValues) [mask removeAllAnimations];
    [morph.snapshot removeFromSuperview];
    if (morph.marqueeTrack) label.alpha = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey) ? 0.0 : 1.0;
    UIView *parked = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
    parked.hidden = NO;
    objc_setAssociatedObject(label, kDateLyricsDisplayMorphKey, nil, OBJC_ASSOCIATION_ASSIGN);
}

static BOOL DateLyricsMarqueeAvailableForLabel(_UIAnimatingLabel *label) {
    return DateLyricsMarqueeAvailable() && !objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey);
}

// arabic, hebrew and related scripts. the first letter decides, as it does for the text itself.
static BOOL DateLyricsTextIsRightToLeft(NSString *text) {
    NSRange letter = [text rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet];
    if (letter.location == NSNotFound) return NO;
    unichar first = [text characterAtIndex:letter.location];
    return (first >= 0x0590 && first <= 0x08FF) || (first >= 0xFB1D && first <= 0xFDFF) || (first >= 0xFE70 && first <= 0xFEFC);
}

// aod payloads deliberately omit word timing. check the filtered source line
// so mixed scores and lines reached while already dim retain the right policy.
static BOOL DateLyricsCurrentLineSupportsFillHandoff(void) {
    if (gDateLyricsCurrentPayload[@"break"]) return NO; // always-on has its own pictures
    if (DateLyricsTextIsRightToLeft(gDateLyricsCurrentPayload[@"text"])) return NO;
    if ([gDateLyricsCurrentPayload[@"wordTimed"] boolValue]) return YES;
    id lineID = gDateLyricsCurrentPayload[@"lineId"];
    for (DateLyricsTimedLine *source in gDateLyricsCurrentScore.lines) {
        DateLyricsTimedLine *line = DateLyricsGetFilteredLine(source);
        if (line && [lineID isEqual:@(line.begin)]) return DateLyricsLineHasWordTiming(line);
    }
    return NO;
}

// use the same visible mask for the frozen glyph copy and its fill endpoint.
// before the first display commit, the model already holds the future target.
static NSArray *DateLyricsDisplayedProgressLocations(CAGradientLayer *mask) {
    CAGradientLayer *presentation = (CAGradientLayer *)mask.presentationLayer;
    NSArray *locations = presentation.locations;
    if (locations.count != 4) {
        CAAnimation *animation = [mask animationForKey:@"DateLyricsProgressFill"];
        if ([animation isKindOfClass:CABasicAnimation.class]) locations = [(CABasicAnimation *)animation fromValue];
        else if ([animation isKindOfClass:CAKeyframeAnimation.class]) locations = [(CAKeyframeAnimation *)animation values].firstObject;
        if (locations.count != 4) locations = mask.locations;
    }
    return locations;
}

static UILabel *DateLyricsCopyHandoffLabel(UILabel *source) {
    UILabel *copy = [[UILabel alloc] initWithFrame:source.frame];
    copy.font = source.font; copy.textAlignment = source.textAlignment;
    copy.numberOfLines = source.numberOfLines; copy.lineBreakMode = source.lineBreakMode;
    copy.adjustsFontSizeToFitWidth = source.adjustsFontSizeToFitWidth;
    copy.minimumScaleFactor = source.minimumScaleFactor;
    copy.textColor = source.textColor; copy.backgroundColor = UIColor.clearColor;
    copy.attributedText = DateLyricsLetters(source);
    if (!copy.attributedText) copy.text = source.text;
    DateLyricsSplitPlan *plan = objc_getAssociatedObject(source, kDateLyricsSplitPlanKey);
    if (plan) objc_setAssociatedObject(copy, kDateLyricsSplitPlanKey, plan, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return copy;
}


// sample the same linear keyframes used by the live marquee. if core
// animation has no presentation layer yet, its model is the eventual endpoint
// and is not a usable handoff position.
static CGFloat DateLyricsLinearMarqueeSample(NSArray<NSNumber *> *values, NSArray<NSNumber *> *times, double phase, CGFloat *slope) {
    if (slope) *slope = 0;
    if (!values.count) return 0;
    if (values.count == 1) return values.firstObject.doubleValue;
    if (phase >= 1) return values.lastObject.doubleValue;
    phase = MAX(0.0, phase);
    BOOL explicitTimes = times.count == values.count;
    for (NSUInteger i = 1; i < values.count; i++) {
        double begin = explicitTimes ? times[i-1].doubleValue : (double)(i-1)/(values.count-1);
        double end = explicitTimes ? times[i].doubleValue : (double)i/(values.count-1);
        if (phase > end && i+1 < values.count) continue;
        if (end <= begin) return values[i].doubleValue;
        double delta = values[i].doubleValue - values[i-1].doubleValue;
        if (slope) *slope = delta/(end-begin);
        return values[i-1].doubleValue + delta*MIN(1.0, MAX(0.0, (phase-begin)/(end-begin)));
    }
    return values.lastObject.doubleValue;
}

static void DateLyricsCaptureMarqueeMotion(CALayer *layer, CGFloat *position, CGFloat *velocity) {
    *position = [[layer valueForKeyPath:@"transform.translation.x"] doubleValue]; *velocity = 0;
    CAAnimation *animation = [layer animationForKey:@"DateLyricsMarquee"] ?: [layer animationForKey:@"DateLyricsMarqueeToEnd"];
    BOOL settling = NO;
    if (!animation) { animation = [layer animationForKey:@"DateLyricsMarqueeSettle"]; settling = animation != nil; }
    if (animation.duration > 0) {
        double local = [layer convertTime:CACurrentMediaTime() fromLayer:nil];
        double phase = ((local-animation.beginTime)*animation.speed + animation.timeOffset)/animation.duration;
        double t = MIN(1.0, MAX(0.0, phase));
        NSArray *values = nil, *times = nil;
        if ([animation isKindOfClass:CAKeyframeAnimation.class]) {
            values = [(CAKeyframeAnimation *)animation values]; times = [(CAKeyframeAnimation *)animation keyTimes];
        } else if ([animation isKindOfClass:CABasicAnimation.class]) {
            values = @[([(CABasicAnimation *)animation fromValue] ?: @(*position)), ([(CABasicAnimation *)animation toValue] ?: @(*position))];
        }
        if (values.count) {
            CGFloat slope = 0;
            *position = DateLyricsLinearMarqueeSample(values, times, settling ? 1-(1-t)*(1-t) : phase, &slope);
            *velocity = phase >= 0 && phase < 1 ? slope*animation.speed*layer.speed/animation.duration*(settling ? 2*(1-t) : 1) : 0;
        }
    }
    CALayer *visible = layer.presentationLayer;
    if (visible) *position = [[visible valueForKeyPath:@"transform.translation.x"] doubleValue];
}

// a cubic continuation inherits the live speed and comes to rest at the aod
// endpoint. limit only speeds that would overshoot the remaining distance.
static CGFloat DateLyricsMarqueeContinuationX(CGFloat start, CGFloat end, CGFloat velocity, double duration, double phase) {
    double t = MIN(1.0, MAX(0.0, phase));
    double distance = end-start;
    if (fabs(distance) < 0.001 || duration <= 0) return end;
    double tangent = velocity*duration/distance;
    tangent = MIN(3.0, MAX(0.0, tangent));
    double eased = (-2*t*t*t+3*t*t) + tangent*(t*t*t-2*t*t+t);
    return start + distance*eased;
}

// a fill can reverse direction mid-handoff. retain its signed speed through
// the turn and meet the live fill's speed at the predicted wake destination.
static CGFloat DateLyricsHandoffCurve(CGFloat start, CGFloat end, CGFloat startVelocity, CGFloat endVelocity, double duration, double phase) {
    double t = MIN(1.0, MAX(0.0, phase)), t2 = t * t, t3 = t2 * t;
    if (duration <= 0) return end;
    return (2*t3-3*t2+1)*start + (-2*t3+3*t2)*end + (t3-2*t2+t)*startVelocity*duration + (t3-t2)*endVelocity*duration;
}
static CGFloat DateLyricsFillHandoffEdge(CGFloat start, CGFloat end, CGFloat startVelocity, CGFloat endVelocity, double duration, double phase) {
    return MIN(1.0, MAX(0.0, DateLyricsHandoffCurve(start, end, startVelocity, endVelocity, duration, phase)));
}


// presentation owns the visible position. when unavailable, sample the running
// linear/keyframed fill at its current time instead of rewinding to fromvalue.
static NSArray *DateLyricsCaptureFillMotion(CAGradientLayer *mask, NSString *key, CGFloat *velocity) {
    *velocity = 0;
    CAAnimation *animation = [mask animationForKey:key];
    BOOL settling = NO;
    if (!animation && [key isEqual:@"DateLyricsProgressFill"]) {
        animation = [mask animationForKey:@"DateLyricsProgressSettle"];
        settling = animation != nil;
    }
    NSArray *locations = mask.locations;
    if (animation.duration > 0) {
        double local = [mask convertTime:CACurrentMediaTime() fromLayer:nil];
        double phase = ((local - animation.beginTime) * animation.speed + animation.timeOffset) / animation.duration;
        double samplePhase = settling ? 1.0 - pow(1.0 - MIN(1.0, MAX(0.0, phase)), 2) : phase;
        NSArray *values = nil, *times = nil;
        if ([animation isKindOfClass:CAKeyframeAnimation.class]) {
            values = [(CAKeyframeAnimation *)animation values]; times = [(CAKeyframeAnimation *)animation keyTimes];
        } else if ([animation isKindOfClass:CABasicAnimation.class]) {
            id from = [(CABasicAnimation *)animation fromValue], to = [(CABasicAnimation *)animation toValue];
            if ([from isKindOfClass:NSArray.class] && [to isKindOfClass:NSArray.class]) values = @[from,to];
        }
        if ([values.firstObject count] == 4 && [values.lastObject count] == 4) {
            NSMutableArray *sampled = [NSMutableArray array];
            for (NSUInteger stop = 0; stop < 4; stop++) {
                NSMutableArray *points = [NSMutableArray array];
                for (NSArray *frame in values) [points addObject:frame[stop]];
                CGFloat slope = 0;
                [sampled addObject:@(DateLyricsLinearMarqueeSample(points, times, samplePhase, &slope))];
                if (stop == 2 && phase >= 0 && phase < 1)
                    *velocity = slope * animation.speed * mask.speed / animation.duration * (settling ? 2 * (1 - phase) : 1);
            }
            locations = sampled;
        }
    }
    NSArray *visible = [(CAGradientLayer *)mask.presentationLayer locations];
    // a recycled word slot can still expose its previous presentation frame.
    // reject that stale frame instead of dragging the new word's edge backward.
    BOOL plausible = visible.count == 4 && (locations.count != 4 || !animation ||
        fabs([visible[2] doubleValue] - [locations[2] doubleValue]) <= MAX(0.02, fabs(*velocity) * 0.05));
    return plausible ? visible : locations;
}

static NSDictionary *DateLyricsCaptureLaneStart(_UIAnimatingLabel *owner, UILabel *target, NSString *lane) {
    CGFloat edge = 0, soft = 0, velocity = 0;
    CGFloat width = CGRectGetWidth(target.bounds);
    NSDictionary *payload = DateLyricsWakeFillPayload(target, DateLyricsCurrentRenderElapsed());
    NSString *text = target.attributedText.string ?: target.text;
    for (NSDictionary *range in payload[@"completedRanges"]) {
        if (![(range[@"lane"] ?: @"foreground") isEqual:lane]) continue;
        NSRange r = NSMakeRange([range[@"loc"] unsignedIntegerValue], [range[@"len"] unsignedIntegerValue]);
        if (!r.length || r.location > text.length || r.length > text.length - r.location || width <= 1) continue;
        CGRect rect = DateLyricsProgressGlyphRect(text, target.font, r, target);
        if (!CGRectIsEmpty(rect)) edge = MAX(edge, CGRectGetMaxX(rect) / width);
    }
    soft = edge;
    for (DateLyricsProgressOverlaySlot *slot in objc_getAssociatedObject(owner, kDateLyricsProgressSlotPoolKey)) {
        if (!slot.inUse || slot.overlayLabel.hidden || slot.renderTarget != target || ![slot.lane isEqual:lane]) continue;
        CGFloat speed = 0;
        NSArray *locations = DateLyricsCaptureFillMotion(slot.maskLayer, @"DateLyricsProgressFill", &speed);
        if (locations.count == 4 && [locations[2] doubleValue] >= edge) {
            edge = [locations[2] doubleValue]; soft = [locations[1] doubleValue]; velocity = speed;
        }
    }
    return @{@"edge": @(MIN(1.0, MAX(0.0, edge))), @"soft": @(MIN(edge, MAX(0.0, soft))), @"velocity": @(velocity)};
}

// where the light of each voice is. one that has not begun has none.
static NSDictionary *DateLyricsCaptureVoiceStarts(_UIAnimatingLabel *owner) {
    NSMutableDictionary *starts = [NSMutableDictionary dictionary];
    for (DateLyricsProgressOverlaySlot *slot in objc_getAssociatedObject(owner, kDateLyricsProgressSlotPoolKey)) {
        if (!slot.inUse || !slot.sungLine || slot.overlayLabel.hidden) continue;
        CGFloat velocity = 0;
        NSArray *locations = DateLyricsCaptureFillMotion(slot.maskLayer, @"DateLyricsProgressFill", &velocity);
        if (locations.count == 4) starts[slot.lane] = @{@"edge": locations[2], @"soft": locations[1], @"velocity": @(velocity)};
    }
    return starts;
}

// resolve each stream independently; an ad-lib further along the glyph run
// must never pull the foreground's edge forward (or the reverse).
static CGFloat DateLyricsPredictedLaneEdge(UILabel *target, NSString *lane, double elapsed, double duration) {
    elapsed += duration * MAX(0.0, [gDateLyricsLocalAnchor[@"rate"] doubleValue]);
    NSDictionary *payload = DateLyricsWakeFillPayload(target, elapsed);
    if (!payload) return 1;
    NSMutableDictionary *onlyLane = [payload mutableCopy];
    for (NSString *key in @[@"completedRanges", @"progressSegments"]) {
        NSMutableArray *ranges = [NSMutableArray array];
        for (NSDictionary *range in payload[key]) {
            if (![(range[@"lane"] ?: @"foreground") isEqual:lane]) continue;
            NSMutableDictionary *entry = [range mutableCopy]; entry[@"lane"] = @"foreground";
            [ranges addObject:entry];
        }
        onlyLane[key] = ranges;
    }
    return DateLyricsWakeTrackFillEdge(target, onlyLane, elapsed);
}

static CGFloat DateLyricsVisibleScale(CALayer *layer) {
    CGFloat scale = [[(layer.presentationLayer ?: layer) valueForKeyPath:@"transform.scale.x"] doubleValue];
    return scale > 0.01 ? scale : 1;
}

// how a line stands on the glass: where its track is, its size, and which piece of it shows.
// always-on and the way in and out of it all use this, so there is nothing to swap at the end.
typedef struct { CGFloat x, scale, left, right; } DateLyricsLineLook;

static DateLyricsLineLook DateLyricsLookForPiece(NSString *line, NSRange piece, UIFont *font, CGFloat viewport, NSTextAlignment alignment) {
    CGFloat whole = DateLyricsMeasuredLineWidth(line, font);
    DateLyricsLineLook look = {0, 1, 0, whole};
    if (piece.length < line.length) {
        // measured up to its end, because a space at the end of a text has no width.
        look.right = DateLyricsMeasuredLineWidth([line substringToIndex:NSMaxRange(piece)], font);
        look.left = piece.location ? MAX(0, look.right - DateLyricsMeasuredLineWidth([line substringWithRange:piece], font)) : 0;
    }
    CGFloat width = look.right - look.left;
    if (width > viewport + 0.5) look.scale = viewport / width;
    CGFloat room = viewport - width * look.scale;
    CGFloat begin = alignment == NSTextAlignmentCenter ? room / 2 : alignment == NSTextAlignmentRight ? room : 0;
    // the track shrinks around its own middle.
    look.x = begin - whole / 2 * (1 - look.scale) - look.left * look.scale;
    return look;
}

// from one place to another. what scrolls keeps its speed at first and loses it on the way.
static CGFloat DateLyricsSettleX(CGFloat start, CGFloat end, CGFloat velocity, double duration, double t) {
    return start + (end - start) * t * t * (3 - 2 * t) + velocity * duration * t * (1 - t) * (1 - t);
}

static CATransform3D DateLyricsLookTransform(CGFloat x, CGFloat scale) {
    return CATransform3DScale(CATransform3DMakeTranslation(x, 0, 0), scale, scale, 1);
}

// where the words on the label are in the whole line. not found when they belong to another line.
static NSRange DateLyricsPieceOfLine(NSString *line, NSString *shown, UILabel *label) {
    if (!line.length || !shown.length) return NSMakeRange(NSNotFound, 0);
    if ([line isEqualToString:shown]) return NSMakeRange(0, line.length);
    DateLyricsSplitPlan *plan = objc_getAssociatedObject(label, kDateLyricsSplitPlanKey);
    if ([plan.text isEqualToString:line] && plan.lastIndex < plan.segments.count) {
        NSRange range = plan.segments[plan.lastIndex].rangeValue;
        if (NSMaxRange(range) <= line.length && [[line substringWithRange:range] isEqualToString:shown]) return range;
    }
    NSNumber *part = DateLyricsCurrentRenderablePayload()[@"partLoc"];
    if (part && part.unsignedIntegerValue + shown.length <= line.length) {
        NSRange range = NSMakeRange(part.unsignedIntegerValue, shown.length);
        if ([[line substringWithRange:range] isEqualToString:shown]) return range;
    }
    return [line rangeOfString:shown];
}

static NSString *DateLyricsWholeLine(void) {
    NSDictionary *payload = gDateLyricsCurrentPayload;
    if (gDateLyricsForceLowercase) payload = DateLyricsPayloadByApplyingLowercaseSafely(payload);
    return payload[@"text"];
}

static DateLyricsSungLine *DateLyricsTakeSungLine(_UIAnimatingLabel *label, BOOL fill);

static void DateLyricsCaptureFillHandoff(DateLyricsDisplayMorph *morph, _UIAnimatingLabel *label) {
    UIView *sourceTrack = objc_getAssociatedObject(label, kDateLyricsMarqueeTrackKey);
    UILabel *sourceText = objc_getAssociatedObject(label, kDateLyricsMarqueeContentLabelKey);
    BOOL scrolling = sourceTrack && sourceText;
    morph.capturedMarquee = scrolling;
    if (!scrolling) sourceText = label;
    if (CGRectGetWidth(sourceText.bounds) < 1.0) return;
    morph.laneStarts = @{@"foreground": DateLyricsCaptureLaneStart(label, sourceText, @"foreground"),
                         @"background": DateLyricsCaptureLaneStart(label, sourceText, @"background")};
    if (DateLyricsSungLineForLabel(label).voices.count > 1) morph.laneStarts = DateLyricsCaptureVoiceStarts(label);
    UIView *container = [[UIView alloc] initWithFrame:label.frame]; container.clipsToBounds = YES;
    // uiview.frame includes the live marquee transform. copy untransformed
    // geometry so the captured translation is applied exactly once.
    UIView *track = [[UIView alloc] initWithFrame:CGRectZero];
    track.bounds = scrolling ? sourceTrack.bounds : sourceText.bounds;
    track.center = scrolling ? sourceTrack.center : CGPointMake(CGRectGetMidX(container.bounds), CGRectGetMidY(container.bounds));
    UILabel *base = DateLyricsCopyHandoffLabel(sourceText);
    if (!scrolling) base.frame = sourceText.bounds;
    if (gDateLyricsAlwaysOnDisplay && morph.wordTimed) {
        NSMutableAttributedString *dim = [base.attributedText mutableCopy];
        [dim addAttribute:NSForegroundColorAttributeName value:DateLyricsUnsungColor(DateLyricsBaseTextColorForLabel(label)) range:NSMakeRange(0, dim.length)];
        base.attributedText = dim;
        morph.laneStarts = nil; // aod starts both streams fully revealed.
    }
    [track addSubview:base];
    // the lane masks recreate the captured active fills. keeping extra frozen
    // overlays underneath would double their translucent feather pixels.
    morph.edge = morph.wordTimed ? [morph.laneStarts[@"foreground"][@"edge"] doubleValue] : 1.0;
    if (gDateLyricsAlwaysOnDisplay) morph.edge = 1.0;
    if (scrolling) {
        CGFloat x = 0, velocity = 0;
        DateLyricsCaptureMarqueeMotion(sourceTrack.layer, &x, &velocity);
        morph.marqueeX = x; morph.marqueeVelocity = velocity;
    }
    morph.scale = scrolling ? DateLyricsVisibleScale(sourceTrack.layer) : 1;
    [container addSubview:track];
    UILabel *filled = DateLyricsCopyHandoffLabel(sourceText);
    if (!scrolling) filled.frame = sourceText.bounds;
    base.adjustsFontSizeToFitWidth = filled.adjustsFontSizeToFitWidth = NO; // the track itself shrinks
    NSString *line = DateLyricsWholeLine(), *shown = label.attributedText.string ?: label.text;
    NSRange piece = DateLyricsPieceOfLine(line, shown, label);
    CGFloat viewport = CGRectGetWidth(label.bounds), whole = piece.length ? DateLyricsMeasuredLineWidth(line, label.font) : 0;
    if (!scrolling && whole > viewport + 0.5) {
        // the label only shows a piece, or an ellipsis. put the whole line behind it, at the same place.
        BOOL cut = piece.length == line.length;
        DateLyricsLineLook look = DateLyricsLookForPiece(line, piece, label.font, viewport, label.textAlignment);
        if (cut && !gDateLyricsAlwaysOnDisplay) look = (DateLyricsLineLook){0, 1, 0, whole};
        track.bounds = CGRectMake(0, 0, whole, CGRectGetHeight(label.bounds));
        track.center = CGPointMake(whole / 2, CGRectGetHeight(label.bounds) / 2);
        for (UILabel *part in @[base, filled]) {
            NSDictionary *style = part.attributedText.length ? [part.attributedText attributesAtIndex:part.attributedText.length - 1 effectiveRange:NULL] : nil;
            part.attributedText = [[NSAttributedString alloc] initWithString:line attributes:style];
            part.textAlignment = NSTextAlignmentLeft; part.lineBreakMode = NSLineBreakByClipping; part.frame = track.bounds;
        }
        UIColor *color = DateLyricsBaseTextColorForLabel(label);
        NSMutableAttributedString *behind = [base.attributedText mutableCopy];
        [behind addAttribute:NSForegroundColorAttributeName value:morph.wordTimed ? DateLyricsUnsungColor(color) : color range:NSMakeRange(0, behind.length)];
        base.attributedText = behind;
        NSMutableDictionary *starts = [NSMutableDictionary dictionary];
        for (NSString *lane in morph.laneStarts) {
            // from the label's own measure to that of the whole line.
            NSDictionary *was = morph.laneStarts[lane];
            CGFloat move = -look.x;
            starts[lane] = @{@"edge": @(MIN(1, MAX(0, ([was[@"edge"] doubleValue] * viewport + move) / whole))),
                             @"soft": @(MIN(1, MAX(0, ([was[@"soft"] doubleValue] * viewport + move) / whole))),
                             @"velocity": @([was[@"velocity"] doubleValue] * viewport / whole)};
        }
        if (starts.count) { morph.laneStarts = starts; morph.edge = [starts[@"foreground"][@"edge"] doubleValue]; }
        morph.marqueeX = look.x; morph.scale = look.scale;
        if (!cut) { morph.clipLeft = look.left; morph.clipRight = look.right; }
        morph.text = line;
        morph.capturedMarquee = YES;
    }
    track.layer.transform = DateLyricsLookTransform(morph.marqueeX, morph.scale);
    NSMutableAttributedString *bright = [filled.attributedText mutableCopy];
    if (!bright) bright = [[NSMutableAttributedString alloc] initWithString:sourceText.text ?: @""];
    [bright addAttribute:NSForegroundColorAttributeName value:DateLyricsColorOver(DateLyricsBaseTextColorForLabel(label), morph.wordTimed) range:NSMakeRange(0, bright.length)];
    filled.attributedText = bright;
    morph.snapshot = container; morph.marqueeTrack = track; morph.marqueeFill = filled;
    // the line that is lit goes along just as it is, light and all.
    BOOL samePlace = scrolling || whole <= viewport + 0.5;
    DateLyricsSungLine *sung = samePlace ? DateLyricsTakeSungLine(label, NO) : nil;
    if (sung) {
        DateLyricsShowLetters(sourceText);
        sung.frame = CGRectOffset(sung.frame, CGRectGetMinX(base.frame), CGRectGetMinY(base.frame));
        [track addSubview:sung];
        morph.sung = sung;
    }
    container.clipsToBounds = !samePlace || scrolling; // its glow reaches past the label
}

// the model already contains its endpoint. reversals must use the visible
// presentation mask, or the animation's start before its first rendered frame.
static CGFloat DateLyricsDisplayedMorphEdge(CAGradientLayer *mask) {
    CAGradientLayer *presentation = (CAGradientLayer *)mask.presentationLayer;
    NSArray *locations = presentation.locations;
    if (locations.count != 4) {
        CABasicAnimation *animation = (CABasicAnimation *)([mask animationForKey:@"DateLyricsMarqueeFinishFill"] );
        locations = [animation isKindOfClass:CABasicAnimation.class] ? animation.fromValue : nil;
        if (locations.count != 4) locations = mask.locations;
    }
    return locations.count == 4 ? MIN(1.0, MAX(0.0, [locations[2] doubleValue])) : 0.0;
}

static DateLyricsDisplayMorph *DateLyricsCaptureInterruptedMorph(_UIAnimatingLabel *label, DateLyricsDisplayMorph *old) {
    NSString *text = label.attributedText.string ?: label.text;
    if ((!old.fillMask && (old.wordTimed || !old.marqueeTrack)) || ![old.lineID isEqual:gDateLyricsCurrentPayload[@"lineId"]] ||
        ![old.text isEqualToString:DateLyricsWholeLine()] || !DateLyricsPieceOfLine(old.text, text, label).length) return nil;
    DateLyricsDisplayMorph *morph = [DateLyricsDisplayMorph new];
    morph.label = label; morph.lineID = old.lineID; morph.text = old.text; morph.interrupted = YES;
    morph.wordTimed = old.wordTimed;
    morph.edge = old.fillMask ? DateLyricsDisplayedMorphEdge(old.fillMask) : 1.0;
    morph.scale = DateLyricsVisibleScale(old.marqueeTrack.layer);
    if (old.clip) {
        CGRect piece = (old.clip.presentationLayer ?: old.clip).frame;
        morph.clipLeft = CGRectGetMinX(piece); morph.clipRight = CGRectGetMaxX(piece);
    }
    NSMutableDictionary *laneStarts = [NSMutableDictionary dictionary];
    for (NSString *lane in old.laneMasks) {
        CGFloat velocity = 0;
        NSArray *locations = DateLyricsCaptureFillMotion(old.laneMasks[lane], @"DateLyricsMarqueeFinishFill", &velocity);
        if (locations.count == 4) laneStarts[lane] = @{@"edge":locations[2], @"soft":locations[1], @"velocity":@(velocity)};
    }
    morph.laneStarts = laneStarts.count ? laneStarts : nil;
    if (laneStarts[@"foreground"]) morph.edge = [laneStarts[@"foreground"][@"edge"] doubleValue];
    UIView *container = [[UIView alloc] initWithFrame:label.frame]; container.clipsToBounds = YES;
    CGRect bounds = old.marqueeTrack ? old.marqueeTrack.bounds : label.bounds;
    UIView *track = [[UIView alloc] initWithFrame:bounds];
    UILabel *source = old.marqueeFill ?: label;
    UILabel *base = DateLyricsCopyHandoffLabel(source); base.frame = bounds;
    NSMutableAttributedString *dim = [base.attributedText mutableCopy];
    UIColor *baseColor = DateLyricsBaseTextColorForLabel(label);
    [dim addAttribute:NSForegroundColorAttributeName value:(morph.wordTimed ? DateLyricsUnsungColor(baseColor) : baseColor) range:NSMakeRange(0, dim.length)];
    base.attributedText = dim; [track addSubview:base];
    UILabel *filled = DateLyricsCopyHandoffLabel(source); filled.frame = bounds;
    NSMutableAttributedString *bright = [filled.attributedText mutableCopy];
    [bright addAttribute:NSForegroundColorAttributeName value:DateLyricsColorOver(baseColor, morph.wordTimed) range:NSMakeRange(0, bright.length)];
    filled.attributedText = bright;
    CGFloat x = 0, velocity = 0;
    DateLyricsCaptureMarqueeMotion(old.marqueeTrack.layer, &x, &velocity);
    morph.marqueeX = x; morph.marqueeVelocity = velocity;
    CGFloat maskWidth = CGRectGetWidth(old.fillMask.frame);
    CGFloat trackWidth = CGRectGetWidth(bounds);
    if (old.fillMask && trackWidth > 1.0 && fabs(maskWidth - trackWidth) > 0.5)
        morph.edge = MIN(1.0, MAX(0.0, (morph.edge * maskWidth - morph.marqueeX) / trackWidth));
    track.layer.transform = DateLyricsLookTransform(morph.marqueeX, morph.scale);
    [container addSubview:track]; morph.snapshot = container;
    morph.marqueeTrack = track; morph.marqueeFill = filled; morph.capturedMarquee = old.capturedMarquee;
    if (old.sung) {
        [old.sung hold];
        [track addSubview:old.sung];
        morph.sung = old.sung;
        container.clipsToBounds = old.snapshot.clipsToBounds;
    }
    return morph;
}

static DateLyricsDisplayMorph *DateLyricsCaptureDisplayMorph(_UIAnimatingLabel *label) {
    DateLyricsDisplayMorph *old = objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey);
    DateLyricsDisplayMorph *interrupted = old ? DateLyricsCaptureInterruptedMorph(label, old) : nil;
    DateLyricsCancelDisplayMorph(label);
    if (interrupted) {
        objc_setAssociatedObject(label, kDateLyricsDisplayMorphKey, interrupted, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return interrupted;
    }
    // the hand-off copies fill and scroll from left to right.
    if (!label.window || !label.superview || DateLyricsTextIsRightToLeft(label.attributedText.string ?: label.text) ||
        ![objc_getAssociatedObject(label, kDateLyricsLabelShowingLyricKey) boolValue] ||
        [objc_getAssociatedObject(label, kDateLyricsAnimatingTransitionKey) boolValue]) return nil;
    BOOL wordTimed = DateLyricsCurrentLineSupportsFillHandoff();
    UIView *source = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey) ?: label;
    // a short line without word times looks the same awake and on always-on.
    NSString *line = DateLyricsWholeLine();
    BOOL settles = DateLyricsPieceOfLine(line, label.attributedText.string ?: label.text, label).length &&
        DateLyricsMeasuredLineWidth(line, label.font) > CGRectGetWidth(label.bounds) + 0.5;
    if (!wordTimed && source == label && !settles) return nil;
    DateLyricsDisplayMorph *morph = [DateLyricsDisplayMorph new];
    morph.label = label;
    morph.lineID = gDateLyricsCurrentPayload[@"lineId"];
    morph.text = label.attributedText.string ?: label.text;
    morph.wordTimed = wordTimed;
    // freeze the marquee's current glyphs and masks in a separate track.
    // its return translation and finish-fill mask run independently.
    // on lock, a translucent uikit snapshot would let the fully bright aod
    // label shine through unfilled glyphs. hide the live label and finish-fill
    // an explicit frozen glyph copy instead. keep the verified wake path.
    if (source != label || ((wordTimed || settles) && label.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionLeftToRight))
        DateLyricsCaptureFillHandoff(morph, label);
    else morph.snapshot = [source snapshotViewAfterScreenUpdates:NO];
    if (!morph.snapshot) return nil;
    morph.snapshot.userInteractionEnabled = NO;
    morph.snapshot.frame = label.frame;
    objc_setAssociatedObject(label, kDateLyricsDisplayMorphKey, morph, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return morph;
}

// the light of a line that is lit word by word goes on from where it is, as fast as it is, to the end of
// the line. on waking it goes back to where the song will be. it is the same line with the same soft
// edge all the way, and the live one takes over from the very same place.
static BOOL DateLyricsMoveSungLine(DateLyricsDisplayMorph *morph, _UIAnimatingLabel *owner, BOOL enteringAOD,
    double elapsed, NSTimeInterval duration, CFTimeInterval start) {
    UILabel *letters = morph.marqueeFill;
    CGFloat width = CGRectGetWidth(letters.bounds);
    NSDictionary *payload = DateLyricsWakeFillPayload(letters, elapsed);
    double rate = MAX(0.0, [gDateLyricsLocalAnchor[@"rate"] doubleValue]), t = elapsed + [payload[@"lead"] doubleValue];
    DateLyricsSungLine *sung = morph.sung;
    if (!sung && [payload[@"units"] count]) {
        sung = [[DateLyricsSungLine alloc] initWithLabel:letters text:letters.attributedText.string font:letters.font units:payload[@"units"]];
        if (enteringAOD) [sung singAt:t moving:NO jump:YES]; else [sung beginStill];
        sung.frame = CGRectOffset(sung.frame, CGRectGetMinX(letters.frame), CGRectGetMinY(letters.frame));
        if (sung) [morph.marqueeTrack addSubview:sung];
    }
    if (!sung || width < 1.0) return NO;
    morph.sung = sung;
    for (UIView *part in morph.marqueeTrack.subviews) if (part != sung) part.hidden = YES;
    for (UIView *part in sung.subviews) [part removeFromSuperview];
    UIColor *color = DateLyricsBaseTextColorForLabel(owner);
    sung.color = color;
    CGFloat feather = DateLyricsSungFeather(letters.font);
    double later = t + rate * duration;
    NSMutableArray<CGFloat (^)(double)> *lights = [NSMutableArray array];
    NSMutableDictionary *masks = [NSMutableDictionary dictionary];
    for (DateLyricsSungVoice *voice in sung.voices) {
        UIView *bright = [[UIView alloc] initWithFrame:voice.brightFrame];
        bright.backgroundColor = DateLyricsColorOver(color, YES);
        [sung addSubview:bright];
        CGFloat all = voice.heads.lastObject.doubleValue;
        CGFloat from = enteringAOD ? DateLyricsSungHeadAt(voice.units, voice.heads, t) : all, velocity = 0.0;
        NSDictionary *captured = morph.laneStarts[voice.lane];
        CGFloat edge = [captured[@"edge"] doubleValue], soft = [captured[@"soft"] doubleValue];
        if (edge > soft || soft > 0.9999) { // at the end of the label only the soft side still tells how far it is
            from = MIN(all, edge > 0.9999 ? soft * width + feather : edge * width);
            velocity = [captured[@"velocity"] doubleValue] * width;
        }
        CGFloat to = enteringAOD ? all : DateLyricsSungHeadAt(voice.units, voice.heads, later);
        CGFloat toVelocity = enteringAOD ? 0.0 : (DateLyricsSungHeadAt(voice.units, voice.heads, later + 0.01 * rate) - to) / 0.01;
        if (enteringAOD) velocity = MIN(velocity, 3.0 * (to - from) / duration); // never past the end and back
        CGFloat (^light)(double) = ^CGFloat(double part) { return DateLyricsHandoffCurve(from, to, velocity, toVelocity, duration, part); };
        [lights addObject:light];
        CAGradientLayer *mask = [CAGradientLayer layer];
        mask.frame = voice.lightFrame;
        mask.startPoint = CGPointMake(0.0, 0.5); mask.endPoint = CGPointMake(1.0, 0.5);
        mask.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor, (id)UIColor.clearColor.CGColor];
        NSMutableArray *values = [NSMutableArray array];
        for (NSUInteger i = 0; i <= 60; i++) [values addObject:DateLyricsSweepLocations(light(i / 60.0) / width, feather / width, 0.0, 1.0)];
        mask.locations = values.lastObject;
        bright.layer.mask = mask;
        CAKeyframeAnimation *fill = [CAKeyframeAnimation animationWithKeyPath:@"locations"];
        fill.values = values; fill.duration = duration; fill.calculationMode = kCAAnimationLinear;
        fill.beginTime = [mask convertTime:start fromLayer:nil];
        fill.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
        [mask addAnimation:fill forKey:@"DateLyricsMarqueeFinishFill"];
        masks[voice.lane] = mask;
        if (!morph.fillMask || voice == sung.voices.firstObject) morph.fillMask = mask;
    }
    morph.laneMasks = masks;
    [sung turnStill:enteringAOD at:t rate:rate start:start takes:duration light:^CGFloat(NSUInteger voice, double part) { return lights[voice](part); }];
    return YES;
}

// lines with overlapping voices, and letters that are not lit one by one.
static void DateLyricsAnimateHandoffLanes(DateLyricsDisplayMorph *morph, _UIAnimatingLabel *owner,
    BOOL enteringAOD, double elapsed, NSTimeInterval duration, CFTimeInterval start) {
    UILabel *foreground = morph.marqueeFill;
    NSDictionary *complete = DateLyricsWakeFillPayload(foreground, DBL_MAX);
    NSMutableArray<NSValue *> *backgroundRanges = [NSMutableArray array];
    NSString *text = foreground.attributedText.string ?: foreground.text;
    for (NSDictionary *entry in complete[@"completedRanges"]) {
        if (![entry[@"lane"] isEqual:@"background"]) continue;
        NSRange range = NSMakeRange([entry[@"loc"] unsignedIntegerValue], [entry[@"len"] unsignedIntegerValue]);
        if (range.length && range.location <= text.length && range.length <= text.length - range.location)
            [backgroundRanges addObject:[NSValue valueWithRange:range]];
    }
    NSMutableDictionary *masks = [NSMutableDictionary dictionary];
    UIColor *color = DateLyricsColorOver(DateLyricsBaseTextColorForLabel(owner), morph.wordTimed);
    for (NSString *lane in backgroundRanges.count ? @[@"foreground",@"background"] : @[@"foreground"]) {
        BOOL background = [lane isEqual:@"background"];
        UILabel *filled = background ? DateLyricsCopyHandoffLabel(foreground) : foreground;
        NSMutableAttributedString *bright = [foreground.attributedText mutableCopy];
        [bright addAttribute:NSForegroundColorAttributeName value:background ? UIColor.clearColor : color range:NSMakeRange(0, bright.length)];
        for (NSValue *value in backgroundRanges)
            [bright addAttribute:NSForegroundColorAttributeName value:background ? color : UIColor.clearColor range:value.rangeValue];
        filled.attributedText = bright;
        NSDictionary *captured = morph.laneStarts[lane];
        CGFloat edge = captured ? [captured[@"edge"] doubleValue] : (enteringAOD ? morph.edge : 1.0);
        CGFloat soft = captured ? [captured[@"soft"] doubleValue] : edge;
        CGFloat velocity = captured ? [captured[@"velocity"] doubleValue] : 0;
        if (background && enteringAOD) {
            // an unstarted ad-lib begins at its own first glyph immediately,
            // not after the foreground sweep reaches its place in the string.
            CGFloat beginning = 1.0, width = CGRectGetWidth(filled.bounds);
            for (NSValue *value in backgroundRanges) {
                CGRect rect = DateLyricsProgressGlyphRect(text, filled.font, value.rangeValue, filled);
                if (width > 1 && !CGRectIsEmpty(rect)) beginning = MIN(beginning, CGRectGetMinX(rect) / width);
            }
            if (edge < beginning) { edge = beginning; soft = beginning; velocity = 0; }
        }
        CGFloat end = enteringAOD ? 1.0 : DateLyricsPredictedLaneEdge(filled, lane, elapsed, duration);
        CGFloat endVelocity = enteringAOD ? 0.0 : MAX(0.0,
            (DateLyricsPredictedLaneEdge(filled, lane, elapsed, duration + 0.01) - end) / 0.01);
        CGFloat feather = MIN(8.0 / MAX(1.0, CGRectGetWidth(filled.bounds)), 0.08);
        if (complete[@"units"] && !background) feather = DateLyricsSungFeather(filled.font) / MAX(1.0, CGRectGetWidth(filled.bounds));
        CGFloat endSoft = enteringAOD ? 1.0 : MAX(0.0, end - feather);
        CAGradientLayer *mask = [CAGradientLayer layer]; mask.frame = filled.bounds;
        mask.startPoint = CGPointMake(0,0.5); mask.endPoint = CGPointMake(1,0.5);
        mask.colors = @[(id)UIColor.whiteColor.CGColor,(id)UIColor.whiteColor.CGColor,(id)UIColor.clearColor.CGColor,(id)UIColor.clearColor.CGColor];
        NSMutableArray *values = [NSMutableArray array];
        for (NSUInteger i = 0; i <= 90; i++) {
            double phase = (double)i / 90;
            CGFloat next = DateLyricsFillHandoffEdge(edge, end, velocity, endVelocity, duration, phase);
            double blend = phase * phase * (3 - 2 * phase);
            CGFloat softness = (edge - soft) * (1 - blend) + (end - endSoft) * blend;
            [values addObject:@[@0,@(MAX(0.0, next - softness)),@(next),@1]];
        }
        mask.locations = values.lastObject; filled.layer.mask = mask; filled.hidden = NO;
        [morph.marqueeTrack addSubview:filled];
        CAKeyframeAnimation *fill = [CAKeyframeAnimation animationWithKeyPath:@"locations"];
        fill.values = values; fill.duration = duration; fill.calculationMode = kCAAnimationLinear;
        fill.beginTime = [mask convertTime:start fromLayer:nil];
        [mask addAnimation:fill forKey:@"DateLyricsMarqueeFinishFill"];
        masks[lane] = mask;
        if (!background) morph.fillMask = mask;
    }
    morph.laneMasks = masks;
}

static void DateLyricsStartDisplayMorph(DateLyricsDisplayMorph *morph, BOOL enteringAOD) {
    _UIAnimatingLabel *label = morph.label;
    if (!label || objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey) != morph) return;
    if (!label.window || !label.superview) { DateLyricsCancelDisplayMorph(label); return; }
    id lineID = gDateLyricsCurrentPayload[@"lineId"];
    NSString *text = label.attributedText.string ?: label.text;
    NSRange piece = DateLyricsPieceOfLine(morph.text, text, label);
    if (![morph.lineID isEqual:lineID] || !piece.length) {
        DateLyricsCancelDisplayMorph(label);
        objc_setAssociatedObject(label, kDateLyricsRenderCacheKey, nil, OBJC_ASSOCIATION_ASSIGN);
        [label _amlApplyCurrentLyric]; return;
    }
    morph.shown = text;
    CGFloat width = CGRectGetWidth(label.bounds);
    CFTimeInterval handoffStart = CACurrentMediaTime();
    NSTimeInterval duration = DateLyricsDisplayHandoffDuration(morph.deadline, handoffStart);
    double startElapsed = DateLyricsCurrentRenderElapsed();
    if (duration <= 0.0) {
        DateLyricsCancelDisplayMorph(label);
        objc_setAssociatedObject(label, kDateLyricsRenderCacheKey, nil, OBJC_ASSOCIATION_ASSIGN);
        [label _amlApplyCurrentLyric];
        DateLyricsRequestAODRefresh(@"display handoff window expired");
        return;
    }
    morph.deadline = handoffStart + duration;
    morph.trackID = [gDateLyricsLocalAnchor[@"trackId"] integerValue];
    morph.enteringAOD = enteringAOD;
    morph.snapshot.frame = label.frame;
    [label.superview insertSubview:morph.snapshot aboveSubview:label];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (morph.marqueeTrack) {
        label.alpha = 0.0;
        // move, resize and fill the same frozen glyph track through the full handoff. it ends exactly as
        // the line then stays, so nothing has to be swapped.
        CGFloat whole = CGRectGetWidth(morph.marqueeTrack.bounds), fromScale = morph.scale ?: 1;
        BOOL lineScrolls = !enteringAOD && piece.length == morph.text.length;
        DateLyricsLineLook look = {morph.marqueeX, 1, 0, whole};
        if (morph.capturedMarquee) {
            look = DateLyricsLookForPiece(morph.text, piece, label.font, width, label.textAlignment);
            if (!enteringAOD && piece.length == morph.text.length) look = (DateLyricsLineLook){0, 1, 0, whole};
        }
        CGFloat endX = look.x;
        // fill and marquee forecast using the same display-transition window.
        NSTimeInterval returnDuration = duration;
        double rate = MAX(0.0, [gDateLyricsLocalAnchor[@"rate"] doubleValue]);
        double lineBegin = [gDateLyricsCurrentPayload[@"lineBegin"] doubleValue];
        double timeline = DateLyricsScrollDuration(gDateLyricsCurrentPayload);
        double entryPhase = startElapsed - lineBegin;
        CGFloat overflow = MAX(0, CGRectGetWidth(morph.marqueeTrack.bounds) - CGRectGetWidth(morph.snapshot.bounds));
        double hold = DateLyricsMarqueeHoldForLine(timeline, overflow);
        BOOL wakeScroll = lineScrolls && morph.capturedMarquee && timeline > 0;
        UIView *parked = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey); parked.hidden = YES;
        CAKeyframeAnimation *scroll = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
        NSMutableArray *positions = [NSMutableArray array], *sizes = [NSMutableArray array];
        // a scrolling line stays inside its ends. a piece may stand a bit outside of them.
        CGFloat inside = MIN(0, MAX(-overflow, morph.marqueeX)), outside = morph.marqueeX - inside;
        for (NSUInteger i = 0; i <= 90; i++) {
            double phase = (double)i/90, blend = phase * phase * (3 - 2 * phase);
            CGFloat x = wakeScroll ? DateLyricsMarqueeWakePhaseX(phase, entryPhase, timeline, hold, overflow, rate, inside, morph.marqueeVelocity, returnDuration) + outside * (1 - blend)
                : DateLyricsSettleX(morph.marqueeX, endX, enteringAOD ? morph.marqueeVelocity : 0, returnDuration, phase);
            [positions addObject:@(x)];
            [sizes addObject:@(fromScale + (look.scale - fromScale) * blend)];
        }
        endX = [positions.lastObject doubleValue];
        scroll.values = positions; scroll.duration = returnDuration; scroll.calculationMode = kCAAnimationLinear;
        scroll.beginTime = [morph.marqueeTrack.layer convertTime:handoffStart fromLayer:nil];
        morph.marqueeTrack.layer.transform = DateLyricsLookTransform(endX, look.scale);
        [morph.marqueeTrack.layer addAnimation:scroll forKey:@"DateLyricsMarqueeToEnd"];
        if (fabs(look.scale - fromScale) > 0.001) {
            CAKeyframeAnimation *resize = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
            resize.values = sizes; resize.duration = returnDuration; resize.calculationMode = kCAAnimationLinear;
            resize.beginTime = scroll.beginTime;
            [morph.marqueeTrack.layer addAnimation:resize forKey:@"DateLyricsSettleSize"];
        }
        // only a piece shows at one of the ends: open up to the rest of the line, or close again.
        CGFloat fromLeft = morph.clipRight > 0 ? morph.clipLeft : 0, fromRight = morph.clipRight > 0 ? morph.clipRight : whole;
        if (fromLeft > 0.5 || fromRight < whole - 0.5 || look.left > 0.5 || look.right < whole - 0.5) {
            CALayer *clip = [CALayer layer];
            clip.backgroundColor = UIColor.blackColor.CGColor;
            CGFloat high = CGRectGetHeight(morph.marqueeTrack.bounds) * 3;
            clip.frame = CGRectMake(look.left, -high / 3, look.right - look.left, high);
            morph.marqueeTrack.layer.mask = clip; morph.clip = clip;
            NSDictionary *ends = @{@"position.x": @[@((fromLeft + fromRight) / 2), @((look.left + look.right) / 2)],
                                   @"bounds.size.width": @[@(fromRight - fromLeft), @(look.right - look.left)]};
            for (NSString *path in ends) {
                CABasicAnimation *open = [CABasicAnimation animationWithKeyPath:path];
                open.fromValue = ends[path][0]; open.toValue = ends[path][1]; open.duration = returnDuration;
                open.beginTime = [clip convertTime:handoffStart fromLayer:nil];
                open.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
                [clip addAnimation:open forKey:path];
            }
        }
        if (!morph.wordTimed) morph.marqueeFill.hidden = YES;
        else if (!DateLyricsMoveSungLine(morph, label, enteringAOD, startElapsed, duration, handoffStart))
            DateLyricsAnimateHandoffLanes(morph, label, enteringAOD, startElapsed, duration, handoffStart);
    } else if (morph.wordTimed) {
        morph.snapshot.layer.opacity = 0.0;
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
        animation.fromValue = @1; animation.toValue = @0; animation.duration = duration;
        animation.beginTime = [morph.snapshot.layer convertTime:handoffStart fromLayer:nil];
        [morph.snapshot.layer addAnimation:animation forKey:@"DateLyricsDisplayMorph"];
    } else {
        // a line-timed marquee holds its captured viewport through wake;
        // showing the owner below it would double the fully bright glyphs.
        label.alpha = 0.0;
        UIView *parked = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
        parked.hidden = YES;
    }
    [CATransaction commit];
    __weak _UIAnimatingLabel *weakLabel = label;
    NSTimeInterval completionDelay = MAX(0.0, handoffStart + duration - CACurrentMediaTime());
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(completionDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        _UIAnimatingLabel *current = weakLabel;
        if (!current || objc_getAssociatedObject(current, kDateLyricsDisplayMorphKey) != morph) return;
        CGFloat rejoinX = morph.marqueeX, rejoinVelocity = 0;
        if (morph.marqueeTrack) DateLyricsCaptureMarqueeMotion(morph.marqueeTrack.layer, &rejoinX, &rejoinVelocity);
        if (!gDateLyricsAlwaysOnDisplay) DateLyricsStopMarquee(current);
        // what was sung is up already, so the live line is made again with its syllables up.
        if (!gDateLyricsAlwaysOnDisplay && morph.sung) {
            DateLyricsRemoveProgressOverlay(current);
            objc_setAssociatedObject(current, kDateLyricsSungLineIdKey, objc_getAssociatedObject(current, @selector(previousLineId)) ?: morph.lineID, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        DateLyricsCancelDisplayMorph(current);
        objc_setAssociatedObject(current, kDateLyricsRenderCacheKey, nil, OBJC_ASSOCIATION_ASSIGN);
        if (!gDateLyricsAlwaysOnDisplay && [gDateLyricsLocalAnchor[@"rate"] doubleValue] > 0.0 &&
            DateLyricsMeasuredLineWidth(current.attributedText.string ?: current.text, current.font) > CGRectGetWidth(current.bounds))
            objc_setAssociatedObject(current, kDateLyricsMarqueeWakeRejoinKey, @{@"line": morph.lineID, @"startX": @(rejoinX), @"velocity": @(rejoinVelocity), @"predicted": @YES}, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [current _amlApplyCurrentLyric];
        DateLyricsRequestAODRefresh(@"display handoff finished");
    });
}

// a new lyric has different glyphs, so never reuse the outgoing snapshot.
// give it its own live fill/marquee within the original lock/wake window.
static void DateLyricsCancelLabelTransition(_UIAnimatingLabel *label);

static void DateLyricsContinueDisplayMorph(_UIAnimatingLabel *label, CFTimeInterval deadline) {
    if (deadline <= CACurrentMediaTime() || !label.window || !label.superview ||
        objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey)) return;
    BOOL wordTimed = DateLyricsCurrentLineSupportsFillHandoff();
    NSString *text = label.attributedText.string ?: label.text;
    CGFloat viewport = CGRectGetWidth(label.bounds);
    BOOL scrolling = label.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionLeftToRight &&
        DateLyricsMeasuredLineWidth(text, label.font) > viewport + 0.5;
    if (!text.length || viewport <= 1 || (!wordTimed && !scrolling) || DateLyricsTextIsRightToLeft(text) ||
        label.effectiveUserInterfaceLayoutDirection != UIUserInterfaceLayoutDirectionLeftToRight) return;
    DateLyricsCancelLabelTransition(label);
    DateLyricsDisplayMorph *morph = [DateLyricsDisplayMorph new];
    morph.label = label; morph.lineID = gDateLyricsCurrentPayload[@"lineId"];
    morph.text = text; morph.wordTimed = wordTimed; morph.interrupted = YES;
    morph.deadline = deadline; morph.capturedMarquee = scrolling;
    UIView *bridge = [[UIView alloc] initWithFrame:label.frame]; bridge.clipsToBounds = scrolling;
    CGRect bounds = label.bounds;
    if (scrolling) bounds.size.width = DateLyricsMeasuredLineWidth(text, label.font);
    UIView *track = [[UIView alloc] initWithFrame:bounds];
    UILabel *base = DateLyricsCopyHandoffLabel(label); base.frame = track.bounds;
    if (scrolling) { base.textAlignment = NSTextAlignmentLeft; base.lineBreakMode = NSLineBreakByClipping; }
    UIColor *color = DateLyricsBaseTextColorForLabel(label);
    NSMutableAttributedString *dim = [base.attributedText mutableCopy];
    if (!dim) dim = [[NSMutableAttributedString alloc] initWithString:text];
    [dim addAttribute:NSForegroundColorAttributeName value:(wordTimed ? DateLyricsUnsungColor(color) : color) range:NSMakeRange(0, dim.length)];
    base.attributedText = dim; [track addSubview:base];
    UILabel *filled = DateLyricsCopyHandoffLabel(base); filled.frame = track.bounds;
    NSMutableAttributedString *bright = [dim mutableCopy];
    [bright addAttribute:NSForegroundColorAttributeName value:DateLyricsColorOver(color, wordTimed) range:NSMakeRange(0, bright.length)];
    filled.attributedText = bright;
    [bridge addSubview:track]; morph.snapshot = bridge;
    morph.marqueeTrack = track; morph.marqueeFill = filled;
    morph.edge = 1;
    if (gDateLyricsAlwaysOnDisplay && wordTimed) {
        double elapsed = DateLyricsCurrentRenderElapsed();
        NSMutableDictionary *lanes = [NSMutableDictionary dictionary];
        for (NSString *lane in @[@"foreground", @"background"]) {
            CGFloat edge = DateLyricsPredictedLaneEdge(filled, lane, elapsed, 0);
            lanes[lane] = @{@"edge": @(edge), @"soft": @(edge), @"velocity": @0};
        }
        morph.laneStarts = lanes;
        morph.edge = [lanes[@"foreground"][@"edge"] doubleValue];
    }
    morph.scale = 1;
    if (gDateLyricsAlwaysOnDisplay && scrolling) {
        // a new line on the way into always-on is there in its final size at once.
        DateLyricsLineLook look = DateLyricsLookForPiece(text, NSMakeRange(0, text.length), label.font, viewport, label.textAlignment);
        morph.marqueeX = look.x; morph.scale = look.scale;
        base.adjustsFontSizeToFitWidth = filled.adjustsFontSizeToFitWidth = NO;
        track.layer.transform = DateLyricsLookTransform(look.x, look.scale);
    }
    objc_setAssociatedObject(label, kDateLyricsDisplayMorphKey, morph, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    DateLyricsRemoveProgressOverlay(label);
    DateLyricsStartDisplayMorph(morph, gDateLyricsAlwaysOnDisplay);
}

static NSUInteger DateLyricsBeginLabelTransition(_UIAnimatingLabel *label) {
    NSUInteger generation = [objc_getAssociatedObject(label, kDateLyricsTransitionGenerationKey) unsignedIntegerValue] + 1;
    objc_setAssociatedObject(label, kDateLyricsTransitionGenerationKey, @(generation), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kDateLyricsAnimatingTransitionKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // freeze a centered, stable-width frame until the transition completes.
    // changing backing-store geometry mid-crossfade produces overlapping text;
    // layoutsubviews reasserts this frame while the transition is active.
    CGRect frozen = label.frame;
    CGFloat stableWidth = DateLyricsSplitAvailableWidth(label);
    if (stableWidth > frozen.size.width) {
        frozen.origin.x -= (stableWidth - frozen.size.width) / 2.0;
        frozen.size.width = stableWidth;
    }
    if (!CGRectIsEmpty(frozen)) {
        objc_setAssociatedObject(label, kDateLyricsFrozenFrameKey, [NSValue valueWithCGRect:frozen], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        label.frame = frozen;
    }

    [label.layer removeAllAnimations];
    label.alpha = 1.0;
    label.transform = CGAffineTransformIdentity;
    label.clipsToBounds = YES;
    return generation;
}

// the copy that moves in or out of always-on takes a new color too.
static const void *kDateLyricsReturningKey = &kDateLyricsReturningKey;
static void DateLyricsRecolorDisplayMorph(_UIAnimatingLabel *label) {
    DateLyricsDisplayMorph *morph = objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey);
    for (UILabel *part in morph.marqueeTrack.subviews)
        if ([part isKindOfClass:UILabel.class] && part.attributedText.length)
            part.attributedText = DateLyricsRecolored(part.attributedText, DateLyricsBaseTextColorForLabel(label));
    morph.sung.color = DateLyricsBaseTextColorForLabel(label);
    for (UIView *bright in morph.sung.subviews) bright.backgroundColor = DateLyricsColorOver(DateLyricsBaseTextColorForLabel(label), YES);
}

static void DateLyricsSynchronizeOwnerVisibility(_UIAnimatingLabel *label) {
    if (![label isKindOfClass:UILabel.class]) return;
    UIView *container = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
    DateLyricsDisplayMorph *handoff = objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey);
    label.alpha = [container isKindOfClass:UIView.class] || handoff.marqueeTrack ? 0.0 : 1.0;
}

/// a lyric that was making room for the date or the widget is gone at once.
static void DateLyricsDropReturning(_UIAnimatingLabel *label) {
    UIView *leaving = objc_getAssociatedObject(label, kDateLyricsReturningKey);
    if (!leaving) return;
    [((UIView *)objc_getAssociatedObject(leaving, kDateLyricsReturningKey)).layer removeAllAnimations];
    [leaving removeFromSuperview];
    objc_setAssociatedObject(label, kDateLyricsReturningKey, nil, OBJC_ASSOCIATION_ASSIGN);
}

static void DateLyricsCancelLabelTransition(_UIAnimatingLabel *label) {
    DateLyricsDropReturning(label);
    UIView *outgoing = objc_getAssociatedObject(label, kDateLyricsOutgoingSnapshotKey);
    BOOL active = [objc_getAssociatedObject(label, kDateLyricsAnimatingTransitionKey) boolValue];
    if (!active && !outgoing && !objc_getAssociatedObject(label, kDateLyricsFrozenFrameKey)) return;
    NSUInteger generation = [objc_getAssociatedObject(label, kDateLyricsTransitionGenerationKey) unsignedIntegerValue] + 1;
    objc_setAssociatedObject(label, kDateLyricsTransitionGenerationKey, @(generation), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [outgoing.layer removeAllAnimations]; [outgoing removeFromSuperview];
    objc_setAssociatedObject(label, kDateLyricsOutgoingSnapshotKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, kDateLyricsAnimatingTransitionKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, kDateLyricsFrozenFrameKey, nil, OBJC_ASSOCIATION_ASSIGN);
    [label.layer removeAllAnimations];
    UIView *marquee = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
    [marquee.layer removeAllAnimations];
    marquee.transform = CGAffineTransformIdentity; marquee.alpha = 1.0;
    label.transform = CGAffineTransformIdentity;
    DateLyricsSynchronizeOwnerVisibility(label);
    objc_setAssociatedObject(label, kDateLyricsRenderCacheKey, nil, OBJC_ASSOCIATION_ASSIGN);
    [label setNeedsLayout];
}

static void DateLyricsFinishLabelTransitionAfterDelay(_UIAnimatingLabel *label, NSUInteger generation, NSTimeInterval duration) {
    __weak _UIAnimatingLabel *weakLabel = label;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(duration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        _UIAnimatingLabel *strongLabel = weakLabel;
        if (!strongLabel) return;
        NSUInteger currentGeneration = [objc_getAssociatedObject(strongLabel, kDateLyricsTransitionGenerationKey) unsignedIntegerValue];
        if (currentGeneration != generation) return;
        UIView *outgoingSnapshot = objc_getAssociatedObject(strongLabel, kDateLyricsOutgoingSnapshotKey);
        [outgoingSnapshot removeFromSuperview];
        objc_setAssociatedObject(strongLabel, kDateLyricsOutgoingSnapshotKey, nil, OBJC_ASSOCIATION_ASSIGN);

        strongLabel.transform = CGAffineTransformIdentity;
        objc_setAssociatedObject(strongLabel, kDateLyricsAnimatingTransitionKey, nil, OBJC_ASSOCIATION_ASSIGN);
        // release the pinned geometry; normal layout resumes on the next pass.
        objc_setAssociatedObject(strongLabel, kDateLyricsFrozenFrameKey, nil, OBJC_ASSOCIATION_ASSIGN);
        [strongLabel setNeedsLayout];
        if ([strongLabel respondsToSelector:@selector(_amlApplyCurrentLyric)]) {
            DateLyricsForceApplyDateLabel(strongLabel);
        }

        DateLyricsSynchronizeOwnerVisibility(strongLabel);
    });
}

// lineid is either a numeric line-start time or "line-start#split-segment".
// compare both pieces so scrubbing backwards within a split line also reverses
// the visual direction.
static NSComparisonResult DateLyricsCompareLineIdentity(id leftIdentity, id rightIdentity) {
    NSString *left = [leftIdentity description] ?: @"";
    NSString *right = [rightIdentity description] ?: @"";
    NSArray<NSString *> *leftParts = [left componentsSeparatedByString:@"#"];
    NSArray<NSString *> *rightParts = [right componentsSeparatedByString:@"#"];
    double leftTime = leftParts.firstObject.doubleValue;
    double rightTime = rightParts.firstObject.doubleValue;
    if (fabs(leftTime - rightTime) > 0.0001) {
        return leftTime < rightTime ? NSOrderedAscending : NSOrderedDescending;
    }
    NSInteger leftSegment = leftParts.count > 1 ? leftParts[1].integerValue : 0;
    NSInteger rightSegment = rightParts.count > 1 ? rightParts[1].integerValue : 0;
    if (leftSegment == rightSegment) return NSOrderedSame;
    return leftSegment < rightSegment ? NSOrderedAscending : NSOrderedDescending;
}

// takes a moving line away from its label, to let it go by itself. to leave, what is left of its light
// comes in quickly and its syllables sink back. otherwise it stays just as it is.
static DateLyricsSungLine *DateLyricsTakeSungLine(_UIAnimatingLabel *label, BOOL fill) {
    DateLyricsSungLine *sung = DateLyricsSungLineForLabel(label);
    if (!sung) return nil;
    for (DateLyricsProgressOverlaySlot *slot in objc_getAssociatedObject(label, kDateLyricsProgressSlotPoolKey)) {
        if (slot.sungLine != sung || slot.overlayLabel.hidden) continue;
        NSArray *from = DateLyricsDisplayedProgressLocations(slot.maskLayer), *to = @[@0.0, @1.0, @1.0, @1.0];
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [slot.maskLayer removeAllAnimations];
        slot.maskLayer.locations = fill ? to : from;
        if (fill && from.count == 4 && ![from isEqual:to]) {
            CABasicAnimation *finish = [CABasicAnimation animationWithKeyPath:@"locations"];
            finish.fromValue = from;
            finish.toValue = to;
            finish.duration = 0.25;
            finish.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
            [slot.maskLayer addAnimation:finish forKey:@"DateLyricsOutgoingFill"];
        }
        [CATransaction commit];
    }
    if (fill) [sung leave]; else [sung hold];
    objc_setAssociatedObject(label, kDateLyricsProgressSlotPoolKey, nil, OBJC_ASSOCIATION_ASSIGN);
    return sung;
}

// a live stand-in for the outgoing line, used instead of a still snapshot whenever a progressive
// fill is mid-sweep: a copy of the label text plus a copy of each active overlay and mask, with
// every mask carried on to the end of its word. covers foreground syllables and ad-lib lanes
// alike (each lane is its own overlay slot). returns nil when there is nothing mid-fill, in
// which case the plain snapshot is exactly right.
static UIView *DateLyricsBuildOutgoingFillReplica(_UIAnimatingLabel *label) {
    DateLyricsSungLine *sung = DateLyricsTakeSungLine(label, YES);
    if (sung) {
        UIView *home = [[UIView alloc] initWithFrame:label.frame];
        home.userInteractionEnabled = NO;
        [home addSubview:sung];
        return home;
    }
    NSArray<DateLyricsProgressOverlaySlot *> *pool = objc_getAssociatedObject(label, kDateLyricsProgressSlotPoolKey);
    NSMutableArray<DateLyricsProgressOverlaySlot *> *live = [NSMutableArray array];
    for (DateLyricsProgressOverlaySlot *slot in pool) {
        if (slot.inUse && !slot.overlayLabel.hidden && slot.overlayLabel.superview == label && slot.maskLayer) {
            [live addObject:slot];
        }
    }
    if (live.count == 0 || CGRectGetWidth(label.bounds) < 1.0) return nil;

    UIView *container = [[UIView alloc] initWithFrame:label.frame];
    container.userInteractionEnabled = NO;

    UILabel *base = [[UILabel alloc] initWithFrame:label.bounds];
    base.numberOfLines = label.numberOfLines;
    base.lineBreakMode = label.lineBreakMode;
    base.textAlignment = label.textAlignment;
    base.adjustsFontSizeToFitWidth = label.adjustsFontSizeToFitWidth;
    base.minimumScaleFactor = label.minimumScaleFactor;
    base.font = label.font;
    base.textColor = label.textColor;
    base.backgroundColor = UIColor.clearColor;
    if (label.attributedText) base.attributedText = label.attributedText; else base.text = label.text;
    [container addSubview:base];

    CFTimeInterval now = CACurrentMediaTime();
    for (DateLyricsProgressOverlaySlot *slot in live) {
        UILabel *source = slot.overlayLabel;
        UILabel *overlay = [[UILabel alloc] initWithFrame:source.frame];
        overlay.numberOfLines = source.numberOfLines;
        overlay.lineBreakMode = source.lineBreakMode;
        overlay.textAlignment = source.textAlignment;
        overlay.font = source.font;
        overlay.backgroundColor = UIColor.clearColor;
        overlay.attributedText = source.attributedText;

        CAGradientLayer *src = slot.maskLayer;
        CAGradientLayer *presentation = (CAGradientLayer *)src.presentationLayer;
        NSArray *from = presentation.locations.count == 4 ? presentation.locations : src.locations;

        CAGradientLayer *mask = [CAGradientLayer layer];
        mask.startPoint = src.startPoint;
        mask.endPoint = src.endPoint;
        mask.colors = src.colors;
        mask.frame = overlay.bounds;
        mask.actions = @{ @"locations": NSNull.null, @"bounds": NSNull.null, @"position": NSNull.null };
        mask.locations = from;
        overlay.layer.mask = mask;
        [container addSubview:overlay];

        CAAnimation *running = [src animationForKey:@"DateLyricsProgressFill"];
        NSArray *target = DateLyricsAnimTag(running, @"dlTarget");
        double remaining = [DateLyricsAnimTag(running, @"dlEndMedia") doubleValue] - now;
        if (target.count == 4 && from.count == 4 && remaining > 0.01) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            mask.locations = target;
            [CATransaction commit];
            CABasicAnimation *finish = [CABasicAnimation animationWithKeyPath:@"locations"];
            finish.fromValue = from;
            finish.toValue = target;
            finish.duration = remaining;
            finish.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
            finish.fillMode = kCAFillModeBoth;
            finish.removedOnCompletion = NO;
            DateLyricsLimitFrameRate(finish, ([target[2] doubleValue] - [from[2] doubleValue]) / remaining * CGRectGetWidth(mask.bounds));
            [mask addAnimation:finish forKey:@"DateLyricsOutgoingFill"];
        }
    }
    return container;
}

/// plays a line change in the place of `spot`. `room` is how long it may take. returns how long it takes.
static NSTimeInterval DateLyricsRunLineChange(UIView *outgoing, UIView *targetView, UILabel *spot, double gap, double room, BOOL reverseDirection) {
    CGFloat height = CGRectGetHeight(spot.bounds);
    if (DateLyricsSmallLineStays(spot)) height *= DateLyricsAdlibWay; // the next line does not come through it
    return DateLyricsPlayLineChange(outgoing, targetView, height, spot.font.pointSize, gap, room, reverseDirection, gDateLyricsScrubbing);
}

// what stood in the place of the lyrics leaves it like a line before them would.
static const void *kDateLyricsLeavingDateKey = &kDateLyricsLeavingDateKey;
static const void *kDateLyricsSeenSinceKey = &kDateLyricsSeenSinceKey;

/// only what people have been looking at moves. a lock screen that just appeared shows the lyrics at once.
static BOOL DateLyricsPlaceIsWatched(UIView *view) {
    if (!view.window || !DateLyricsTransitionsAvailable() || !DateLyricsRenderingActive() || gDateLyricsAlwaysOnDisplay ||
        gDateLyricsDisplayWakeInProgress || gDateLyricsScrubbing || !gDateLyricsCoverSheetVisible) return NO;
    NSTimeInterval now = DateLyricsMonotonicTime();
    UIView *place = DateLyricsFindAncestorDateView(view) ?: view;
    NSNumber *since = objc_getAssociatedObject(place, kDateLyricsSeenSinceKey);
    if (!since || now - since.doubleValue < 0.6 || now - gDateLyricsCoverSheetSince < 0.6) return NO;
    // ios can show this through a mirror of it, with the original above it hidden.
    // a line that scrolls is drawn by its own view, with the label out of sight.
    return !view.hidden && !place.hidden && (view.alpha > 0.01 || objc_getAssociatedObject(view, kDateLyricsMarqueeContainerKey));
}

static UIView *DateLyricsCopyOfPlace(UIView *view, _UIAnimatingLabel *label) {
    if (!DateLyricsPlaceIsWatched(view)) return nil;
    // it may only just be coming back itself. then the lyric before is still the one that leaves.
    CGFloat seen = objc_getAssociatedObject(label, kDateLyricsReturningKey) ? view.layer.presentationLayer.opacity : 1.0;
    UIView *copy = seen < 0.5 ? [UIView new] : [view snapshotViewAfterScreenUpdates:NO];
    copy.frame = view.frame;
    copy.alpha = seen;
    copy.userInteractionEnabled = NO;
    return copy;
}

/// the date, or the widget in its place, comes back the way the next line would.
static void DateLyricsBringBack(UIView *place, _UIAnimatingLabel *label, UIView *outgoing) {
    if (!outgoing || !place.superview) return;
    outgoing.userInteractionEnabled = NO;
    [objc_getAssociatedObject(label, kDateLyricsReturningKey) removeFromSuperview];
    [place.superview insertSubview:outgoing belowSubview:place];
    // not kept as an outgoing line: the date is laid out several times now, and each time clears those.
    objc_setAssociatedObject(label, kDateLyricsReturningKey, outgoing, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(outgoing, kDateLyricsReturningKey, place, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSTimeInterval duration = DateLyricsRunLineChange(outgoing, place, label, 0.0, HUGE_VAL, NO);
    __weak UIView *leaving = outgoing;
    __weak UILabel *weakLabel = label;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(duration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [leaving removeFromSuperview];
        UILabel *strongLabel = weakLabel;
        if (strongLabel && objc_getAssociatedObject(strongLabel, kDateLyricsReturningKey) == leaving)
            objc_setAssociatedObject(strongLabel, kDateLyricsReturningKey, nil, OBJC_ASSOCIATION_ASSIGN);
    });
}

static void DateLyricsAnimateLabelTransition(_UIAnimatingLabel *label, NSString *previousDisplayText, NSString *displayText, NSAttributedString *attrDisplayText, BOOL reverseDirection, BOOL willMarquee, CGFloat marqueeOverflow, NSDictionary *marqueePayload, id marqueeLineId) {
    if (![label isKindOfClass:UILabel.class]) {
        DateLyricsStopMarquee(label);
        DateLyricsApplyLabelContent(label, displayText, attrDisplayText, YES);
        return;
    }

    if (!DateLyricsTransitionsAvailable() || gDateLyricsDisplayWakeInProgress ||
        objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey) || previousDisplayText.length == 0) {
        DateLyricsCancelLabelTransition(label);
        DateLyricsStopMarquee(label);
        [label.layer removeAllAnimations];
        label.alpha = 1.0;
        label.transform = CGAffineTransformIdentity;
        objc_setAssociatedObject(label, kDateLyricsLeavingDateKey, nil, OBJC_ASSOCIATION_ASSIGN);
        objc_setAssociatedObject(label, kDateLyricsAnimatingTransitionKey, nil, OBJC_ASSOCIATION_ASSIGN);
        DateLyricsApplyLabelContent(label, displayText, attrDisplayText, YES);
        if (willMarquee) {
            if (DateLyricsStartMarquee(label, marqueeOverflow, marqueePayload)) {
                objc_setAssociatedObject(label, kDateLyricsMarqueeLineIdKey, marqueeLineId, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                objc_setAssociatedObject(label, kDateLyricsMarqueeAnchorGenerationKey, @(gDateLyricsAnchorGeneration), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        DateLyricsSynchronizeOwnerVisibility(label);
        return;
    }

    UIView *oldSnapshot = objc_getAssociatedObject(label, kDateLyricsOutgoingSnapshotKey);
    [oldSnapshot removeFromSuperview];
    // 1. capture the outgoing visual (existing marquee or plain label snapshot).
    UIView *outgoingSnapshot = DateLyricsDetachMarquee(label);
    NSUInteger generation = DateLyricsBeginLabelTransition(label);

    UIView *leavingDate = objc_getAssociatedObject(label, kDateLyricsLeavingDateKey);
    if (leavingDate) {
        outgoingSnapshot = leavingDate;
        objc_setAssociatedObject(label, kDateLyricsLeavingDateKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }
    if (!outgoingSnapshot) {
        // a mid-fill line is carried on by a live copy so its fill keeps sweeping to the end of
        // the word as it leaves; otherwise a plain still snapshot is exactly right.
        outgoingSnapshot = DateLyricsBuildOutgoingFillReplica(label);
        if (!outgoingSnapshot) {
            outgoingSnapshot = [label snapshotViewAfterScreenUpdates:NO];
            outgoingSnapshot.frame = label.frame;
        }
    }

    DateLyricsApplyLabelContent(label, displayText, attrDisplayText, YES);
    [label layoutIfNeeded];

    if (outgoingSnapshot && label.superview) {
        outgoingSnapshot.userInteractionEnabled = NO;
        [label.superview insertSubview:outgoingSnapshot belowSubview:label];
        objc_setAssociatedObject(label, kDateLyricsOutgoingSnapshotKey, outgoingSnapshot, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // 2. apply the new line content to the label so the marquee is seeded correctly.
    [UIView performWithoutAnimation:^{
        [label layoutIfNeeded];
    }];

    // 3. build the incoming marquee (now using the new line's text).
    if (willMarquee) {
        if (DateLyricsStartMarquee(label, marqueeOverflow, marqueePayload)) {
            objc_setAssociatedObject(label, kDateLyricsMarqueeLineIdKey, marqueeLineId, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(label, kDateLyricsMarqueeAnchorGenerationKey, @(gDateLyricsAnchorGeneration), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }

    // 4. animate the live incoming visual (container when marquee was built, otherwise the label).
    UIView *incomingContainer = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
    if (incomingContainer) label.alpha = 0.0;
    // the pause is only before the line itself, not between the parts of a long one.
    NSString *part = [[marqueeLineId description] componentsSeparatedByString:@"#"].count > 1 ? [[marqueeLineId description] componentsSeparatedByString:@"#"].lastObject : @"0";
    double gap = !leavingDate && !part.integerValue && [marqueePayload[@"lineBegin"] doubleValue] == gDateLyricsLineGapBegin ? gDateLyricsLineGap : 0.0;
    // in quick songs the next line does not wait until this one has fully come to rest.
    double room = DateLyricsRoomForLine(marqueePayload);
    NSTimeInterval duration = DateLyricsRunLineChange(outgoingSnapshot, incomingContainer ?: label, label, gap, room, reverseDirection);
    DateLyricsFinishLabelTransitionAfterDelay(label, generation, MIN(duration, MAX(0.2, room)));
}

static UIView *DateLyricsDetachMarquee(_UIAnimatingLabel *label) {
    if (![label isKindOfClass:UILabel.class]) return nil;

    UIView *container = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
    UIView *track = objc_getAssociatedObject(label, kDateLyricsMarqueeTrackKey);
    if (![track isKindOfClass:UIView.class]) track = objc_getAssociatedObject(label, kDateLyricsMarqueeContentLabelKey);

    if (!container && !track &&
        ![objc_getAssociatedObject(label, kDateLyricsMarqueeActiveKey) boolValue]) {
        return nil;
    }

    // the track's scroll animation is left running: the detached container is the outgoing line
    // for the length of the transition, so it keeps scrolling (and its fills keep sweeping)
    // while the new line comes in. the animation carries fillmode both and the model already
    // rests at the end of the scroll, so nothing snaps when it finishes.

    // the gradient masks are deliberately left running. the detached container is the outgoing
    // line for the length of the transition, and its fills keep sweeping to the end of their
    // words while the new line comes in, instead of stopping dead mid-syllable.
    NSMutableArray<DateLyricsProgressOverlaySlot *> *pool = objc_getAssociatedObject(label, kDateLyricsProgressSlotPoolKey);

    // if the overlays live inside the detaching container, disown them from
    // the label associations without removing them. the container keeps them
    // alive until the whole outgoing snapshot is dismissed.
    BOOL overlaysInContainer = NO;
    for (DateLyricsProgressOverlaySlot *slot in pool) {
        if (slot.inUse && container && [slot.overlayLabel isDescendantOfView:container]) {
            overlaysInContainer = YES;
            break;
        }
    }
    if (overlaysInContainer && !DateLyricsTakeSungLine(label, YES)) {
        objc_setAssociatedObject(label, kDateLyricsProgressSlotPoolKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }

    objc_setAssociatedObject(label, kDateLyricsMarqueeContainerKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, kDateLyricsMarqueeContentLabelKey, nil, OBJC_ASSOCIATION_ASSIGN);
    if (track) {
        NSUInteger gen = [objc_getAssociatedObject(label, kDateLyricsMarqueeRunGenerationKey) unsignedIntegerValue] + 1;
        objc_setAssociatedObject(label, kDateLyricsMarqueeRunGenerationKey, @(gen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    objc_setAssociatedObject(label, kDateLyricsMarqueeTrackKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, kDateLyricsMarqueeLineIdKey, nil, OBJC_ASSOCIATION_ASSIGN);
    if ([objc_getAssociatedObject(label, kDateLyricsMarqueeActiveKey) boolValue]) {
        objc_setAssociatedObject(label, kDateLyricsMarqueeActiveKey, nil, OBJC_ASSOCIATION_ASSIGN);
        gDateLyricsActiveMarqueeCount = MAX(0, gDateLyricsActiveMarqueeCount - 1);
    }
    objc_setAssociatedObject(label, kDateLyricsMarqueeSkippedLineIdKey, nil, OBJC_ASSOCIATION_ASSIGN);
    DateLyricsClearFrozenMarquee(label);
    DateLyricsSynchronizeOwnerVisibility(label);
    return container;
}

static void DateLyricsStopMarquee(_UIAnimatingLabel *label) {
    UIView *container = DateLyricsDetachMarquee(label);
    [container removeFromSuperview];
}

static const NSTimeInterval kDateLyricsMarqueeHoldPad   = 0.15;
static const CGFloat        kDateLyricsMarqueeMaxSpeed  = 90.0;
static const NSTimeInterval kDateLyricsMarqueeMinScroll = 0.60;

static NSTimeInterval DateLyricsMarqueeHoldForLine(NSTimeInterval timelineDuration, CGFloat overflow) {
    NSTimeInterval desired = kDateLyricsFadeLength + kDateLyricsMarqueeHoldPad;
    if (timelineDuration <= 0.0) return desired;

    NSTimeInterval needScroll = MAX(kDateLyricsMarqueeMinScroll,
                                    (NSTimeInterval)(MAX(0.0, overflow) / kDateLyricsMarqueeMaxSpeed));
    NSTimeInterval maxHold = timelineDuration - needScroll;
    // the window is already too tight to scroll at kdatelyricsmarqueemaxspeed.
    // holding half of it and racing the rest is strictly worse than simply
    // using the whole window, which halves the speed the scroll has to run at.
    if (maxHold <= 0.0) return 0.0;
    return MIN(desired, maxHold);
}

static CGFloat DateLyricsMarqueeXForPhase(NSTimeInterval phase, NSTimeInterval timelineDuration, NSTimeInterval holdDuration, CGFloat overflow) {
    NSTimeInterval scroll = timelineDuration - holdDuration;
    if (scroll <= 0.0001) return 0.0;
    if (phase <= holdDuration) return 0.0;
    if (phase >= timelineDuration) return -overflow;
    double t = (phase - holdDuration) / scroll;
    double ease = t * t * (3.0 - 2.0 * t);
    return -overflow * ease;
}

static CGFloat DateLyricsMarqueeVelocityForPhase(NSTimeInterval phase, NSTimeInterval timelineDuration, NSTimeInterval holdDuration, CGFloat overflow, double rate) {
    double scroll = timelineDuration - holdDuration;
    if (scroll <= 0.0001 || phase <= holdDuration || phase >= timelineDuration) return 0;
    double t = (phase - holdDuration) / scroll;
    return -overflow * 6 * t * (1 - t) * MAX(0.0, rate) / scroll;
}

// correct the running curve rather than starting a second independent ease.
// the correction matches captured position/speed at entry and disappears with
// zero slope at completion, joining the live position and speed together.
static CGFloat DateLyricsMarqueeHandoffWakeMotionX(NSTimeInterval phase, NSTimeInterval entryPhase, NSTimeInterval timelineDuration, NSTimeInterval holdDuration, CGFloat overflow, double rate, CGFloat startX, CGFloat startVelocity, NSTimeInterval duration) {
    CGFloat target = DateLyricsMarqueeXForPhase(phase, timelineDuration, holdDuration, overflow);
    double wallTime = MAX(0.0, (phase - entryPhase) / MAX(0.01, rate));
    double window = MAX(0.001, duration);
    double t = MIN(1.0, wallTime / window);
    CGFloat start = MAX(-overflow, MIN(0.0, startX));
    CGFloat liveStart = DateLyricsMarqueeXForPhase(entryPhase, timelineDuration, holdDuration, overflow);
    CGFloat liveVelocity = DateLyricsMarqueeVelocityForPhase(entryPhase, timelineDuration, holdDuration, overflow, rate);
    double positionWeight = 1 - t*t*(3 - 2*t);
    double velocityWeight = t*(1-t)*(1-t);
    CGFloat x = target + (start-liveStart)*positionWeight + (startVelocity-liveVelocity)*window*velocityWeight;
    return MAX(-overflow, MIN(0.0, x));
}

// the display animation keeps advancing while playback is paused. its target
// remains at the paused lyric time; only playing songs forecast a future phase.
static CGFloat DateLyricsMarqueeWakePhaseX(double phase, double entryPhase, double timeline, double hold, CGFloat overflow, double rate, CGFloat start, CGFloat velocity, double duration) {
    if (rate > 0)
        return DateLyricsMarqueeHandoffWakeMotionX(entryPhase + phase * duration * rate, entryPhase, timeline, hold, overflow, rate, start, velocity, duration);
    CGFloat end = DateLyricsMarqueeXForPhase(entryPhase, timeline, hold, overflow);
    return DateLyricsMarqueeContinuationX(start, end, velocity, duration, phase);
}

static CGFloat DateLyricsMarqueeHandoffWakeX(NSTimeInterval phase, NSTimeInterval entryPhase, NSTimeInterval timelineDuration, NSTimeInterval holdDuration, CGFloat overflow, double rate, CGFloat startX, NSTimeInterval duration) {
    NSTimeInterval remaining = (timelineDuration - entryPhase) / MAX(0.01, rate);
    return DateLyricsMarqueeHandoffWakeMotionX(phase, entryPhase, timelineDuration, holdDuration, overflow, rate, startX, 0, MIN(duration, MAX(0.001, remaining)));
}

static CGFloat DateLyricsMarqueeWakeX(NSTimeInterval phase, NSTimeInterval entryPhase, NSTimeInterval timelineDuration, NSTimeInterval holdDuration, CGFloat overflow, double rate, CGFloat startX) {
    return DateLyricsMarqueeHandoffWakeX(phase, entryPhase, timelineDuration, holdDuration, overflow, rate, startX, 0.35);
}

static NSTimeInterval DateLyricsMarqueePhaseForX(CGFloat x, NSTimeInterval timelineDuration, NSTimeInterval holdDuration, CGFloat overflow) {
    if (x >= 0.0) return 0.0;
    if (x <= -overflow) return timelineDuration;
    if (timelineDuration <= holdDuration) return 0.0;

    NSTimeInterval low = holdDuration;
    NSTimeInterval high = timelineDuration;
    for (int i = 0; i < 20; i++) {
        NSTimeInterval mid = (low + high) * 0.5;
        CGFloat midX = DateLyricsMarqueeXForPhase(mid, timelineDuration, holdDuration, overflow);
        if (midX > x) {
            low = mid;
        } else {
            high = mid;
        }
    }
    return (low + high) * 0.5;
}

static void DateLyricsFreezeMarquee(_UIAnimatingLabel *label) {
    if (![label isKindOfClass:UILabel.class]) return;


    UIView *track = objc_getAssociatedObject(label, kDateLyricsMarqueeTrackKey);
    if (![track isKindOfClass:UIView.class]) track = objc_getAssociatedObject(label, kDateLyricsMarqueeContentLabelKey);
    if ([track isKindOfClass:UIView.class]) {
        CALayer *layer = track.layer;
        CGFloat xNow = 0, velocity = 0;
        DateLyricsCaptureMarqueeMotion(layer, &xNow, &velocity);
        UIView *container = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
        CGFloat overflow = container ? CGRectGetWidth(track.bounds) - CGRectGetWidth(container.bounds) : 0.0;

        static const NSTimeInterval kMarqueeSettleDuration = 0.20;

        NSTimeInterval timelineDuration = [objc_getAssociatedObject(label, kDateLyricsMarqueeDurationKey) doubleValue];
        NSTimeInterval holdDuration     = [objc_getAssociatedObject(label, kDateLyricsMarqueeHoldKey) doubleValue];

        BOOL canGlide = overflow > 0.5 && timelineDuration > 0.0 && fabs(velocity) > 0.01;
        NSTimeInterval glideDuration = kMarqueeSettleDuration;
        CGFloat xSettled = MAX(-overflow, MIN(0.0, xNow + velocity * glideDuration * 0.5));
        if (!canGlide) xSettled = xNow;
        else glideDuration = MIN(glideDuration, 2 * fabs(xSettled - xNow) / fabs(velocity));
        NSTimeInterval settledPhase = DateLyricsMarqueePhaseForX(xSettled, timelineDuration, holdDuration, overflow);

        NSUInteger gen = [objc_getAssociatedObject(label, kDateLyricsMarqueeRunGenerationKey) unsignedIntegerValue] + 1;
        objc_setAssociatedObject(label, kDateLyricsMarqueeRunGenerationKey, @(gen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        [CATransaction begin]; [CATransaction setDisableActions:YES];
        [layer removeAnimationForKey:@"DateLyricsMarquee"];
        [layer removeAnimationForKey:@"DateLyricsMarqueeSettle"];
        layer.transform = CATransform3DMakeTranslation(xSettled, 0, 0);
        [CATransaction commit];

        if (canGlide && glideDuration > 0.001 && fabs(xSettled - xNow) > 0.01) {
            CABasicAnimation *stop = [CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
            stop.fromValue = @(xNow);
            stop.toValue = @(xSettled);
            stop.duration = glideDuration;
            stop.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil];
            stop.timingFunction = DateLyricsQuadEaseOut();
            [layer addAnimation:stop forKey:@"DateLyricsMarqueeSettle"];
        }

        // store settled position for resume.
        objc_setAssociatedObject(label, kDateLyricsMarqueeFrozenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        objc_setAssociatedObject(label, kDateLyricsMarqueeFrozenSettledPhaseKey, @(settledPhase), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    }

}

static void DateLyricsFreezeAllMarquees(void) {
    for (CSProminentSubtitleDateView *dateView in gDateLyricsDateViews) {
        if ([dateView isKindOfClass:UIView.class]) DateLyricsFreezeMarquee(DateLyricsFindAnimatingLabel(dateView));
    }
    for (UIView *slot in gDateLyricsWidgetSlots) {
        if ([slot isKindOfClass:UIView.class]) DateLyricsFreezeMarquee(DateLyricsFindAnimatingLabel(slot));
    }
}

static void DateLyricsClearFrozenMarquee(_UIAnimatingLabel *label) {
    if (![label isKindOfClass:UILabel.class]) return;

    objc_setAssociatedObject(label, kDateLyricsMarqueeFrozenKey, nil, OBJC_ASSOCIATION_ASSIGN);

    objc_setAssociatedObject(label, kDateLyricsMarqueeFrozenSettledPhaseKey, nil, OBJC_ASSOCIATION_ASSIGN);
}

static void DateLyricsClearAllFrozenMarquees(void) {
    for (CSProminentSubtitleDateView *dateView in gDateLyricsDateViews) {
        _UIAnimatingLabel *label = [dateView isKindOfClass:UIView.class] ? DateLyricsFindAnimatingLabel(dateView) : nil;
        if (label) DateLyricsClearFrozenMarquee(label);
    }
    for (UIView *slot in gDateLyricsWidgetSlots) {
        _UIAnimatingLabel *label = [slot isKindOfClass:UIView.class] ? DateLyricsFindAnimatingLabel(slot) : nil;
        if (label) DateLyricsClearFrozenMarquee(label);
    }
}


static void DateLyricsRefreshMarqueeContent(_UIAnimatingLabel *label) {
    UILabel *contentLabel = objc_getAssociatedObject(label, kDateLyricsMarqueeContentLabelKey);
    if (![contentLabel isKindOfClass:UILabel.class]) return;

    // its letters are up in the moving line. a new colour or text brings them back first.
    if (DateLyricsLettersAreHidden(contentLabel) && [contentLabel.font isEqual:label.font] &&
        [DateLyricsLetters(contentLabel) isEqualToAttributedString:label.attributedText]) return;
    if (![contentLabel.font isEqual:label.font]) contentLabel.font = label.font;
    contentLabel.textColor = label.textColor;
    if (label.attributedText) {
        if (![contentLabel.attributedText isEqualToAttributedString:label.attributedText])
            contentLabel.attributedText = label.attributedText;
    } else if (![contentLabel.text isEqualToString:label.text]) {
        contentLabel.text = label.text;
    }
}

// a long line on always-on: the same track as while locking, standing still where that ended.
static BOOL DateLyricsHoldAODLine(_UIAnimatingLabel *label) {
    CGFloat width = CGRectGetWidth(label.bounds);
    CGFloat textWidth = DateLyricsMeasuredLineWidth(label.attributedText.string ?: label.text, label.font);
    if (!label.superview || textWidth <= width + 0.5 || width <= 1.0) return NO;
    UIView *container = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
    UIView *track = objc_getAssociatedObject(label, kDateLyricsMarqueeTrackKey);
    UILabel *content = objc_getAssociatedObject(label, kDateLyricsMarqueeContentLabelKey);
    if (!container || !track || !content) {
        container = [[UIView alloc] initWithFrame:label.frame]; container.clipsToBounds = YES; container.userInteractionEnabled = NO;
        track = [UIView new]; content = DateLyricsCopyHandoffLabel(label);
        content.textAlignment = NSTextAlignmentLeft; content.lineBreakMode = NSLineBreakByClipping;
        [track addSubview:content]; [container addSubview:track];
        [label.superview insertSubview:container aboveSubview:label];
        objc_setAssociatedObject(label, kDateLyricsMarqueeContainerKey, container, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, kDateLyricsMarqueeTrackKey, track, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, kDateLyricsMarqueeContentLabelKey, content, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    container.frame = label.frame;
    track.bounds = CGRectMake(0, 0, textWidth, CGRectGetHeight(label.bounds));
    track.center = CGPointMake(textWidth * 0.5, CGRectGetHeight(label.bounds) * 0.5);
    content.frame = track.bounds;
    content.adjustsFontSizeToFitWidth = NO;
    NSString *line = label.attributedText.string ?: label.text;
    DateLyricsLineLook look = DateLyricsLookForPiece(line, NSMakeRange(0, line.length), label.font, width, label.textAlignment);
    track.layer.transform = DateLyricsLookTransform(look.x, look.scale);
    [CATransaction commit];
    DateLyricsDisplayMorph *handoff = objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey);
    // hidden until the moving copy is done.
    container.hidden = handoff != nil;
    DateLyricsRefreshMarqueeContent(label); DateLyricsSynchronizeOwnerVisibility(label);
    return YES;
}

// a long line stands where it would be at the dragged moment.
static void DateLyricsScrubMarquee(_UIAnimatingLabel *label, UIView *track, CGFloat overflow) {
    NSTimeInterval length = [objc_getAssociatedObject(label, kDateLyricsMarqueeDurationKey) doubleValue];
    NSTimeInterval hold = [objc_getAssociatedObject(label, kDateLyricsMarqueeHoldKey) doubleValue];
    NSTimeInterval phase = DateLyricsCurrentRenderElapsed() - [objc_getAssociatedObject(label, kDateLyricsMarqueeOriginKey) doubleValue];
    phase = MIN(length, MAX(0.0, phase));
    CGFloat x = DateLyricsMarqueeXForPhase(phase, length, hold, overflow);
    // whatever was about to move this track is outdated now.
    NSUInteger run = [objc_getAssociatedObject(label, kDateLyricsMarqueeRunGenerationKey) unsignedIntegerValue] + 1;
    objc_setAssociatedObject(label, kDateLyricsMarqueeRunGenerationKey, @(run), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSNumber *shown = [track.layer.presentationLayer valueForKeyPath:@"transform.translation.x"];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [track.layer removeAnimationForKey:@"DateLyricsMarquee"];
    [track.layer removeAnimationForKey:@"DateLyricsMarqueeSettle"];
    track.layer.transform = CATransform3DMakeTranslation(x, 0.0, 0.0);
    if (shown && fabs(shown.doubleValue - x) > 0.5) {
        CABasicAnimation *glide = [CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
        glide.fromValue = shown;
        glide.toValue = @(x);
        glide.duration = kDateLyricsScrubGlide;
        glide.beginTime = [track.layer convertTime:CACurrentMediaTime() fromLayer:nil];
        glide.timingFunction = DateLyricsQuadEaseOut();
        [track.layer addAnimation:glide forKey:@"DateLyricsMarqueeSettle"];
    }
    [CATransaction commit];
    objc_setAssociatedObject(label, kDateLyricsMarqueeFrozenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kDateLyricsMarqueeFrozenSettledPhaseKey, @(phase), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// render the full line in an isolated clipped overlay. the stock label remains
// available for vertical/scale transitions, so marquee and line animations never
// compete for the same transform.

static BOOL DateLyricsStartMarquee(_UIAnimatingLabel *label, CGFloat overflow, NSDictionary *payload) {
    if (![label isKindOfClass:UILabel.class] || !label.superview) return NO;
    if (overflow <= 0.5) return NO;


    BOOL wasFrozen = [objc_getAssociatedObject(label, kDateLyricsMarqueeFrozenKey) boolValue];
    UIView *existingTrack = objc_getAssociatedObject(label, kDateLyricsMarqueeTrackKey);
    if ([existingTrack isKindOfClass:UIView.class]) {
        id existingLineId = objc_getAssociatedObject(label, kDateLyricsMarqueeLineIdKey);
        id payloadLineId = payload[@"lineId"];
        UIView *existingContainer = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
        CGFloat existingViewportWidth = CGRectGetWidth(existingContainer.bounds);
        CGFloat existingOverflow = CGRectGetWidth(existingTrack.bounds) - existingViewportWidth;
        BOOL sameLine = existingLineId && payloadLineId && (existingLineId == payloadLineId || [existingLineId isEqual:payloadLineId]);

        UILabel *existingContentLabel = objc_getAssociatedObject(label, kDateLyricsMarqueeContentLabelKey);
        NSString *existingText = existingContentLabel.text ?: existingContentLabel.attributedText.string;
        NSString *payloadText = payload[@"text"];
        BOOL sameText = (!existingText && !payloadText) || (existingText && payloadText && [existingText isEqualToString:payloadText]);

        BOOL identityOK = sameLine && sameText &&
                          fabs(existingViewportWidth - CGRectGetWidth(label.bounds)) < 0.5 &&
                          fabs(existingOverflow - overflow) < 0.5;
        if (!identityOK) {
            DateLyricsStopMarquee(label);
            // fall through to rebuild below.
        } else if (gDateLyricsScrubbing) {
            DateLyricsScrubMarquee(label, existingTrack, existingOverflow);
            return YES;
        } else if (!wasFrozen) {
            return YES;
        } else {
            double rate = MAX(0.0, [gDateLyricsLocalAnchor[@"rate"] doubleValue]);
            if (rate <= 0.0) {
                return YES;
            }

            NSTimeInterval elapsed = DateLyricsCurrentRenderElapsed();
            NSTimeInterval marqueeOrigin = [objc_getAssociatedObject(label, kDateLyricsMarqueeOriginKey) doubleValue];
            NSTimeInterval timelineDuration = [objc_getAssociatedObject(label, kDateLyricsMarqueeDurationKey) doubleValue];
            NSTimeInterval holdDuration = [objc_getAssociatedObject(label, kDateLyricsMarqueeHoldKey) doubleValue];

            CGFloat resumeOverflow = CGRectGetWidth(existingTrack.bounds) - CGRectGetWidth(existingContainer.bounds);

            NSNumber *storedPhase = objc_getAssociatedObject(label, kDateLyricsMarqueeFrozenSettledPhaseKey);
            NSTimeInterval settledPhase = storedPhase
                ? storedPhase.doubleValue
                : MIN(timelineDuration, MAX(0.0, elapsed - marqueeOrigin));

            NSUInteger gen = [objc_getAssociatedObject(label, kDateLyricsMarqueeRunGenerationKey) unsignedIntegerValue] + 1;
            objc_setAssociatedObject(label, kDateLyricsMarqueeRunGenerationKey, @(gen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            DateLyricsClearFrozenMarquee(label);

            NSTimeInterval settleRemaining = 0.0;
            CAAnimation *settle = [existingTrack.layer animationForKey:@"DateLyricsMarqueeSettle"];
            if (settle) {
                CFTimeInterval localNow = [existingTrack.layer convertTime:CACurrentMediaTime() fromLayer:nil];
                settleRemaining = MAX(0.0, settle.duration - (localNow - settle.beginTime));
            }

            __weak _UIAnimatingLabel *weakLabel = label;
            __weak UIView *weakTrack = existingTrack;
            void (^launch)(void) = ^{
                _UIAnimatingLabel *strongLabel = weakLabel;
                UIView *strongTrack = weakTrack;
                if (!strongLabel || !strongTrack) return;
                if ([objc_getAssociatedObject(strongLabel, kDateLyricsMarqueeRunGenerationKey) unsignedIntegerValue] != gen) return;
                // below zero the line is in but has not begun.
                NSTimeInterval launchPhase = MAX(-1.25, DateLyricsCurrentRenderElapsed() - marqueeOrigin);
                NSTimeInterval remaining = MAX(0.0, (timelineDuration - launchPhase) / rate);
                [strongTrack.layer removeAnimationForKey:@"DateLyricsMarqueeSettle"];
                [CATransaction begin]; [CATransaction setDisableActions:YES];
                strongTrack.layer.transform = CATransform3DMakeTranslation(-resumeOverflow, 0, 0);
                [CATransaction commit];
                if (remaining > 1.0 / 60.0) {
                    NSMutableArray *vals = [NSMutableArray array];
                    const NSInteger kSteps = 60;
                    // accelerate out of the pause: warp the sampled time so speed ramps up from
                    // rest over a short window, then continues at the line's own pace and still
                    // lands on the line's end.  mirrors the decelerating glide on pause.
                    // the pause glide parked the track slightly ahead of the line's clock.  hold
                    // still until the clock reaches it, then accelerate from rest.
                    NSTimeInterval holdTime = MIN(MIN(MAX(0.0, (settledPhase - launchPhase) / rate), launchPhase < 0.0 ? 1.25 : 0.30),
                                                  remaining * 0.5);
                    NSTimeInterval activeTime = remaining - holdTime;
                    double rampFraction = activeTime > 0.15
                        ? MIN(kDateLyricsResumeRampDuration, activeTime * 0.5) / activeTime : 0.0;
                    for (NSInteger i = 0; i <= kSteps; i++) {
                        NSTimeInterval t = remaining * ((double)i / kSteps);
                        double warped = t <= holdTime ? 0.0
                            : DateLyricsEaseInProfile((t - holdTime) / activeTime, rampFraction);
                        NSTimeInterval p = settledPhase + (timelineDuration - settledPhase) * warped;
                        [vals addObject:@(DateLyricsMarqueeXForPhase(p, timelineDuration, holdDuration, resumeOverflow))];
                    }
                    CAKeyframeAnimation *go = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
                    go.values = vals;
                    go.calculationMode = kCAAnimationLinear;
                    go.duration = remaining;
                    go.beginTime = [strongTrack.layer convertTime:CACurrentMediaTime() fromLayer:nil];
                    go.removedOnCompletion = NO;
                    go.fillMode = kCAFillModeBoth;
                    DateLyricsLimitFrameRate(go, resumeOverflow / remaining);
                    [strongTrack.layer addAnimation:go forKey:@"DateLyricsMarquee"];
                }
            };

            NSTimeInterval totalDelay = settleRemaining;
            if (totalDelay > 0.001) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(totalDelay * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), launch);
            } else {
                launch();
            }

            return YES;
        }
    }
    DateLyricsClearFrozenMarquee(label);
    DateLyricsStopMarquee(label);

    CGRect viewportFrame = label.frame;
    CGFloat viewportWidth = CGRectGetWidth(viewportFrame);
    if (viewportWidth <= 1.0) return NO;

    NSTimeInterval lineBegin = [payload[@"lineBegin"] doubleValue];
    NSTimeInterval lineEnd = [payload[@"lineEnd"] doubleValue];
    NSTimeInterval nowElapsed = MAX(0.0, DateLyricsCurrentRenderElapsed());

    // anchor scrolling to the lyric timeline so seeks and late attachments
    // join the current phase instead of racing from the beginning.
    BOOL lineWindowUsable = payload[@"lineBegin"] != nil && lineEnd > lineBegin;
    NSTimeInterval marqueeOrigin = lineWindowUsable ? lineBegin : nowElapsed;
    NSTimeInterval timelineDuration = lineWindowUsable ? DateLyricsScrollDuration(payload) : MAX(0.0, lineEnd - marqueeOrigin);
    // a line comes in before its time. that only makes it wait longer before it scrolls, and it
    // still arrives with the line's end.
    NSTimeInterval entryPhase = MIN(timelineDuration, MAX(-1.25, nowElapsed - marqueeOrigin));

    static const NSTimeInterval kDateLyricsMinMarqueeWindow = 0.30;
    if (timelineDuration < kDateLyricsMinMarqueeWindow) {
        objc_setAssociatedObject(label, kDateLyricsMarqueeSkippedLineIdKey,
                                 payload[@"lineId"], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, kDateLyricsMarqueeActiveKey, nil, OBJC_ASSOCIATION_ASSIGN);
        return YES;
    }


    UIView *container = [[UIView alloc] initWithFrame:viewportFrame];
    container.userInteractionEnabled = NO;
    container.clipsToBounds = YES;
    container.backgroundColor = UIColor.clearColor;

    UIView *track = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0,
                                                             viewportWidth + overflow,
                                                             CGRectGetHeight(container.bounds))];
    track.userInteractionEnabled = NO;
    track.backgroundColor = UIColor.clearColor;
    UILabel *contentLabel = [[UILabel alloc] initWithFrame:track.bounds];
    contentLabel.numberOfLines = 1;
    contentLabel.adjustsFontSizeToFitWidth = NO;
    contentLabel.lineBreakMode = NSLineBreakByClipping;
    contentLabel.textAlignment = NSTextAlignmentLeft;
    contentLabel.font = label.font;
    contentLabel.textColor = label.textColor;
    contentLabel.backgroundColor = UIColor.clearColor;
    contentLabel.attributedText = DateLyricsLetters(label);
    if (!contentLabel.attributedText) contentLabel.text = label.text;
    [track addSubview:contentLabel];
    [container addSubview:track];
    if (DateLyricsTextIsRightToLeft(contentLabel.text)) {
        // the sentence starts at the right end. mirror the whole scroll, and the text once more
        // so it stays readable; every position below can then stay as it is.
        container.layer.sublayerTransform = CATransform3DMakeScale(-1.0, 1.0, 1.0);
        contentLabel.transform = CGAffineTransformMakeScale(-1.0, 1.0);
    }

    [label.superview insertSubview:container aboveSubview:label];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    track.layer.transform = CATransform3DMakeTranslation(-overflow, 0.0, 0.0);
    [CATransaction commit];

    NSTimeInterval holdDuration = DateLyricsMarqueeHoldForLine(timelineDuration, overflow);
    objc_setAssociatedObject(label, kDateLyricsMarqueeOriginKey, @(marqueeOrigin), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kDateLyricsMarqueeDurationKey, @(timelineDuration), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kDateLyricsMarqueeHoldKey, @(holdDuration), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    double rate = MAX(0.0, [gDateLyricsLocalAnchor[@"rate"] doubleValue]);

    // the model stays parked at the end of the scroll (set above to -overflow,
    // which is xforphase(timelineduration)). the keyframe animation below carries
    // fillmode kcafillmodeboth and starts at entryphase, so it drives the display
    // from the phase the line has actually reached; the model is only what the
    // track rests at once that animation is gone, which is the finished position.
    NSTimeInterval remainingPhase = MAX(0.0, timelineDuration - entryPhase);
    NSDictionary *rejoin = objc_getAssociatedObject(label, kDateLyricsMarqueeWakeRejoinKey);
    BOOL rejoinAfterWake = rate > 0.0 && [rejoin[@"line"] isEqual:payload[@"lineId"]];
    // the wake animation already met the live curve. continue its normal
    // motion immediately; only blend again if a late callback left a gap.
    if (rejoinAfterWake && [rejoin[@"predicted"] boolValue] &&
        fabs([rejoin[@"startX"] doubleValue] - DateLyricsMarqueeXForPhase(entryPhase, timelineDuration, holdDuration, overflow)) < 0.5)
        rejoinAfterWake = NO;
    objc_setAssociatedObject(label, kDateLyricsMarqueeWakeRejoinKey, nil, OBJC_ASSOCIATION_ASSIGN);
    NSMutableArray *vals = [NSMutableArray array];
    const NSInteger kSteps = 60;
    for (NSInteger i = 0; i <= kSteps; i++) {
        NSTimeInterval p = entryPhase + remainingPhase * ((double)i / kSteps);
        CGFloat x = rejoinAfterWake ? (rejoin[@"velocity"]
            ? DateLyricsMarqueeHandoffWakeMotionX(p, entryPhase, timelineDuration, holdDuration, overflow, rate, [rejoin[@"startX"] doubleValue], [rejoin[@"velocity"] doubleValue], 0.35)
            : DateLyricsMarqueeWakeX(p, entryPhase, timelineDuration, holdDuration, overflow, rate, [rejoin[@"startX"] doubleValue]))
            : DateLyricsMarqueeXForPhase(p, timelineDuration, holdDuration, overflow);
        [vals addObject:@(x)];
    }
    CAKeyframeAnimation *scroll = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    scroll.values = vals;
    scroll.calculationMode = kCAAnimationLinear;
    if (remainingPhase <= 0.0) {
        objc_setAssociatedObject(label, kDateLyricsMarqueeTrackKey, track, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, kDateLyricsMarqueeContentLabelKey, contentLabel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, kDateLyricsMarqueeContainerKey, container, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, kDateLyricsMarqueeActiveKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        gDateLyricsActiveMarqueeCount++;
        DateLyricsSynchronizeOwnerVisibility(label);
        return YES;
    }
    scroll.duration = rate > 0.0 ? remainingPhase / rate : remainingPhase;
    DateLyricsLimitFrameRate(scroll, overflow / scroll.duration);
    scroll.removedOnCompletion = NO;
    scroll.fillMode = kCAFillModeBoth;
    // use begintime offset instead of timeoffset to avoid local-time modulo wrap-to-zero.
    CFTimeInterval localNow = [track.layer convertTime:CACurrentMediaTime() fromLayer:nil];
    if (rate > 0.0) {
        scroll.speed = 1.0;
        scroll.timeOffset = 0.0;
        scroll.beginTime = localNow;
        [track.layer addAnimation:scroll forKey:@"DateLyricsMarquee"];
    } else {
        // park marquees built during pause at the current line phase and mark
        // them frozen, so playback resumes them instead of reusing a parked track.
        CGFloat parkedX = DateLyricsMarqueeXForPhase(entryPhase, timelineDuration, holdDuration, overflow);
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        track.layer.transform = CATransform3DMakeTranslation(parkedX, 0.0, 0.0);
        [CATransaction commit];
        objc_setAssociatedObject(label, kDateLyricsMarqueeFrozenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(label, kDateLyricsMarqueeFrozenSettledPhaseKey, @(MAX(0.0, entryPhase)), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    if (rate > 0.0) {
        NSUInteger gen = [objc_getAssociatedObject(label, kDateLyricsMarqueeRunGenerationKey) unsignedIntegerValue] + 1;
        objc_setAssociatedObject(label, kDateLyricsMarqueeRunGenerationKey, @(gen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    }

    objc_setAssociatedObject(label, kDateLyricsMarqueeContainerKey, container, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kDateLyricsMarqueeContentLabelKey, contentLabel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kDateLyricsMarqueeTrackKey, track, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kDateLyricsMarqueeActiveKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gDateLyricsActiveMarqueeCount++;
    DateLyricsSynchronizeOwnerVisibility(label);

    return YES;
}

static NSString *GetLyricsRootPath(void) {
    if (DateLyricsIsSpringBoardHost()) return DateLyricsStorageMusicDirectory(NSClassFromString(@"LSApplicationProxy"));
    // music's own container is stable for its process lifetime.
    static NSString *path;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        path = DateLyricsStorageLocalDirectory();
        if (path.length) [[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
    });
    return path;
}

@interface DateLyricsWordTTMLParserDelegate : NSObject <NSXMLParserDelegate>
@property (nonatomic, strong) NSMutableArray<DateLyricsTimedLine *> *lines;
@property (nonatomic, strong) DateLyricsTimedLine *currentLine;
@property (nonatomic, strong) NSMutableArray<DateLyricsTimedWord *> *currentWords;
@property (nonatomic, strong) NSMutableString *pendingSeparator;
@property (nonatomic, strong) NSMutableString *currentSpanText;
@property (nonatomic, assign) BOOL insideParagraph;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *spanBackgroundStack;
@end

@implementation DateLyricsWordTTMLParserDelegate

- (instancetype)init {
    self = [super init];
    if (self) {
        _lines = [NSMutableArray array];
        _pendingSeparator = [NSMutableString string];
        _spanBackgroundStack = [NSMutableArray array];
    }
    return self;
}

- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)elementName namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName attributes:(NSDictionary<NSString *,NSString *> *)attributeDict {
    if ([elementName isEqualToString:@"p"]) {
        self.insideParagraph = YES;
        self.currentLine = [DateLyricsTimedLine new];
        self.currentLine.begin = DateLyricsParseTimeString(attributeDict[@"begin"]);
        self.currentLine.end = DateLyricsParseTimeString(attributeDict[@"end"]);
        self.currentWords = [NSMutableArray array];
        [self.spanBackgroundStack removeAllObjects];
        [self.pendingSeparator setString:@""];
    } else if (self.insideParagraph && [elementName isEqualToString:@"span"]) {
        NSString *role = attributeDict[@"ttm:role"] ?: attributeDict[@"role"];
        BOOL isBackground = [role isEqualToString:@"x-bg"] || [[self.spanBackgroundStack lastObject] boolValue];
        [self.spanBackgroundStack addObject:@(isBackground)];
        BOOL hasTiming = attributeDict[@"begin"] != nil || attributeDict[@"end"] != nil;
        if (hasTiming) {
            DateLyricsTimedWord *word = [DateLyricsTimedWord new];
            word.begin = DateLyricsParseTimeString(attributeDict[@"begin"]);
            word.end = DateLyricsParseTimeString(attributeDict[@"end"]);
            word.separatorBefore = [self.pendingSeparator copy] ?: @"";
            word.background = isBackground;
            [self.currentWords addObject:word];
            self.currentSpanText = [NSMutableString string];
            [self.pendingSeparator setString:@""];
        }
    }
}

- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)string {
    if (!self.insideParagraph || string.length == 0) return;
    if (self.currentSpanText) {
        [self.currentSpanText appendString:string];
    } else {
        [self.pendingSeparator appendString:string];
    }
}

- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)elementName namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName {
    if ([elementName isEqualToString:@"span"]) {
        if (self.currentSpanText) {
            DateLyricsTimedWord *word = self.currentWords.lastObject;
            if (word && !word.text.length) {
                word.text = [self.currentSpanText copy];
            }
            self.currentSpanText = nil;
        }
        if (self.spanBackgroundStack.count > 0) {
            [self.spanBackgroundStack removeLastObject];
        }
    } else if ([elementName isEqualToString:@"p"] && self.currentLine) {
        NSMutableString *fullText = [NSMutableString string];
        for (DateLyricsTimedWord *word in self.currentWords) {
            if (word.separatorBefore.length > 0) {
                [fullText appendString:word.separatorBefore];
            }
            if (word.text.length > 0) {
                [fullText appendString:word.text];
            }
        }
        self.currentLine.text = [fullText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        self.currentLine.words = [self.currentWords copy];
        if (self.currentLine.text.length > 0 && self.currentLine.words.count > 0) {
            [self.lines addObject:self.currentLine];
        }
        self.currentLine = nil;
        self.currentWords = nil;
        self.insideParagraph = NO;
        [self.spanBackgroundStack removeAllObjects];
        [self.pendingSeparator setString:@""];
    }
}

@end

static void DateLyricsNormalizeWordLines(NSArray<DateLyricsTimedLine *> *lines) {
    for (DateLyricsTimedLine *line in lines) {
        if (line.words.count == 0) continue;

        NSMutableString *reconstructed = [NSMutableString string];
        for (NSUInteger i = 0; i < line.words.count; i++) {
            DateLyricsTimedWord *word = line.words[i];
            if (i == 0) word.separatorBefore = @"";
            [reconstructed appendString:word.separatorBefore ?: @""];
            [reconstructed appendString:word.text ?: @""];
        }

        line.text = [reconstructed copy];
    }
}

static NSArray<DateLyricsTimedLine *> *DateLyricsParseWordTimedLines(NSData *data) {
    if (!data.length) return nil;
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:data];
    DateLyricsWordTTMLParserDelegate *delegate = [DateLyricsWordTTMLParserDelegate new];
    parser.delegate = delegate;
    BOOL ok = [parser parse];

    if (!ok || delegate.lines.count == 0) return nil;

    NSMutableArray<DateLyricsTimedLine *> *parsedLines = [delegate.lines mutableCopy];
    [parsedLines sortUsingComparator:^NSComparisonResult(DateLyricsTimedLine *left, DateLyricsTimedLine *right) {
        return left.begin < right.begin ? NSOrderedAscending : (left.begin > right.begin ? NSOrderedDescending : NSOrderedSame);
    }];

    // bounds validation
    for (DateLyricsTimedLine *line in parsedLines) {
        if (line.begin < 0.0) line.begin = 0.0;
        if (line.end < line.begin) line.end = line.begin + 5.0;
        for (DateLyricsTimedWord *word in line.words) {
            if (word.begin < line.begin) word.begin = line.begin;
            if (word.end < word.begin) word.end = word.begin + 0.1;
        }
    }

    DateLyricsNormalizeWordLines(parsedLines);
    return [parsedLines copy];
}

static BOOL DateLyricsWordLinesHaveTiming(NSArray<DateLyricsTimedLine *> *lines) {
    if (lines.count == 0) return NO;
    BOOL hasTiming = NO;
    for (DateLyricsTimedLine *line in lines) {
        if (!isfinite(line.begin) || !isfinite(line.end)) return NO;
        for (DateLyricsTimedWord *word in line.words) {
            if (!isfinite(word.begin) || !isfinite(word.end)) return NO;
            if (word.end > word.begin) hasTiming = YES;
        }
    }
    return hasTiming;
}

static BOOL DateLyricsLineItemsHaveTiming(NSArray<MSVLyricsLine *> *lines) {
    if (lines.count == 0) return NO;
    BOOL hasTiming = NO;
    for (MSVLyricsLine *line in lines) {
        if (!isfinite(line.startTime) || !isfinite(line.endTime)) return NO;
        if (line.endTime > line.startTime) hasTiming = YES;
        // some line-synced responses provide only increasing start times.
        if (line.startTime > 0.001) hasTiming = YES;
    }
    return hasTiming;
}

static void DateLyricsTouchMemoryCacheLocked(NSNumber *storeID) {
    if (!storeID) return;
    [gLyricsCacheOrder removeObject:storeID];
    [gLyricsCacheOrder addObject:storeID];
    while (gLyricsCacheOrder.count > kDateLyricsMaxMemoryCacheEntries) {
        NSNumber *oldestStoreID = gLyricsCacheOrder.firstObject;
        [gLyricsCacheOrder removeObjectAtIndex:0];
        [gLyricsCache removeObjectForKey:oldestStoreID];
        [gWordLyricsCache removeObjectForKey:oldestStoreID];
    }
}

static void DateLyricsPruneDiskCacheAtPath(NSString *rootPath) {
    if (!rootPath.length) return;

    NSArray<NSString *> *entries = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:rootPath error:nil];
    NSMutableArray<NSDictionary *> *files = [NSMutableArray array];
    NSMutableArray<NSDictionary *> *scoreFiles = [NSMutableArray array];
    for (NSString *entry in entries) {
        BOOL isAppleLyrics = [entry hasPrefix:@"syllable-lyrics_"] && [entry hasSuffix:@".xml"];
        BOOL isScore = [entry hasPrefix:@"score-"] && [entry hasSuffix:@".json"];
        if (!isAppleLyrics && !isScore) continue;
        NSString *path = [rootPath stringByAppendingPathComponent:entry];
        NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
        if (![attributes.fileType isEqualToString:NSFileTypeRegular]) continue;
        NSMutableArray *destination = isScore ? scoreFiles : files;
        [destination addObject:@{ @"path": path, @"date": attributes[NSFileModificationDate] ?: [NSDate distantPast] }];
    }
    for (NSMutableArray<NSDictionary *> *cacheFiles in @[files, scoreFiles]) {
        [cacheFiles sortUsingComparator:^NSComparisonResult(NSDictionary *left, NSDictionary *right) {
            return [left[@"date"] compare:right[@"date"]];
        }];
        while (cacheFiles.count > (cacheFiles == files ? kDateLyricsMaxAppleFiles : kDateLyricsMaxScoreFiles)) {
            NSDictionary *oldest = cacheFiles.firstObject;
            [[NSFileManager defaultManager] removeItemAtPath:oldest[@"path"] error:nil];
            [cacheFiles removeObjectAtIndex:0];
        }
    }
}

static NSString *DateLyricsScoreRootPath(NSInteger trackID) {
    if (!DateLyricsIsExternalTrack(trackID)) return GetLyricsRootPath();
    NSString *path = DateLyricsExternalScoreDirectory;
    [[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
    return path;
}

static void DateLyricsPruneDiskCache(void) {
    static NSTimeInterval lastPruneTime = 0;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (now - lastPruneTime < 3600.0) return;
    lastPruneTime = now;
    DateLyricsPruneDiskCacheAtPath(DateLyricsIsSpringBoardHost()
        ? DateLyricsExternalScoreDirectory : GetLyricsRootPath());
}

static NSString *DateLyricsAppleScorePath(NSInteger storeID) {
    return DateLyricsStorageScorePath(DateLyricsScoreRootPath(storeID), storeID, @"apple");
}

// the historical musixmatch filename holds the best score from any online provider.
static NSString *DateLyricsMusixmatchScorePath(NSInteger storeID) {
    return DateLyricsStorageScorePath(DateLyricsScoreRootPath(storeID), storeID, @"musixmatch");
}

static NSString *DateLyricsActiveScorePath(NSInteger storeID) {
    return DateLyricsStorageScorePath(DateLyricsScoreRootPath(storeID), storeID, @"");
}

static DateLyricsScore *DateLyricsScoreAtPath(NSString *path) {
    if (!path.length) return nil;
    NSData *data = DateLyricsStorageReadData(path);
    return data.length > 0 ? [[DateLyricsScore alloc] initWithJSONData:data] : nil;
}

// both paths are sibling files. posix rename replaces an existing destination
// atomically; failure leaves the old score intact for readers.
static BOOL DateLyricsAtomicReplaceFile(NSString *temporaryPath, NSString *destinationPath) {
    return rename(temporaryPath.fileSystemRepresentation, destinationPath.fileSystemRepresentation) == 0;
}

// a song that is played again saves the same bytes. mark the file as recently used instead of
// writing it and waking everybody who watches it.
static BOOL DateLyricsFileAlreadyHolds(NSString *path, NSData *data) {
    if (!data.length || ![DateLyricsStorageReadData(path) isEqualToData:data]) return NO;
    utimes(path.fileSystemRepresentation, NULL);
    return YES;
}

static BOOL DateLyricsPublishBestScore(NSInteger storeID) {
    if (storeID <= 0) return NO;
    DateLyricsScore *apple = DateLyricsScoreAtPath(DateLyricsAppleScorePath(storeID));
    DateLyricsScore *musixmatch = gDateLyricsMusixmatchEnabled
        ? DateLyricsScoreAtPath(DateLyricsMusixmatchScorePath(storeID)) : nil;
    if (!DateLyricsSourceAllowedForMatchMode(musixmatch.source, gDateLyricsRelaxedMatching)) musixmatch = nil;
    DateLyricsScore *best = nil;
    if (apple.hasWordTiming) best = apple;
    // words from a copy of another length only stay while apple has no lines.
    else if (musixmatch.hasWordTiming && !(apple.lines.count && [musixmatch.source isEqualToString:@"musixmatch-length"])) best = musixmatch;
    else if (apple.lines.count > 0) best = apple;
    else if (musixmatch.lines.count > 0) best = musixmatch;

    NSString *activePath = DateLyricsActiveScorePath(storeID);
    if (!activePath.length) return NO;
    BOOL published = NO;
    if (!best) {
        [[NSFileManager defaultManager] removeItemAtPath:activePath error:nil];
        published = ![[NSFileManager defaultManager] fileExistsAtPath:activePath];
    } else {
        NSData *data = nil;
        // preserve the provider's original json so ranges and future fields are intact.
        NSString *sourcePath = [best.source hasPrefix:@"musixmatch"]
            ? DateLyricsMusixmatchScorePath(storeID) : DateLyricsAppleScorePath(storeID);
        data = DateLyricsStorageReadData(sourcePath);
        if (DateLyricsFileAlreadyHolds(activePath, data)) return YES;
        NSString *tmp = [NSString stringWithFormat:@"%@.%@.tmp", activePath, [NSUUID UUID].UUIDString];
        if (data && [data writeToFile:tmp atomically:YES]) {
            published = DateLyricsAtomicReplaceFile(tmp, activePath);
            if (!published) [[NSFileManager defaultManager] removeItemAtPath:tmp error:nil];
        }
    }
    if (published) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            CFSTR("com.shalamand3r.datelyrics/score.changed"), NULL, NULL, YES);
    }
    return published;
}

static BOOL DateLyricsWriteScoreJSON(NSInteger storeID, NSArray<NSDictionary *> *linesArray, BOOL hasWordTiming, NSString *source, NSTimeInterval duration) {
    if (storeID <= 0 || linesArray.count == 0) return NO;

    NSMutableDictionary *score = [NSMutableDictionary dictionary];
    score[@"protocol"] = @3;
    score[@"kind"] = @"score";
    score[@"trackId"] = @(storeID);
    if (isfinite(duration) && duration > 0) score[@"duration"] = @(duration);
    NSData *linesData = [NSJSONSerialization dataWithJSONObject:linesArray options:0 error:nil];
    score[@"revision"] = linesData ? [NSString stringWithFormat:@"%lu", (unsigned long)[linesData hash]] : [[NSUUID UUID] UUIDString];
    score[@"hasWordTiming"] = @(hasWordTiming);

    if (source.length > 0) score[@"source"] = source;
    score[@"lines"] = linesArray;

    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:score options:NSJSONWritingSortedKeys error:nil];
    if (!jsonData) return NO;

    BOOL isLoading = [source isEqualToString:@"musixmatch-loading"];
    NSString *path = isLoading ? DateLyricsActiveScorePath(storeID)
        : ([source hasPrefix:@"musixmatch"] ? DateLyricsMusixmatchScorePath(storeID) : DateLyricsAppleScorePath(storeID));
    if (!path.length) return NO;
    if (!isLoading && DateLyricsFileAlreadyHolds(path, jsonData)) return DateLyricsPublishBestScore(storeID);
    NSString *tempPath = [NSString stringWithFormat:@"%@.%@.tmp", path, [NSUUID UUID].UUIDString];
    if (![jsonData writeToFile:tempPath atomically:YES]) return NO;
    BOOL moved = DateLyricsAtomicReplaceFile(tempPath, path);
    if (!moved) [[NSFileManager defaultManager] removeItemAtPath:tempPath error:nil];
    if (!moved) return NO;

    DateLyricsPruneDiskCache();

    if (!isLoading) return DateLyricsPublishBestScore(storeID);
    else CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.shalamand3r.datelyrics/score.changed"), NULL, NULL, YES);
    return YES;
}

static void DateLyricsSerializeScore(NSInteger storeID, NSArray<DateLyricsTimedLine *> *wordLines, NSArray<MSVLyricsLine *> *lyricLines) {
    if (wordLines.count == 0 && lyricLines.count == 0) return;

    NSMutableArray *linesArray = [NSMutableArray array];

    if (wordLines.count > 0) {
        for (DateLyricsTimedLine *line in wordLines) {
            NSMutableDictionary *lineDict = [NSMutableDictionary dictionary];
            lineDict[@"begin"] = @(line.begin);
            lineDict[@"end"] = @(line.end);
            lineDict[@"text"] = line.text ?: @"";

            NSMutableArray *wordsArray = [NSMutableArray array];
            for (DateLyricsTimedWord *word in line.words) {
                [wordsArray addObject:@{
                    @"b": @(word.begin),
                    @"e": @(word.end),
                    @"t": word.text ?: @"",
                    @"s": word.separatorBefore ?: @"",
                    @"bg": @(word.background)
                }];
            }
            lineDict[@"words"] = wordsArray;
            [linesArray addObject:lineDict];
        }
    } else {
        for (MSVLyricsLine *line in lyricLines) {
            NSMutableDictionary *lineDict = [NSMutableDictionary dictionary];
            lineDict[@"begin"] = @(line.startTime);
            lineDict[@"end"] = @(line.endTime);

            id lyricsText = [line respondsToSelector:@selector(lyricsText)] ? [line performSelector:@selector(lyricsText)] : nil;
            NSString *rawTitle = nil;
            if ([lyricsText isKindOfClass:[NSAttributedString class]]) {
                rawTitle = [lyricsText string];
            } else if ([lyricsText isKindOfClass:[NSString class]]) {
                rawTitle = (NSString *)lyricsText;
            }
            lineDict[@"text"] = rawTitle ?: @"";
            [linesArray addObject:lineDict];
        }
    }

    DateLyricsWriteScoreJSON(storeID, linesArray, wordLines.count > 0, @"apple", 0);
}

#include "SDK/CoreLyrics/DateLyricsAdapter.inc"

static NSString *DateLyricsMetadataString(id metadata, NSArray<NSString *> *keys) {
    for (NSString *key in keys) {
        SEL selector = NSSelectorFromString(key);
        if (![metadata respondsToSelector:selector]) continue;
        @try {
            id value = [metadata valueForKey:key];
            if ([value isKindOfClass:NSString.class] && [value length] > 0) return [value copy];
        } @catch (__unused NSException *exception) {
        }
    }
    return nil;
}

static NSTimeInterval DateLyricsMetadataDuration(id metadata) {
    for (NSString *key in @[@"duration", @"durationInSeconds", @"trackDuration", @"playbackDuration", @"totalTime"]) {
        if (![metadata respondsToSelector:NSSelectorFromString(key)]) continue;
        @try {
            id value = [metadata valueForKey:key];
            double duration = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : 0.0;
            if (!isfinite(duration) || duration <= 0.0) continue;
            if ([key isEqualToString:@"totalTime"] && duration > 10000.0) duration /= 1000.0;
            return duration;
        } @catch (__unused NSException *exception) {
        }
    }
    return 0.0;
}

static void DateLyricsStartMusixmatchFallback(NSInteger storeID, NSString *title, NSString *artist,
                                              NSString *album, NSTimeInterval duration, DateLyricsSyncTier appleTier) {
    if (storeID <= 0 || !gDateLyricsMusixmatchEnabled) return;
    if (!DateLyricsIsExternalTrack(storeID) && !DateLyricsShouldFetchMusixmatch(appleTier)) return;
    if (title.length == 0 || artist.length == 0) {
        return;
    }
    if (gMusixmatchPendingTaskIDs[@(storeID)] != nil) return;
    NSTimeInterval retryAfter = [gMusixmatchFailureRetryAfter[@(storeID)] doubleValue];
    if (retryAfter > [[NSDate date] timeIntervalSince1970]) {
        return;
    }

    // a provider cache hit avoids repeating the network lookup offline.
    DateLyricsScore *cachedMusixmatch = DateLyricsScoreAtPath(DateLyricsMusixmatchScorePath(storeID));
    if (!DateLyricsSourceAllowedForMatchMode(cachedMusixmatch.source, gDateLyricsRelaxedMatching)) cachedMusixmatch = nil;
    // other apps have no song ids, so two versions with the same name share one file. the length tells them apart.
    if (cachedMusixmatch.duration > 0 && duration > 0 && fabs(cachedMusixmatch.duration - duration) > 3.0) {
        [NSFileManager.defaultManager removeItemAtPath:DateLyricsMusixmatchScorePath(storeID) error:nil];
        DateLyricsPublishBestScore(storeID);
        cachedMusixmatch = nil;
    }
    if (DateLyricsMusixmatchScoreWins(cachedMusixmatch, appleTier)) {
        DateLyricsPublishBestScore(storeID);
        if (cachedMusixmatch.duration > 0 || !DateLyricsIsExternalTrack(storeID))
            DateLyricsShareCachedScore(storeID, title, artist, album, duration);
        if (cachedMusixmatch.hasWordTiming) return;
    }

    DateLyricsMusixmatchTask *task = [DateLyricsMusixmatchTask new];
    task.storeID = storeID;
    task.title = title;
    task.artist = artist;
    task.album = album;
    task.duration = duration;
    task.appleTier = appleTier;
    task.hasUsableLines = appleTier == DateLyricsSyncTierLine || cachedMusixmatch.lines.count > 0;

    task.cacheGeneration = gDateLyricsCacheGeneration;
    task.musixmatchGeneration = gDateLyricsMusixmatchGeneration;
    task.taskID = [NSUUID UUID].UUIDString;
    gMusixmatchPendingTaskIDs[@(storeID)] = task.taskID;

    NSArray<NSString *> *active = DateLyricsActiveProviders();
    task.totalProviders = active.count;
    task.currentProviderIndex = 1;

    if (!task.hasUsableLines) {
        DateLyricsScheduleMusixmatchLoadingScore(task);
    }
    DateLyricsBeginSharedLookup(task);
}

static NSDictionary *gDateLyricsSelectedExternalInfo;
static NSUInteger gDateLyricsExternalSelectionGeneration;
static void DateLyricsRefreshSharedLyrics(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(gLyricsQueue, ^{
        NSInteger selectedID = gDateLyricsSelectedExternalTrack;
        NSDictionary *info = gDateLyricsSelectedExternalInfo;
        if (!selectedID || !info || !gDateLyricsEnabled) return;
        DLLyricsTrack *track = [DLLyricsTrack trackWithTitle:info[@"kMRMediaRemoteNowPlayingInfoTitle"] artist:info[@"kMRMediaRemoteNowPlayingInfoArtist"] duration:[DateLyricsJSONNumber(info[@"kMRMediaRemoteNowPlayingInfoDuration"]) doubleValue]];
        NSUInteger generation = gDateLyricsCacheGeneration, selectionGeneration = gDateLyricsExternalSelectionGeneration;
        [DLLyricsEngine.sharedEngine cachedTrack:track completion:^(DLLyricsResult *result) {
            dispatch_async(gLyricsQueue, ^{
                if (!gDateLyricsEnabled || selectedID != gDateLyricsSelectedExternalTrack ||
                    generation != gDateLyricsCacheGeneration || selectionGeneration != gDateLyricsExternalSelectionGeneration ||
                    !result.lines.count || (result.relaxedMatch && !gDateLyricsRelaxedMatching)) return;
                DateLyricsScore *existing = DateLyricsScoreAtPath(DateLyricsMusixmatchScorePath(selectedID));
                if (!DateLyricsSourceAllowedForMatchMode(existing.source, gDateLyricsRelaxedMatching)) existing = nil;
                if (existing.hasWordTiming || (existing.lines.count && !result.hasWordTiming)) return;
                DateLyricsWriteScoreJSON(selectedID, result.lines, result.hasWordTiming, result.relaxedMatch ? @"musixmatch-relaxed" : @"musixmatch", track.duration);
            });
        }];
    });
}
// podcasts, audiobooks and hour-long recordings have no lyrics to find.
static BOOL DateLyricsIsSong(NSDictionary *info, double duration) {
    NSString *type = DateLyricsJSONString(info[@"kMRMediaRemoteNowPlayingInfoMediaType"]);
    for (NSString *spoken in @[@"podcast", @"audiobook"])
        if (type && [type rangeOfString:spoken options:NSCaseInsensitiveSearch].location != NSNotFound) return NO;
    return duration <= 20 * 60;
}
static void DateLyricsSelectExternalTrack(NSInteger trackID, NSDictionary *info) {
    // the system's dictionary can hold a large cover. keep only what a search needs.
    NSMutableDictionary *kept = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"kMRMediaRemoteNowPlayingInfoTitle", @"kMRMediaRemoteNowPlayingInfoArtist", @"kMRMediaRemoteNowPlayingInfoAlbum",
                            @"kMRMediaRemoteNowPlayingInfoDuration", @"kMRMediaRemoteNowPlayingInfoMediaType"]) kept[key] = info[key];
    // a live stream, or not loaded yet. counts as no length, so a real one that follows is still used.
    if (!isfinite([DateLyricsJSONNumber(kept[@"kMRMediaRemoteNowPlayingInfoDuration"]) doubleValue])) kept[@"kMRMediaRemoteNowPlayingInfoDuration"] = nil;
    NSArray<NSString *> *song = trackID ? DateLyricsExternalSongInInfo(info) : nil;
    if (song) {
        kept[@"kMRMediaRemoteNowPlayingInfoTitle"] = song[0];
        kept[@"kMRMediaRemoteNowPlayingInfoArtist"] = song[1];
    }
    info = kept;
    dispatch_async(gLyricsQueue, ^{
        double length = [DateLyricsJSONNumber(info[@"kMRMediaRemoteNowPlayingInfoDuration"]) doubleValue];
        NSInteger selectedID = gDateLyricsEnabled && DateLyricsIsSong(info, length) ? trackID : 0;
        BOOL sameTrack = selectedID == gDateLyricsSelectedExternalTrack;
        double oldDuration = [DateLyricsJSONNumber(gDateLyricsSelectedExternalInfo[@"kMRMediaRemoteNowPlayingInfoDuration"]) doubleValue];
        gDateLyricsSelectedExternalInfo = selectedID ? [info copy] : nil;
        double duration = [DateLyricsJSONNumber(info[@"kMRMediaRemoteNowPlayingInfoDuration"]) doubleValue];
        if (!isfinite(duration) || duration < 0) duration = 0;
        if (sameTrack && !(oldDuration <= 0 && duration > 0)) return;
        ++gDateLyricsExternalSelectionGeneration;
        [gMusixmatchFailureRetryAfter removeAllObjects]; // leaving a failed track re-arms it
        NSInteger previous = gDateLyricsSelectedExternalTrack;
        gDateLyricsSelectedExternalTrack = selectedID;
        DateLyricsCancelProviderLookup(previous);
        if (!selectedID) return;
        if (sameTrack) [gMusixmatchFailureRetryAfter removeObjectForKey:@(selectedID)];
        id album = info[@"kMRMediaRemoteNowPlayingInfoAlbum"];
        dispatch_block_t search = ^{
            DateLyricsStartMusixmatchFallback(selectedID, info[@"kMRMediaRemoteNowPlayingInfoTitle"],
                info[@"kMRMediaRemoteNowPlayingInfoArtist"], [album isKindOfClass:NSString.class] ? album : nil,
                duration, DateLyricsSyncTierNone);
            DateLyricsRefreshSharedLyrics(NULL, NULL, NULL, NULL, NULL);
        };
        if (duration > 0) { search(); return; }
        // some apps send the length a moment later. without it any version of the song would be
        // accepted, and the search would have to start over.
        NSUInteger generation = gDateLyricsExternalSelectionGeneration;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), gLyricsQueue, ^{
            if (generation == gDateLyricsExternalSelectionGeneration && gDateLyricsSelectedExternalTrack == selectedID) search();
        });
    });
}

static void DateLyricsInvalidateAppleScore(NSInteger storeID) {
    if (storeID <= 0) return;
    NSNumber *storeIDKey = @(storeID);
    pthread_mutex_lock(&gLyricsCacheMutex);
    [gLyricsCache removeObjectForKey:storeIDKey];
    [gWordLyricsCache removeObjectForKey:storeIDKey];
    [gLyricsCacheOrder removeObject:storeIDKey];
    pthread_mutex_unlock(&gLyricsCacheMutex);

    [[NSFileManager defaultManager] removeItemAtPath:DateLyricsAppleScorePath(storeID) error:nil];
    DateLyricsPublishBestScore(storeID);
}

static BOOL DateLyricsXMLDeclaresNoTiming(NSData *data) {
    if (!data.length) return NO;

    NSString *xml = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (xml.length == 0) return NO;

    // apple marks transcript-only ttml explicitly.  check the document before
    // invoking either parser because the private parser still returns one line
    // per <p>, all at time zero, for this format.
    NSRange doubleQuoted = [xml rangeOfString:@"itunes:timing=\"None\"" options:NSCaseInsensitiveSearch];
    if (doubleQuoted.location != NSNotFound) return YES;
    NSRange singleQuoted = [xml rangeOfString:@"itunes:timing='None'" options:NSCaseInsensitiveSearch];
    return singleQuoted.location != NSNotFound;
}

typedef NS_ENUM(NSInteger, DateLyricsParseResult) {
    DateLyricsParseResultSuccess,
    DateLyricsParseResultNoTiming,
    DateLyricsParseResultMalformed,
    DateLyricsParseResultUnsupported
};


// attach custom/word spans onto apple's private line timeline. each word line
// may be used at most once, matches proceed in sorted order, and large internal
// unmatched gaps reject the merge so partial karaoke cannot mis-attach.
static NSArray<DateLyricsTimedLine *> *DateLyricsMergeWordTiming(NSArray<DateLyricsTimedLine *> *wordLines, NSArray<MSVLyricsLine *> *lyricLines) {
    if (wordLines.count == 0 || lyricLines.count == 0) return nil;

    static const NSTimeInterval kMatchTolerance = 0.25;
    static const NSUInteger kMaxInternalSkip = 2;

    NSMutableArray<DateLyricsTimedLine *> *merged = [NSMutableArray array];
    NSMutableIndexSet *usedWordIndexes = [NSMutableIndexSet indexSet];
    NSUInteger matchedWords = 0;
    NSUInteger searchStart = 0;
    NSInteger firstMatchedWordIndex = -1;
    NSInteger lastMatchedWordIndex = -1;

    NSInteger firstMeaningfulWordIndex = -1;
    NSInteger lastMeaningfulWordIndex = -1;
    for (NSUInteger i = 0; i < wordLines.count; i++) {
        DateLyricsTimedLine *wLine = wordLines[i];
        if (!DateLyricsLineHasWordTiming(wLine)) continue;
        if (firstMeaningfulWordIndex < 0) firstMeaningfulWordIndex = (NSInteger)i;
        lastMeaningfulWordIndex = (NSInteger)i;
    }
    if (firstMeaningfulWordIndex < 0) return nil;

    for (MSVLyricsLine *mLine in lyricLines) {
        DateLyricsTimedLine *line = [DateLyricsTimedLine new];
        line.begin = mLine.startTime;
        line.end = mLine.endTime;

        id lyricsText = [mLine respondsToSelector:@selector(lyricsText)] ? [mLine performSelector:@selector(lyricsText)] : nil;
        NSString *rawTitle = nil;
        if ([lyricsText isKindOfClass:[NSAttributedString class]]) {
            rawTitle = [(NSAttributedString *)lyricsText string];
        } else if ([lyricsText isKindOfClass:[NSString class]]) {
            rawTitle = (NSString *)lyricsText;
        }
        line.text = rawTitle ?: @"";
        if (line.text.length == 0) continue;

        DateLyricsTimedLine *bestMatch = nil;
        NSUInteger bestIndex = NSNotFound;
        NSTimeInterval bestDiff = kMatchTolerance;

        for (NSUInteger i = searchStart; i < wordLines.count; i++) {
            if ([usedWordIndexes containsIndex:i]) continue;
            DateLyricsTimedLine *wLine = wordLines[i];
            if (!DateLyricsLineHasWordTiming(wLine)) continue;

            NSTimeInterval diff = fabs(wLine.begin - line.begin);
            // past the ordered window: later word lines only grow farther away.
            if (wLine.begin - line.begin > kMatchTolerance) break;
            if (diff > kMatchTolerance) continue;
            if (!DateLyricsTextsAreSimilar(line.text, wLine.text)) continue;

            if (diff < bestDiff || bestMatch == nil) {
                bestDiff = diff;
                bestMatch = wLine;
                bestIndex = i;
            }
        }

        if (bestMatch && bestIndex != NSNotFound) {
            // reject large unmatched internal gaps between successive matches.
            if (lastMatchedWordIndex >= 0 &&
                bestIndex > (NSUInteger)lastMatchedWordIndex + 1 + kMaxInternalSkip) {
                return nil;
            }

            line.text = bestMatch.text;
            line.words = bestMatch.words;
            [usedWordIndexes addIndex:bestIndex];
            matchedWords++;
            if (firstMatchedWordIndex < 0) firstMatchedWordIndex = (NSInteger)bestIndex;
            lastMatchedWordIndex = (NSInteger)bestIndex;
            searchStart = bestIndex + 1;
        } else {
            line.words = @[];
        }
        DateLyricsAssignCharacterRanges(line);
        [merged addObject:line];
    }

    if (merged.count == 0 || matchedWords == 0) return nil;

    // first and last meaningful karaoke regions must be represented.
    if (firstMatchedWordIndex != firstMeaningfulWordIndex ||
        lastMatchedWordIndex != lastMeaningfulWordIndex) {
        return nil;
    }

    // up to 10% line-only rows is acceptable once per-line timing is resolved.
    if ((double)matchedWords / (double)merged.count >= 0.9) {
        return [merged copy];
    }
    return nil;
}

static DateLyricsParseResult ParseLyricsData(NSData *data, NSInteger iTunesStoreID, __unused NSInteger lyricsAdamID,
                                             BOOL *wordTimingOut, BOOL allowMemoryShortCircuit) {
    if (wordTimingOut) *wordTimingOut = NO;
    if (!data.length || iTunesStoreID <= 0) return DateLyricsParseResultMalformed;

    NSNumber *storeIDKey = @(iTunesStoreID);

    // reparsing a known on-disk xml may reuse the memory cache. fresh network
    // responses must always reparse so higher-quality timing can upgrade the
    // score instead of being blocked by a prior line-timed cache entry.
    if (allowMemoryShortCircuit) {
        NSArray *cachedLineItems = nil;
        NSArray *cachedWordLines = nil;
        BOOL cachedLineTiming = NO;
        BOOL cachedWordTiming = NO;
        BOOL cacheHit = NO;

        pthread_mutex_lock(&gLyricsCacheMutex);
        cachedLineItems = [gLyricsCache[storeIDKey] copy];
        cachedWordLines = [gWordLyricsCache[storeIDKey] copy];
        cachedLineTiming = DateLyricsLineItemsHaveTiming(cachedLineItems);
        cachedWordTiming = DateLyricsWordLinesHaveTiming(cachedWordLines);
        if ((cachedLineItems.count > 0 && cachedLineTiming) || (cachedWordLines.count > 0 && cachedWordTiming)) {
            DateLyricsTouchMemoryCacheLocked(storeIDKey);
            cacheHit = YES;
        }
        pthread_mutex_unlock(&gLyricsCacheMutex);

        if (cacheHit) {
            if (wordTimingOut) *wordTimingOut = cachedWordTiming;
            // serialize outside the mutex, as score writes are disk i/o.
            DateLyricsSerializeScore(iTunesStoreID, cachedWordLines, cachedLineItems);
            return DateLyricsParseResultSuccess;
        }
    }

    if (DateLyricsXMLDeclaresNoTiming(data)) {
        DateLyricsInvalidateAppleScore(iTunesStoreID);
        return DateLyricsParseResultNoTiming;
    }

    NSArray<DateLyricsTimedLine *> *wordLines = DateLyricsParseWordTimedLines(data);
    NSError *parseError = nil;
    NSMutableArray<MSVLyricsLine *> *lyricLines = nil;
    Class parserClass = %c(MSVLyricsTTMLParser);
    if (parserClass) {
        MSVLyricsTTMLParser *parser = [[parserClass alloc] initWithTTMLData:data];
        [parser parseWithError:&parseError];
        if (!parseError) {
            lyricLines = [[parser lyricLines] mutableCopy];
        }
    }
    [lyricLines sortUsingComparator:^NSComparisonResult(MSVLyricsLine *line1, MSVLyricsLine *line2) {
        if (line1.startTime < line2.startTime) {
            return NSOrderedAscending;
        } else if (line1.startTime > line2.startTime) {
            return NSOrderedDescending;
        } else {
            return NSOrderedSame;
        }
    }];

    // a plain transcript has text but no timeline. treat it as no lyrics for
    // datelyrics purposes; displaying it would make one arbitrary line occupy
    // the date view for the entire song. prefer word timing when available, or
    // otherwise valid line timing from apple's parser.
    if (!DateLyricsWordLinesHaveTiming(wordLines)) wordLines = nil;
    if (!DateLyricsLineItemsHaveTiming(lyricLines)) lyricLines = nil;

    if (wordLines && lyricLines) {
        NSArray<DateLyricsTimedLine *> *merged = DateLyricsMergeWordTiming(wordLines, lyricLines);
        if (merged) {
            wordLines = merged;
        } else {
            wordLines = nil; // failed to merge 90%
        }
    }

    if (lyricLines.count == 0 && wordLines.count == 0) {
                DateLyricsInvalidateAppleScore(iTunesStoreID);
        return DateLyricsParseResultUnsupported;
    }

    pthread_mutex_lock(&gLyricsCacheMutex);
    [gLyricsCache removeObjectForKey:storeIDKey];
    [gWordLyricsCache removeObjectForKey:storeIDKey];
    if (lyricLines.count > 0) {
        gLyricsCache[storeIDKey] = [lyricLines copy];
    }
    if (wordLines.count > 0) {
        gWordLyricsCache[storeIDKey] = wordLines;
    }
    DateLyricsTouchMemoryCacheLocked(storeIDKey);
    pthread_mutex_unlock(&gLyricsCacheMutex);

    // publish the normalized timeline for springboard.
    DateLyricsSerializeScore(iTunesStoreID, wordLines, lyricLines);
    if (wordTimingOut) *wordTimingOut = wordLines.count > 0;


    return DateLyricsParseResultSuccess;
}

static BOOL DateLyricsAppleTaskIsCurrent(LyricsTask *task) {
    return gDateLyricsEnabled && task.cacheGeneration == gDateLyricsCacheGeneration &&
        task.selectionGeneration == gDateLyricsSelectionGeneration &&
        task.iTunesStoreID == gDateLyricsSelectedStoreID && task.lyricsAdamID == gDateLyricsSelectedAdamID;
}

static void DateLyricsSelectAppleTrack(NSInteger storeID, NSInteger adamID) {
    if (storeID == gDateLyricsSelectedStoreID && adamID == gDateLyricsSelectedAdamID) return;
    if (storeID != gDateLyricsSelectedStoreID) [gMusixmatchFailureRetryAfter removeAllObjects]; // leaving a failed track re-arms it
    // requests of skipped songs would hold both places until they time out.
    for (LyricsTask *task in gActiveLyricsTasks)
        if (task.request && [task.session respondsToSelector:@selector(cancelRequest:)]) [task.session cancelRequest:task.request];
    gDateLyricsSelectedStoreID = storeID; gDateLyricsSelectedAdamID = adamID;
    ++gDateLyricsSelectionGeneration;
    [gLyricsTaskQueue removeAllObjects];
    // ids belong to the current selection; obsolete callbacks never remove
    // reservations made by a later visit to the same song.
    [gPendingLyricsIDs removeAllObjects];
}

static void DateLyricsFetchAppleTask(LyricsTask *task);
static void ProcessNextTask(void) {
    if (!gSession || !gRequestContext) return;
    while (gLyricsTaskQueue.count && gActiveLyricsTasks.count < 2) {
        LyricsTask *task = gLyricsTaskQueue.firstObject;
        [gLyricsTaskQueue removeObjectAtIndex:0];
        if (!DateLyricsAppleTaskIsCurrent(task)) continue;
        [gActiveLyricsTasks addObject:task];
        DateLyricsFetchAppleTask(task);
    }
}

static void DateLyricsStartBackupForAppleTask(LyricsTask *task, DateLyricsSyncTier tier) {
    DateLyricsStartMusixmatchFallback(task.iTunesStoreID, task.fallbackTitle,
        task.fallbackArtist, task.fallbackAlbum, task.fallbackDuration, tier);
}

static void DateLyricsFetchAppleTask(LyricsTask *task) {
    ICMusicKitURLRequest *request = [[%c(ICMusicKitURLRequest) alloc] initWithURL:task.lyricURL requestContext:gRequestContext];
    task.request = request; task.session = gSession;
    [gSession enqueueDataRequest:request withCompletionHandler:^(ICURLResponse *response, NSError *error) {
        dispatch_async(gLyricsQueue, ^{
            [gActiveLyricsTasks removeObject:task];
            task.request = nil; task.session = nil;
            if (!DateLyricsAppleTaskIsCurrent(task)) {
                ProcessNextTask();
                return;
            }

            // an answer that says no, or that cannot be used, will not change by asking again.
            BOOL taskFailed = NO, retry = NO;

            if (error) {
                taskFailed = YES;
                NSHTTPURLResponse *answer = [response respondsToSelector:@selector(urlResponse)] ? response.urlResponse : nil;
                NSInteger status = [answer isKindOfClass:NSHTTPURLResponse.class] ? answer.statusCode : 0;
                BOOL signIn = status == 401 || status == 403;
                BOOL refused = status >= 400 && status < 500 && !signIn && status != 408 && status != 429;
                retry = !refused && !(signIn && task.retryCount > 0);
                if (refused) DateLyricsSetUnsynchronizedLyricsID(task.lyricsAdamID, YES); // until music restarts
            } else if (![response.bodyData isKindOfClass:[NSData class]]) {
                taskFailed = YES;
            } else {
                id object = [NSJSONSerialization JSONObjectWithData:response.bodyData options:0 error:nil];
                if ([object isKindOfClass:[NSDictionary class]]) {
                    if (((NSDictionary *)object)[@"data"]) {
                        object = ((NSDictionary *)object)[@"data"];
                        if ([object isKindOfClass:[NSArray class]]) {
                            object = ((NSArray *)object).firstObject;
                            if ([object isKindOfClass:[NSDictionary class]]) {
                                object = ((NSDictionary *)object)[@"attributes"];
                                if ([object isKindOfClass:[NSDictionary class]]) {
                                    object = ((NSDictionary *)object)[@"ttml"];
                                }
                            }
                        }
                    } else if (((NSDictionary *)object)[@"ttml"]) {
                        object = ((NSDictionary *)object)[@"ttml"];
                    }
                }

                if (![object isKindOfClass:[NSString class]]) {
                    taskFailed = YES;
                } else {
                    NSData *data = [(NSString *)object dataUsingEncoding:NSUTF8StringEncoding];
                    BOOL hasWordTiming = NO;
                    // fresh network response: never short-circuit on memory cache.
                    DateLyricsParseResult result = data.length > 0
                        ? ParseLyricsData(data, task.iTunesStoreID, task.lyricsAdamID, &hasWordTiming, NO)
                        : DateLyricsParseResultMalformed;

                    if (result == DateLyricsParseResultSuccess) {
                        DateLyricsSetUnsynchronizedLyricsID(task.lyricsAdamID, NO);
                        if (![data writeToFile:task.lyricsFilePath atomically:YES]) {
                            taskFailed = YES;
                        } else {
                            DateLyricsPruneDiskCache();
                            // a backup that started without apple's lines is not needed any more. it would also
                            // accept versions of the song whose length is a little different.
                            DateLyricsCancelProviderLookup(task.iTunesStoreID);
                            if (!hasWordTiming) DateLyricsStartBackupForAppleTask(task, DateLyricsSyncTierLine);
                        }
                    } else {
                        taskFailed = (result != DateLyricsParseResultNoTiming);
                        if (result == DateLyricsParseResultNoTiming) {
                            DateLyricsSetUnsynchronizedLyricsID(task.lyricsAdamID, YES);
                            DateLyricsStartMusixmatchFallback(task.iTunesStoreID, task.fallbackTitle,
                                task.fallbackArtist, task.fallbackAlbum, task.fallbackDuration, DateLyricsSyncTierNone);
                        }
                        [[NSFileManager defaultManager] removeItemAtPath:task.lyricsFilePath error:nil];
                    }
                }
            }

            if (taskFailed) {
                task.retryCount++;
                // the backup does not wait for apple's retries. apple still wins if one succeeds.
                // it is asked for again at the end, in case it was stopped or had no connection.
                if (task.retryCount == 1 || task.retryCount == 3 || !retry) DateLyricsStartBackupForAppleTask(task, DateLyricsSyncTierNone);
                if (retry && task.retryCount < 3) {
                    NSTimeInterval retryDelay = 0.5 * (1 << (task.retryCount - 1));
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(retryDelay * NSEC_PER_SEC)), gLyricsQueue, ^{
                        if (!DateLyricsAppleTaskIsCurrent(task)) {
                            return;
                        }
                        [gLyricsTaskQueue addObject:task];
                        ProcessNextTask();
                    });
                } else {
                    [gPendingLyricsIDs removeObject:@(task.lyricsAdamID)];
                }
            } else {
                [gPendingLyricsIDs removeObject:@(task.lyricsAdamID)];
            }

            ProcessNextTask();
        });
    }];
}

static void AddTaskToQueue(NSInteger iTunesStoreID, NSInteger lyricsAdamID, NSURL *lyricURL,
                           NSString *lyricsFilePath, NSString *fallbackTitle, NSString *fallbackArtist,
                           NSString *fallbackAlbum, NSTimeInterval fallbackDuration) {
    if (iTunesStoreID != gDateLyricsSelectedStoreID || lyricsAdamID != gDateLyricsSelectedAdamID) return;
    if ([gPendingLyricsIDs containsObject:@(lyricsAdamID)]) {
        return;
    }

    LyricsTask *task = [[LyricsTask alloc] init];
    task.iTunesStoreID = iTunesStoreID;
    task.lyricsAdamID = lyricsAdamID;
    task.retryCount = 0;
    task.lyricURL = lyricURL;
    task.lyricsFilePath = lyricsFilePath;
    task.fallbackTitle = fallbackTitle;
    task.fallbackArtist = fallbackArtist;
    task.fallbackAlbum = fallbackAlbum;
    task.fallbackDuration = fallbackDuration;

    task.cacheGeneration = gDateLyricsCacheGeneration;
    task.selectionGeneration = gDateLyricsSelectionGeneration;

    [gLyricsTaskQueue addObject:task];
    [gPendingLyricsIDs addObject:@(lyricsAdamID)];

    ProcessNextTask();
    // music may not have a session yet, or the connection may be too weak to answer. both can take
    // a minute, so start the backup and let apple's answer replace it if it still comes.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), gLyricsQueue, ^{
        if (DateLyricsAppleTaskIsCurrent(task) && !task.retryCount && [gPendingLyricsIDs containsObject:@(task.lyricsAdamID)])
            DateLyricsStartBackupForAppleTask(task, DateLyricsSyncTierNone);
    });
}

%group DateLyricsPrimary

%hook ICURLSession

- (void)enqueueDataRequest:(id)arg1 withCompletionHandler:(ICURLSessionCompletionHandler)arg2 {
    // music can replace its url session or refresh the request context after a
    // token/identity change.  keeping the first objects forever makes all later
    // lyric requests fail after that rotation.
    ICURLSession *session = nil;
    ICMusicKitRequestContext *requestContext = nil;
    if ([arg1 isKindOfClass:%c(ICMusicKitURLRequest)]) {
        ICMusicKitURLRequest *req = arg1;
        session = self;
        requestContext = [req requestContext];
    }
    dispatch_async(gLyricsQueue, ^{
        if (session) {
            gSession = session;
            gRequestContext = requestContext;
        }
        ProcessNextTask();
    });
    %orig;
}

%end

static void DateLyricsProcessNowPlayingClient(MRNowPlayingPlayerClient *client);

%hook MRNowPlayingPlayerClient

- (void)sendContentItemChanges:(NSArray<MRContentItem *> *)contentItems {
    %orig;
    DateLyricsProcessNowPlayingClient(self);
}

%end

static void DateLyricsProcessNowPlayingClient(MRNowPlayingPlayerClient *client) {
    gActivePlayerClient = client;
    if (!gDateLyricsEnabled) return;
    dispatch_async(gLyricsQueue, ^{

        MRContentItem *item = client.nowPlayingContentItem;
        if (!item || ![item respondsToSelector:@selector(metadata)] || !item.metadata) {
            return;
        }
        NSInteger iTunesStoreID = item.metadata.iTunesStoreIdentifier;
        BOOL lyricsAvailable = [item.metadata respondsToSelector:@selector(lyricsAvailable)] && item.metadata.lyricsAvailable;
        NSInteger adamID = [item.metadata respondsToSelector:@selector(lyricsAdamID)]
            ? item.metadata.lyricsAdamID : iTunesStoreID;
        if (iTunesStoreID != gDateLyricsSelectedStoreID) {
            for (NSNumber *track in [gMusixmatchPendingTaskIDs.allKeys copy]) {
                if (track.integerValue == iTunesStoreID) continue;
                DateLyricsCancelProviderLookup(track.integerValue);
            }
        }
        DateLyricsSelectAppleTrack(iTunesStoreID, lyricsAvailable ? adamID : 0);
        NSString *fallbackTitle = DateLyricsMetadataString(item.metadata, @[@"title", @"amLyricsTitle", @"name"]);
        NSString *fallbackArtist = DateLyricsMetadataString(item.metadata, @[@"trackArtistName", @"artist", @"artistName"]);
        NSString *fallbackAlbum = DateLyricsMetadataString(item.metadata, @[@"albumName", @"album", @"collectionName"]);
        NSTimeInterval fallbackDuration = DateLyricsMetadataDuration(item.metadata);

        static NSString *gLastHandledTitle = nil;
        static NSString *gLastHandledArtist = nil;

        if (iTunesStoreID == gLastHandledStoreID &&
            adamID == gLastHandledAdamID &&
            lyricsAvailable == gLastHandledLyricsAvailable &&
            (!fallbackTitle || (gLastHandledTitle && [fallbackTitle isEqualToString:gLastHandledTitle])) &&
            (!fallbackArtist || (gLastHandledArtist && [fallbackArtist isEqualToString:gLastHandledArtist]))) {
            return;
        }

        gLastHandledStoreID = iTunesStoreID;
        gLastHandledAdamID = adamID;
        gLastHandledLyricsAvailable = lyricsAvailable;
        gLastHandledTitle = [fallbackTitle copy];
        gLastHandledArtist = [fallbackArtist copy];

        if (!lyricsAvailable) {
            // a track can lose its lyrics flag while switching items.  remove
            // any score left from an earlier fetch so springboard cannot load
            // it when the new anchor arrives.
            if (iTunesStoreID > 0) {
                DateLyricsInvalidateAppleScore(iTunesStoreID);
                DateLyricsStartMusixmatchFallback(iTunesStoreID, fallbackTitle, fallbackArtist,
                    fallbackAlbum, fallbackDuration, DateLyricsSyncTierNone);
            }
            return;
        }

        if (iTunesStoreID <= 0) {
            return;
        }

        NSInteger lyricsAdamID;
        NSString *lyricURLString;
        NSString *storefront = DateLyricsStorefront();
        NSString *locale = DateLyricsPreferredLocale();
        if ([item.metadata respondsToSelector:@selector(lyricsAdamID)]) {
            lyricsAdamID = item.metadata.lyricsAdamID;
            lyricURLString = [NSString stringWithFormat:@"https://amp-api.music.apple.com/v1/catalog/%@/songs/%lld/syllable-lyrics?l=%@", storefront, (long long)lyricsAdamID, locale];
        } else {
            lyricsAdamID = iTunesStoreID;
            lyricURLString = [NSString stringWithFormat:@"https://se2.itunes.apple.com/WebObjects/MZStoreElements2.woa/wa/ttmlLyrics?id=%lld&l=%@", (long long)iTunesStoreID, locale];
        }
        if (lyricsAdamID <= 0) {
            DateLyricsStartMusixmatchFallback(iTunesStoreID, fallbackTitle, fallbackArtist,
                fallbackAlbum, fallbackDuration, DateLyricsSyncTierNone);
            return;
        }


        NSString *lyricsRoot = GetLyricsRootPath();
        NSString *lyricsFilePath = [lyricsRoot stringByAppendingPathComponent:[NSString stringWithFormat:@"syllable-lyrics_%lld.xml", (long long)lyricsAdamID]];
        if (DateLyricsIsUnsynchronizedLyricsID(lyricsAdamID)) {
            DateLyricsStartMusixmatchFallback(iTunesStoreID, fallbackTitle, fallbackArtist,
                fallbackAlbum, fallbackDuration, DateLyricsSyncTierNone);
            return;
        }
        BOOL lyricsCacheExists = [[NSFileManager defaultManager] fileExistsAtPath:lyricsFilePath];
        if (lyricsCacheExists) {
            NSData *cachedData = DateLyricsStorageReadData(lyricsFilePath);
            BOOL hasWordTiming = NO;
            // existing xml may reuse the memory cache for speed.
            DateLyricsParseResult result = ParseLyricsData(cachedData, iTunesStoreID, lyricsAdamID, &hasWordTiming, YES);
            if (result == DateLyricsParseResultSuccess) {
                if (!hasWordTiming) {
                    DateLyricsStartMusixmatchFallback(iTunesStoreID, fallbackTitle, fallbackArtist,
                        fallbackAlbum, fallbackDuration, DateLyricsSyncTierLine);
                }
                return;
            }
            [[NSFileManager defaultManager] removeItemAtPath:lyricsFilePath error:nil];
            if (result == DateLyricsParseResultNoTiming) {
                DateLyricsSetUnsynchronizedLyricsID(lyricsAdamID, YES);
                DateLyricsStartMusixmatchFallback(iTunesStoreID, fallbackTitle, fallbackArtist,
                    fallbackAlbum, fallbackDuration, DateLyricsSyncTierNone);
                return;
            }
        }

        NSURL *lyricURL = [NSURL URLWithString:lyricURLString];
        if (lyricURL) {
            AddTaskToQueue(iTunesStoreID, lyricsAdamID, lyricURL, lyricsFilePath,
                fallbackTitle, fallbackArtist, fallbackAlbum, fallbackDuration);
        } else {
            DateLyricsStartMusixmatchFallback(iTunesStoreID, fallbackTitle, fallbackArtist,
                fallbackAlbum, fallbackDuration, DateLyricsSyncTierNone);
        }
    });
}

%end

%group DateLyricsSpringBoard

%hook SBScreenSleepCoordinatorBacklightEnvironment
- (instancetype)initWithCoordinator:(id)coordinator {
    id result = %orig;
    gDateLyricsBacklightEnvironment = result;
    return result;
}
- (void)requestDateSpecifiersForDateInterval:(NSDateInterval *)interval previousPresentationDate:(NSDate *)previous
        shouldReset:(BOOL)reset completion:(void (^)(NSDateInterval *, NSArray *))completion {
    BOOL ours = gDateLyricsEnabled && gDateLyricsAODEnabled && NSThread.isMainThread && completion &&
        [interval isKindOfClass:NSDateInterval.class] &&
        [NSClassFromString(@"BLSAlwaysOnDateSpecifier") instancesRespondToSelector:@selector(initWithDate:fidelity:)];
    if (ours && !reset && !gDateLyricsAODTable) {
        // the tweak was switched on in between. start over, so that the time up to here counts too.
        completion(interval, @[]);
        dispatch_async(dispatch_get_main_queue(), ^{ DateLyricsAskForNewAODPictures(@"switched on"); });
        return;
    }
    if (ours) { completion(interval, DateLyricsAODDates(interval, reset)); return; }
    // the own answer of ios is one date in the distant past, which must not follow later ones.
    if (gDateLyricsAODTable && !reset && completion) { completion(interval, @[]); return; }
    gDateLyricsAODTable = nil;
    gDateLyricsAODStamp = @{};
    %orig;
}
- (void)updateToDateSpecifier:(id)specifier sceneContentsUpdated:(void (^)(void))completion {
    NSDate *date = NSThread.isMainThread && [specifier respondsToSelector:@selector(date)] ? [(BLSAlwaysOnDateSpecifier *)specifier date] : nil;
    // the picture is taken as soon as the last part of the screen has answered, so answer when
    // the new line has reached the render server. ios gives up after a second.
    __block BOOL answered = NO;
    void (^answer)(void) = ^{ if (!answered) { answered = YES; if (completion) completion(); } };
    BOOL drawn = NO, waits = NO;
    if (date) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        drawn = DateLyricsDrawAODFrame(date);
        if (drawn) {
            waits = [CATransaction respondsToSelector:@selector(addCommitHandler:forPhase:)] &&
                [CATransaction addCommitHandler:^{ dispatch_async(dispatch_get_main_queue(), answer); } forPhase:5]; // after the commit
            if (waits) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), answer);
        }
        [CATransaction commit];
        if (drawn && !waits) [CATransaction flush];
    }
    void (^now)(void) = waits ? ^{} : answer;
    %orig(specifier, now);
}

%end

static _UIAnimatingLabel *DateLyricsSearchAnimatingLabel(UIView *view, Class labelClass) {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:labelClass]) {
            return (_UIAnimatingLabel *)subview;
        }
        _UIAnimatingLabel *nestedLabel = DateLyricsSearchAnimatingLabel(subview, labelClass);
        if (nestedLabel) return nestedLabel;
    }
    return nil;
}

// cache weakly on the host view; verify ancestry before reusing the label.
static _UIAnimatingLabel *DateLyricsFindAnimatingLabel(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return nil;
    Class labelClass = NSClassFromString(@"_UIAnimatingLabel");
    if (!labelClass) return nil;

    DateLyricsWeakBox *box = objc_getAssociatedObject(view, kDateLyricsCachedLabelKey);
    _UIAnimatingLabel *cached = box.object;
    // only trust the cache while the label is still installed under this view.
    if ([cached isKindOfClass:labelClass] && [cached isDescendantOfView:view]) {
        objc_setAssociatedObject(cached, kDateLyricsIsDateLabelKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return cached;
    }
    if (box) box.object = nil;

    _UIAnimatingLabel *label = DateLyricsSearchAnimatingLabel(view, labelClass);
    if (label) {
        // let text hooks identify date labels without walking the view hierarchy.
        objc_setAssociatedObject(label, kDateLyricsIsDateLabelKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!box) {
            box = [DateLyricsWeakBox new];
            objc_setAssociatedObject(view, kDateLyricsCachedLabelKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        box.object = label;
    }
    return label;
}

static NSSet<_UIAnimatingLabel *> *DateLyricsAttachedDateLabels(void) {
    NSMutableSet *labels = [NSMutableSet set];
    for (UIView *view in gDateLyricsDateViews) {
        _UIAnimatingLabel *label = DateLyricsFindAnimatingLabel(view);
        if (label) [labels addObject:label];
    }
    for (UIView *view in gDateLyricsWidgetSlots) {
        _UIAnimatingLabel *label = DateLyricsFindAnimatingLabel(view);
        if (label) [labels addObject:label];
    }
    return labels;
}

static BOOL DateLyricsAODNative(void) {
    return gDateLyricsAODServed && gDateLyricsAlwaysOnDisplay && DateLyricsMonotonicTime() >= gDateLyricsAODHandoffEnd;
}

// where the song is at any moment, now or later. it follows the same rules as the live clock,
// see datelyricsreleaseclocklead, but changes nothing.
static double DateLyricsElapsedAt(NSTimeInterval at) {
    NSDictionary *anchor = gDateLyricsLocalAnchor;
    double rate = MAX(0.0, [anchor[@"rate"] doubleValue]);
    double back = MIN([anchor[@"slip"] doubleValue], MAX(0.0, at - [anchor[@"slipAt"] doubleValue]) * rate * 0.05);
    return MAX(0.0, [anchor[@"elapsed"] doubleValue] + MAX(0.0, at - [anchor[@"atHostTime"] doubleValue]) * rate - back);
}

// the other way round: when the song gets to that point.
static NSTimeInterval DateLyricsTimeOfElapsed(double elapsed) {
    double rate = [gDateLyricsLocalAnchor[@"rate"] doubleValue];
    NSTimeInterval at = [gDateLyricsLocalAnchor[@"atHostTime"] doubleValue] + (elapsed - [gDateLyricsLocalAnchor[@"elapsed"] doubleValue]) / rate;
    if (at <= [gDateLyricsLocalAnchor[@"slipAt"] doubleValue]) return at;
    for (int i = 0; i < 4; i++) at += (elapsed - DateLyricsElapsedAt(at)) / rate;
    return at;
}

static BOOL DateLyricsAODHasLyrics(void) {
    return gDateLyricsEnabled && gDateLyricsAODEnabled && gDateLyricsLocalAnchor && gDateLyricsCurrentScore.lines.count &&
        gDateLyricsCurrentScore.trackId == [gDateLyricsLocalAnchor[@"trackId"] integerValue];
}

static _UIAnimatingLabel *DateLyricsAODLabel(void) {
    _UIAnimatingLabel *label = nil;
    for (_UIAnimatingLabel *candidate in DateLyricsAttachedDateLabels()) if (candidate.window && (!label || !candidate.hidden)) label = candidate;
    return label;
}

// the fewest pieces that fit, about equally wide. each break is measured only once, because a
// song can have a hundred long lines and ios asks for all of them while the display dims.
static NSArray<NSValue *> *DateLyricsEvenSegments(NSString *text, UIFont *font, double full, double width) {
    NSArray<NSNumber *> *breaks = DateLyricsLineBreaks(text);
    NSUInteger count = breaks.count;
    if (count < 2) return nil;
    double *edges = (double *)calloc(count + 1, sizeof(double));
    for (NSUInteger i = 0; i < count; i++)
        edges[i + 1] = i + 1 == count ? full : MAX(edges[i], DateLyricsMeasuredLineWidth([text substringToIndex:breaks[i].unsignedIntegerValue], font));
    NSMutableArray<NSValue *> *ranges = nil;
    NSUInteger least = (NSUInteger)ceil(full / width);
    for (NSUInteger most = least; !ranges && most <= least + 2; most++) {
        // the narrowest limit that still gives this many pieces makes them about equal.
        for (double limit = MAX(full / most, width * 0.4); !ranges && limit <= width; limit += width * 0.02) {
            NSMutableArray<NSValue *> *found = [NSMutableArray array];
            NSUInteger first = 0;
            while (first < count && found.count < most) {
                NSUInteger last = first;
                while (last < count && edges[last + 1] - edges[first] <= limit) last++;
                if (last == first) break; // one word is wider than this
                NSUInteger from = first ? breaks[first - 1].unsignedIntegerValue : 0, to = breaks[last - 1].unsignedIntegerValue;
                while (to > from && [NSCharacterSet.whitespaceAndNewlineCharacterSet characterIsMember:[text characterAtIndex:to - 1]]) to--;
                [found addObject:[NSValue valueWithRange:NSMakeRange(from, to - from)]];
                first = last;
            }
            if (first == count && found.count > 1) ranges = found;
        }
    }
    free(edges);
    return ranges;
}

// nothing scrolls on always-on: a long line is shown whole in smaller letters. only when those would
// be too small to read, it is shown in parts at full size. returns [{text, loc, begin}], or nil.
static NSArray<NSDictionary *> *DateLyricsAODParts(DateLyricsTimedLine *line, double end, _UIAnimatingLabel *label) {
    if (line.isBreak) {
        NSMutableArray<NSDictionary *> *dots = [NSMutableArray array];
        for (NSUInteger i = 0; i < DateLyricsBreakDots; i++)
            [dots addObject:@{@"text": DateLyricsBreakText(i + 1), @"begin": @(DateLyricsBreakDotTime(line.begin, line.end, i))}];
        return dots;
    }
    if (!label || !line.text.length) return nil;
    UIFont *font = DateLyricsConfiguredFontForLabel(label);
    CGFloat width = DateLyricsSplitAvailableWidth(label);
    NSString *key = [NSString stringWithFormat:@"%@|%.2f|%.1f|%.3f", font.fontName, font.pointSize, width, end];
    static NSMapTable<DateLyricsTimedLine *, NSDictionary *> *known;
    if (!known) known = [NSMapTable weakToStrongObjectsMapTable];
    NSDictionary *saved = [known objectForKey:line];
    if ([saved[@"key"] isEqual:key]) return saved[@"parts"];

    CGFloat full = DateLyricsMeasuredLineWidth(line.text, font);
    NSArray<NSValue *> *ranges = width > 1.0 && full * kDateLyricsAODSmallest > width ? DateLyricsEvenSegments(line.text, font, full, width) : nil;
    NSMutableArray<NSDictionary *> *parts = [NSMutableArray array];
    double length = MAX(0.0, end - line.begin);
    if (!line.words.count) length = MIN(length, MAX(4.0, line.text.length / 8.0)); // see scrollduration
    for (NSValue *value in ranges) {
        NSRange range = value.rangeValue;
        double begin = line.begin + (parts.count ? length * range.location / line.text.length : 0.0);
        if (parts.count && line.characterRangesValid && DateLyricsLineHasWordTiming(line)) {
            for (DateLyricsTimedWord *word in line.words) {
                if (NSMaxRange(word.characterRange) <= range.location) continue;
                begin = word.begin; break;
            }
        }
        [parts addObject:@{@"text": [line.text substringWithRange:range], @"loc": @(range.location), @"begin": @(begin)}];
    }
    // too quick to read in parts: small letters are better then.
    for (NSUInteger i = 0; i < parts.count; i++) {
        double next = i + 1 < parts.count ? [parts[i + 1][@"begin"] doubleValue] : end;
        if (next - [parts[i][@"begin"] doubleValue] < 0.8) { [parts removeAllObjects]; break; }
    }
    [known setObject:parts.count ? @{@"key": key, @"parts": [parts copy]} : @{@"key": key} forKey:line];
    return parts.count ? [parts copy] : nil;
}

// when the next line starts, or when this one is over if it is the last.
static double DateLyricsAODLineEnd(NSUInteger index) {
    NSArray<DateLyricsTimedLine *> *lines = gDateLyricsCurrentScore.lines;
    DateLyricsTimedLine *line = DateLyricsGetFilteredLine(lines[index]);
    for (NSUInteger i = index + 1; i < lines.count; i++) {
        DateLyricsTimedLine *next = DateLyricsGetFilteredLine(lines[i]);
        if (next && next.begin > line.begin) return next.begin;
    }
    double end = line.end;
    for (DateLyricsTimedWord *word in line.words) end = MAX(end, word.end);
    return end;
}

static BOOL DateLyricsAODPauseHidden(NSTimeInterval now) {
    return [gDateLyricsLocalAnchor[@"rate"] doubleValue] <= 0.0 && gDateLyricsPauseHideDeadline > 0.0 &&
        now >= gDateLyricsPauseHideDeadline;
}

// the line to draw at a point in the song. below zero means no lyric, so the date shows.
static NSDictionary *DateLyricsAODPayload(double elapsed) {
    if (elapsed < 0.0 || !DateLyricsAODHasLyrics()) return nil;
    elapsed += 0.01; // so that a line's own picture never rounds to the line before
    NSInteger cursor = -1;
    NSDictionary *payload = DateLyricsResolvePayload(gDateLyricsCurrentScore, elapsed, &cursor, NULL, NULL, YES);
    payload = DateLyricsWithSmallLine(gDateLyricsCurrentScore, payload, elapsed, elapsed, NULL);
    if (!payload || cursor < 0) return payload;
    NSArray<NSDictionary *> *parts = DateLyricsAODParts(DateLyricsGetFilteredLine(gDateLyricsCurrentScore.lines[cursor]), DateLyricsAODLineEnd(cursor), DateLyricsAODLabel());
    if (!parts) return payload;
    NSMutableDictionary *partPayload = [payload mutableCopy];
    for (NSDictionary *part in parts) if (!partPayload[@"part"] || [part[@"begin"] doubleValue] <= elapsed) {
        partPayload[@"text"] = part[@"text"];
        partPayload[@"part"] = part[@"begin"];
        if (part[@"loc"]) partPayload[@"partLoc"] = part[@"loc"];
    }
    return [partPayload copy];
}

// every point in the song after one and up to another at which the line changes, in order.
static NSArray<NSNumber *> *DateLyricsAODLineChanges(double after, double upTo) {
    NSMutableArray<NSNumber *> *changes = [NSMutableArray array];
    void (^add)(double) = ^(double elapsed) {
        if (elapsed <= after || elapsed > upTo) return;
        // nobody can read a line that is gone right away. the later one wins.
        if (changes.count && elapsed - changes.lastObject.doubleValue < 0.3) [changes removeLastObject];
        [changes addObject:@(elapsed)];
    };
    _UIAnimatingLabel *label = DateLyricsAODLabel();
    // without its ad-lib a line can start after the one that follows it.
    NSMutableArray<NSNumber *> *order = [NSMutableArray array];
    NSArray<DateLyricsTimedLine *> *lines = gDateLyricsCurrentScore.lines;
    for (NSUInteger i = 0; i < lines.count; i++) if (DateLyricsGetFilteredLine(lines[i])) [order addObject:@(i)];
    [order sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        double x = DateLyricsGetFilteredLine(lines[a.unsignedIntegerValue]).begin, y = DateLyricsGetFilteredLine(lines[b.unsignedIntegerValue]).begin;
        return x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : NSOrderedSame;
    }];
    double shown = -1.0, end = -1.0;
    NSString *text = nil;
    BOOL dimmer = NO;
    for (NSNumber *index in order) {
        DateLyricsTimedLine *line = DateLyricsGetFilteredLine(lines[index.unsignedIntegerValue]);
        if (line.begin <= shown) continue;
        if (line.begin > upTo) return changes;
        shown = line.begin;
        end = DateLyricsAODLineEnd(index.unsignedIntegerValue);
        if (end <= after) { text = nil; continue; } // sung already
        NSArray<NSDictionary *> *parts = DateLyricsAODParts(line, end, label);
        if (!parts && (![text isEqualToString:line.text] || dimmer != line.isAdlib)) add(line.begin); // the same words again are the same picture
        for (NSDictionary *part in parts) add([part[@"begin"] doubleValue]);
        text = parts ? nil : line.text;
        dimmer = line.isAdlib;
    }
    if (end > shown && shown >= 0.0) add(end + 2.0); // the date comes back, see the resolver
    return changes;
}

// the same with the small lines, which come and go in their own time.
static NSArray<NSNumber *> *DateLyricsAODChanges(double after, double upTo) {
    NSMutableArray<NSNumber *> *changes = [DateLyricsAODLineChanges(after, upTo) mutableCopy];
    for (DateLyricsTimedLine *small in gDateLyricsCurrentScore.smallLines) for (NSNumber *time in @[@(small.begin), @(small.end)]) {
        double elapsed = time.doubleValue;
        if (elapsed <= after || elapsed > upTo) continue;
        NSUInteger at = 0;
        while (at < changes.count && changes[at].doubleValue < elapsed) at++;
        // the picture for a change this close shows it as well.
        if (at < changes.count && changes[at].doubleValue - elapsed < 0.3) continue;
        if (at && elapsed - changes[at - 1].doubleValue < 0.3) {
            // one that is made a moment too early would not.
            if (elapsed - changes[at - 1].doubleValue > 0.001) changes[at - 1] = time;
            continue;
        }
        [changes insertObject:time atIndex:at];
    }
    return changes;
}

// everything the times depend on. small corrections of the clock are not worth new pictures.
static NSDictionary *DateLyricsAODCurrentStamp(void) {
    if (!DateLyricsAODHasLyrics()) return @{};
    NSDictionary *anchor = gDateLyricsLocalAnchor;
    double rate = MAX(0.0, [anchor[@"rate"] doubleValue]);
    double elapsed = [anchor[@"elapsed"] doubleValue] - [anchor[@"slip"] doubleValue];
    double wall = NSDate.date.timeIntervalSince1970 - DateLyricsMonotonicTime();
    return @{@"track": anchor[@"trackId"] ?: @0, @"score": @(gDateLyricsScoreGeneration), @"rate": @(rate),
        @"adlibs": @(DateLyricsAdlibSetting()), @"dots": @(gDateLyricsBreakDots ? gDateLyricsBreakStyle : -1), @"hide": @(rate > 0.0 ? 0.0 : gDateLyricsPauseHideDeadline),
        @"start": @(rate > 0.0 ? wall + [anchor[@"atHostTime"] doubleValue] - elapsed / rate : elapsed)};
}

static BOOL DateLyricsAODStampStillGood(void) {
    NSDictionary *now = DateLyricsAODCurrentStamp(), *old = gDateLyricsAODStamp;
    if (now.count != old.count) return NO;
    for (NSString *key in now) {
        if ([key isEqualToString:@"start"] ? fabs([now[key] doubleValue] - [old[key] doubleValue]) > 0.15 : ![now[key] isEqual:old[key]]) return NO;
    }
    return YES;
}

static void DateLyricsAskForNewAODPictures(NSString *reason) {
    if (![gDateLyricsBacklightEnvironment respondsToSelector:@selector(invalidateContentForReason:)]) return;
    [gDateLyricsBacklightEnvironment invalidateContentForReason:[@"DateLyrics " stringByAppendingString:reason]];
}

// after a skip, a seek, a pause or late lyrics the prepared pictures are wrong. this is the only
// thing that starts them over, once for everything that happens within a moment.
static void DateLyricsCheckAODTimes(void) {
    static BOOL waiting;
    if (waiting || !DateLyricsAODNative()) return;
    waiting = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC / 10), dispatch_get_main_queue(), ^{
        waiting = NO;
        if (DateLyricsAODNative() && !DateLyricsAODStampStillGood()) DateLyricsAskForNewAODPictures(@"song or position changed");
    });
}

// the time of the song. a line that came in early just before the phone was locked is not taken back.
static double DateLyricsAODNow(void) {
    double elapsed = DateLyricsElapsedAt(DateLyricsMonotonicTime());
    BOOL early = gDateLyricsEarlyLinePayload && gDateLyricsEarlyLineTrackId == [gDateLyricsLocalAnchor[@"trackId"] integerValue];
    return early ? MAX(elapsed, gDateLyricsEarlyLineBegin) : elapsed;
}

// ios asks when our picture changes during a stretch of time, usually the next ten minutes. it
// starts over after new pictures were asked for, and otherwise only wants what comes after.
// the clock and the player have dates of their own, which this leaves alone.
static NSArray *DateLyricsAODDates(NSDateInterval *interval, BOOL startOver) {
    NSTimeInterval now = DateLyricsMonotonicTime();
    NSDate *wall = NSDate.date;
    if (startOver) {
        gDateLyricsAODTable = [NSMutableArray array];
        gDateLyricsAODStamp = DateLyricsAODCurrentStamp();
    }
    NSUInteger known = gDateLyricsAODTable.count;
    void (^add)(NSDate *, double) = ^(NSDate *date, double elapsed) {
        // in order, and never before the stretch that was asked for.
        NSDate *earliest = known ? interval.startDate : [gDateLyricsAODTable.lastObject[@"date"] dateByAddingTimeInterval:0.05];
        if (earliest && [date compare:earliest] == NSOrderedAscending) date = earliest;
        [gDateLyricsAODTable addObject:@{@"date": date, @"elapsed": @(elapsed)}];
    };
    BOOL lyrics = DateLyricsAODHasLyrics();
    if (!known) add([wall earlierDate:interval.startDate], lyrics && !DateLyricsAODPauseHidden(now) ? DateLyricsAODNow() : -1.0);
    double last = [gDateLyricsAODTable.lastObject[@"elapsed"] doubleValue];
    if (lyrics && last >= 0.0) {
        NSTimeInterval end = now + [interval.endDate timeIntervalSinceDate:wall];
        if ([gDateLyricsLocalAnchor[@"rate"] doubleValue] > 0.0) {
            for (NSNumber *change in DateLyricsAODChanges(last, DateLyricsElapsedAt(end)))
                add([wall dateByAddingTimeInterval:DateLyricsTimeOfElapsed(change.doubleValue) - now], change.doubleValue);
        } else if (gDateLyricsPauseHideDeadline > now && gDateLyricsPauseHideDeadline <= end) {
            add([wall dateByAddingTimeInterval:gDateLyricsPauseHideDeadline - now], -1.0);
        }
    }
    gDateLyricsAODAsked = gDateLyricsAODServed = YES;
    NSMutableArray *dates = [NSMutableArray array];
    for (NSUInteger i = known; i < gDateLyricsAODTable.count; i++)
        [dates addObject:[[NSClassFromString(@"BLSAlwaysOnDateSpecifier") alloc] initWithDate:gDateLyricsAODTable[i][@"date"] fidelity:2]]; // seconds
    return dates;
}

// the fill into always-on needs the live labels. ios may redraw the screen for right now while it
// runs, which is fine. only a picture prepared for later must not show a half-done fill, so then
// they are made again. never do that on a normal lock: it flashes.
static void DateLyricsBeginAODHandoff(BOOL fills) {
    gDateLyricsAODServed = gDateLyricsAODDrawnInHandoff = gDateLyricsAODRedrawSeen = NO;
    gDateLyricsAODBegan = DateLyricsMonotonicTime();
    gDateLyricsAODHandoffEnd = fills ? gDateLyricsAODBegan + gDateLyricsAODEntry + 0.07 : 0.0;
    NSTimeInterval began = gDateLyricsAODBegan;
    // ios never asked for times: nothing will redraw a gap's picture or a long line's part, so both are shown whole.
    if (!gDateLyricsAODAsked) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 81 * NSEC_PER_SEC / 10), dispatch_get_main_queue(), ^{
        if (began != gDateLyricsAODBegan || gDateLyricsAODAsked || !gDateLyricsAlwaysOnDisplay || !gDateLyricsCurrentPayload) return;
        gDateLyricsRenderGeneration++;
        DateLyricsApplyCurrentLineToAllCoverSheets();
        DateLyricsRequestAODRefresh(@"no dates asked");
    });
    if (!fills) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 95 * NSEC_PER_SEC / 100), dispatch_get_main_queue(), ^{
        if (began != gDateLyricsAODBegan || !DateLyricsAODNative()) return;
        DateLyricsScheduleTicker();
        if (gDateLyricsAODDrawnInHandoff) DateLyricsAskForNewAODPictures(@"fill finished");
    });
}

// draws the line for one prepared picture and says whether anything changed. the live line, its
// clock and its cursor stay as they are.
static BOOL DateLyricsDrawAODFrame(NSDate *date) {
    if (!gDateLyricsAODAsked || !gDateLyricsAlwaysOnDisplay || !gDateLyricsAODEnabled || !DateLyricsRenderingActive()) return NO;
    if (!gDateLyricsAODRedrawSeen && fabs(date.timeIntervalSinceNow) < 0.5) {
        gDateLyricsAODRedrawSeen = YES;
        gDateLyricsAODEntry = DateLyricsAODEntryForRedraw(DateLyricsMonotonicTime() - gDateLyricsAODBegan, gDateLyricsAODEntry);
    }
    BOOL kept = !gDateLyricsAODServed; // ios still has the dates from the last time
    gDateLyricsAODServed = YES;
    if (DateLyricsMonotonicTime() < gDateLyricsAODHandoffEnd) {
        if (date.timeIntervalSinceNow > 0.5) gDateLyricsAODDrawnInHandoff = YES;
        return NO;
    }
    BOOL good = DateLyricsAODStampStillGood();
    if (kept || !good) DateLyricsCheckAODTimes();
    // ios hands back one of the dates it was given, even for a picture where only the clock changes.
    NSDictionary *entry = gDateLyricsAODTable.firstObject;
    for (NSDictionary *next in gDateLyricsAODTable) {
        if ([next[@"date"] timeIntervalSinceDate:date] > 0.001) break;
        entry = next;
    }
    // the song just changed and new pictures are about to be asked for: show what is sung now.
    double elapsed = entry ? [entry[@"elapsed"] doubleValue] : -1.0;
    if (!good) elapsed = !DateLyricsAODHasLyrics() || DateLyricsAODPauseHidden(DateLyricsMonotonicTime()) ? -1.0 : DateLyricsAODNow();
    NSDictionary *payload = DateLyricsAODPayload(elapsed);
    if (gDateLyricsFrameActive && (payload == gDateLyricsFramePayload || [payload isEqual:gDateLyricsFramePayload])) return NO;
    gDateLyricsFrameActive = YES;
    gDateLyricsFramePayload = payload;
    gDateLyricsRenderGeneration++;
    [UIView performWithoutAnimation:^{
        DateLyricsApplyCurrentLineToAllCoverSheets();
        for (UIView *dateView in gDateLyricsDateViews) [dateView layoutIfNeeded];
    }];
    return YES;
}

// back to the line that is sung now. the labels may still show one from a picture for later.
static void DateLyricsLeaveAODFrame(BOOL visible) {
    // a quick lock and unlock: the live line never stopped.
    BOOL live = !DateLyricsAODNative();
    gDateLyricsAODServed = NO;
    gDateLyricsAODHandoffEnd = 0.0;
    if (live && !gDateLyricsFrameActive) return;
    NSTimeInterval now = DateLyricsMonotonicTime();
    BOOL hidden = !DateLyricsAODHasLyrics() || DateLyricsAODPauseHidden(now);
    NSInteger cursor = -1;
    double elapsed = DateLyricsAODNow();
    gDateLyricsCurrentPayload = hidden ? nil : DateLyricsWithSmallLine(gDateLyricsCurrentScore,
        DateLyricsResolvePayload(gDateLyricsCurrentScore, elapsed, &cursor, NULL, NULL, YES), elapsed, elapsed, NULL);
    // the way back starts from what is on the glass right now. the display mode drops this picture after.
    gDateLyricsFrameActive = visible;
    gDateLyricsFramePayload = visible && !hidden ? DateLyricsAODPayload(DateLyricsAODNow()) : nil;
    gDateLyricsRenderGeneration++;
    if (visible) [UIView performWithoutAnimation:^{ DateLyricsApplyCurrentLineToAllCoverSheets(); }];
}

static UIView *DateLyricsFindWidgetHostView(UIView *view) {
    if (![view isKindOfClass:UIView.class]) return nil;

    DateLyricsWeakBox *box = objc_getAssociatedObject(view, kDateLyricsCachedWidgetHostKey);
    UIView *cached = box.object;
    if ([cached isKindOfClass:UIView.class] && (cached == view || [cached isDescendantOfView:view])) {
        return cached;
    }

    UIView *host = nil;
    if ([NSStringFromClass(view.class) isEqualToString:@"CHUISWidgetHostViewControllerView"]) {
        host = view;
    } else {
        for (UIView *subview in view.subviews) {
            host = DateLyricsFindWidgetHostView(subview);
            if (host) break;
        }
    }

    if (host) {
        if (!box) {
            box = [DateLyricsWeakBox new];
            objc_setAssociatedObject(view, kDateLyricsCachedWidgetHostKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        box.object = host;
    } else {
        objc_setAssociatedObject(view, kDateLyricsCachedWidgetHostKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }
    return host;
}

static CSProminentSubtitleDateView *DateLyricsFindSiblingDateView(UIView *view) {
    DateLyricsWeakBox *cachedBox = objc_getAssociatedObject(view, "DateLyricsCachedSiblingDateView");
    if (cachedBox && [cachedBox.object isKindOfClass:NSClassFromString(@"CSProminentSubtitleDateView")]) {
        return (CSProminentSubtitleDateView *)cachedBox.object;
    }

    UIView *containerView = view.superview;
    if (![containerView isKindOfClass:UIView.class]) return nil;

    Class dateClass = NSClassFromString(@"CSProminentSubtitleDateView");
    for (UIView *subview in containerView.subviews) {
        if ([subview isKindOfClass:dateClass]) {
            DateLyricsWeakBox *box = [DateLyricsWeakBox new];
            box.object = subview;
            objc_setAssociatedObject(view, "DateLyricsCachedSiblingDateView", box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return (CSProminentSubtitleDateView *)subview;
        }
    }

    objc_setAssociatedObject(view, "DateLyricsCachedSiblingDateView", nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return nil;
}

static CSProminentSubtitleDateView *DateLyricsFindAncestorDateView(UIView *view) {
    Class dateClass = NSClassFromString(@"CSProminentSubtitleDateView");
    UIView *currentView = view;
    while ([currentView isKindOfClass:UIView.class]) {
        if ([currentView isKindOfClass:dateClass]) {
            return (CSProminentSubtitleDateView *)currentView;
        }
        currentView = currentView.superview;
    }
    return nil;
}

static BOOL DateLyricsWidgetSlotMatchesDateSlot(UIView *widgetSlot, UIView *dateView) {
    if (![widgetSlot isKindOfClass:UIView.class] || ![dateView isKindOfClass:UIView.class]) return NO;

    CGRect slotFrame = widgetSlot.frame;
    if (CGRectIsEmpty(slotFrame)) {
        return NO;
    }

    CGRect dateFrame = dateView.frame;
    if (CGRectIntersectsRect(slotFrame, dateFrame)) {
        return YES;
    }

    return CGRectGetMaxY(slotFrame) >= CGRectGetMinY(dateFrame) - 4.0 &&
           CGRectGetMinY(slotFrame) <= CGRectGetMaxY(dateFrame) + 4.0;
}

static UIView *DateLyricsFindMatchingWidgetSlotForDateView(UIView *dateView) {
    UIView *containerView = dateView.superview;
    if (![containerView isKindOfClass:UIView.class] || ![dateView isKindOfClass:UIView.class]) return nil;

    Class emptyElementClass = NSClassFromString(@"CSProminentEmptyElementView");
    for (UIView *subview in containerView.subviews) {
        if (![subview isKindOfClass:emptyElementClass]) continue;
        if (!DateLyricsFindWidgetHostView(subview)) continue;
        if (!DateLyricsWidgetSlotMatchesDateSlot(subview, dateView)) continue;
        return subview;
    }
    return nil;
}

static void DateLyricsSetWidgetDateSlotHidden(UIView *containerView, UIView *dateView, BOOL hidden) {
    if (![containerView isKindOfClass:UIView.class] || ![dateView isKindOfClass:UIView.class]) return;

    Class emptyElementClass = NSClassFromString(@"CSProminentEmptyElementView");
    for (UIView *subview in containerView.subviews) {
        if (![subview isKindOfClass:emptyElementClass]) continue;
        if (!DateLyricsFindWidgetHostView(subview)) continue;
        BOOL matchesDateSlot = DateLyricsWidgetSlotMatchesDateSlot(subview, dateView);
        if (hidden && !matchesDateSlot) continue;
        if (!hidden && !matchesDateSlot && !objc_getAssociatedObject(subview, kDateLyricsOriginalHiddenKey)) continue;

        if (hidden) {
            if (!objc_getAssociatedObject(subview, kDateLyricsOriginalHiddenKey)) {
                objc_setAssociatedObject(subview, kDateLyricsOriginalHiddenKey, @(subview.hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            if (!subview.hidden) subview.hidden = YES;
        } else {
            NSNumber *originalHidden = objc_getAssociatedObject(subview, kDateLyricsOriginalHiddenKey);
            if (originalHidden) {
                BOOL shouldHide = originalHidden.boolValue;
                if (subview.hidden != shouldHide) subview.hidden = shouldHide;
                objc_setAssociatedObject(subview, kDateLyricsOriginalHiddenKey, nil, OBJC_ASSOCIATION_ASSIGN);
            }
        }
    }
}

static BOOL DateLyricsShouldSuppressStockDate(void) {
    if (!gDateLyricsEnabled || !gDateLyricsCurrentScore || !gDateLyricsLocalAnchor) return NO;
    if ([gDateLyricsLocalAnchor[@"rate"] floatValue] <= 0.0f) return NO;
    return DateLyricsHasRenderableLyricPayload();
}

static BOOL DateLyricsHasRenderableLyricPayload(void) {
    if (!gDateLyricsEnabled) return NO;
    NSString *text = DateLyricsCurrentRenderablePayload()[@"text"];
    return [text isKindOfClass:NSString.class] && text.length > 0;
}

static void DateLyricsInvalidateLabelRenderCache(_UIAnimatingLabel *label) {
    if (![label isKindOfClass:UILabel.class]) return;
    objc_setAssociatedObject(label, kDateLyricsRenderCacheKey, nil, OBJC_ASSOCIATION_ASSIGN);
}

static BOOL DateLyricsApplyDateLabel(_UIAnimatingLabel *label) {
    if (!label) return NO;
    return [label _amlApplyCurrentLyric];
}

static BOOL DateLyricsForceApplyDateLabel(_UIAnimatingLabel *label) {
    if (!label) return NO;
    DateLyricsInvalidateLabelRenderCache(label);
    return [label _amlApplyCurrentLyric];
}


static void DateLyricsResetHybridVisibilityIfNeeded(CSProminentSubtitleDateView *dateView) {
    if (![dateView isKindOfClass:UIView.class]) return;
    if (![objc_getAssociatedObject(dateView, kDateLyricsForcedWidgetDateVisibleKey) boolValue]) return;
    if (DateLyricsFindMatchingWidgetSlotForDateView(dateView)) return;

    // the widget is gone and ios has already decided whether the date is shown. a value saved
    // under the old wallpaper would hide it again.
    objc_setAssociatedObject(dateView, kDateLyricsOriginalHiddenKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(dateView, kDateLyricsForcedWidgetDateVisibleKey, nil, OBJC_ASSOCIATION_ASSIGN);
}

static BOOL DateLyricsLabelHasResidualLyricState(_UIAnimatingLabel *label) {
    return [objc_getAssociatedObject(label, kDateLyricsLabelShowingLyricKey) boolValue] ||
        objc_getAssociatedObject(label, kDateLyricsRenderCacheKey) ||
        objc_getAssociatedObject(label, kDateLyricsOriginalFontKey) ||
        objc_getAssociatedObject(label, kDateLyricsOriginalAttributedTextKey) ||
        objc_getAssociatedObject(label, kDateLyricsOriginalTextKey) ||
        objc_getAssociatedObject(label, kDateLyricsOriginalTextColorKey) ||
        objc_getAssociatedObject(label, kDateLyricsOriginalNumberOfLinesKey) ||
        objc_getAssociatedObject(label, kDateLyricsOriginalAdjustsFontSizeKey) ||
        objc_getAssociatedObject(label, kDateLyricsOriginalLineBreakModeKey) ||
        objc_getAssociatedObject(label, kDateLyricsOriginalClipsToBoundsKey) ||
        objc_getAssociatedObject(label, kDateLyricsOutgoingSnapshotKey) ||
        objc_getAssociatedObject(label, kDateLyricsFrozenFrameKey) ||
        objc_getAssociatedObject(label, kDateLyricsAnimatingTransitionKey) ||
        objc_getAssociatedObject(label, kDateLyricsProgressSlotPoolKey) ||
        objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey) ||
        objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey) ||
        objc_getAssociatedObject(label, kDateLyricsMarqueeTrackKey) ||
        objc_getAssociatedObject(label, kDateLyricsMarqueeActiveKey);
}

static void DateLyricsRestoreSystemDateLabel(_UIAnimatingLabel *label) {
    if (![label isKindOfClass:UILabel.class]) return;
    if (!DateLyricsLabelHasResidualLyricState(label)) return;
    UIView *leavingLine = nil;
    if ([objc_getAssociatedObject(label, kDateLyricsLabelShowingLyricKey) boolValue] && !objc_getAssociatedObject(label, kDateLyricsDisplayMorphKey) &&
        !objc_getAssociatedObject(label, kDateLyricsFrozenFrameKey) && DateLyricsFindAncestorDateView(label) && DateLyricsPlaceIsWatched(label)) {
        UIView *track = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
        leavingLine = track ? DateLyricsDetachMarquee(label) : DateLyricsBuildOutgoingFillReplica(label) ?: DateLyricsCopyOfPlace(label, label);
    }
    DateLyricsCancelDisplayMorph(label);
    DateLyricsRemoveProgressOverlay(label);
    DateLyricsRemoveBreakPicture(label);
    if (leavingLine && [objc_getAssociatedObject(DateLyricsFindAncestorDateView(label), kDateLyricsForcedWidgetDateVisibleKey) boolValue])
        leavingLine = DateLyricsSmallLineLeavesWith(label, leavingLine);
    DateLyricsRemoveSmallLine(label, DateLyricsSmallLineMoves(label));
    UIView *outgoingSnapshot = objc_getAssociatedObject(label, kDateLyricsOutgoingSnapshotKey);
    [outgoingSnapshot removeFromSuperview];
    objc_setAssociatedObject(label, kDateLyricsOutgoingSnapshotKey, nil, OBJC_ASSOCIATION_ASSIGN);
    DateLyricsStopMarquee(label);
    CSProminentSubtitleDateView *dateView = DateLyricsFindAncestorDateView(label);
    objc_setAssociatedObject(label, kDateLyricsLabelShowingLyricKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, kDateLyricsLastRenderedAttrTextKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, kDateLyricsLastRenderedTextKey, nil, OBJC_ASSOCIATION_ASSIGN);
    DateLyricsInvalidateLabelRenderCache(label);
    objc_setAssociatedObject(label, @selector(_amlApplyCurrentLyric), nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, @selector(previousLineId), nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, kDateLyricsAnimatingTransitionKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, kDateLyricsSplitPlanKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, kDateLyricsFrozenFrameKey, nil, OBJC_ASSOCIATION_ASSIGN);
    // bumping the generation invalidates any in-flight completion block, so it
    // cannot resurrect a lyric on top of the stock date after we restore.
    NSUInteger generation = [objc_getAssociatedObject(label, kDateLyricsTransitionGenerationKey) unsignedIntegerValue] + 1;
    objc_setAssociatedObject(label, kDateLyricsTransitionGenerationKey, @(generation), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [label.layer removeAllAnimations];
    label.alpha = 1.0;
    label.transform = CGAffineTransformIdentity;

    NSNumber *origClips = objc_getAssociatedObject(label, kDateLyricsOriginalClipsToBoundsKey);
    if (origClips) {
        label.clipsToBounds = origClips.boolValue;
        objc_setAssociatedObject(label, kDateLyricsOriginalClipsToBoundsKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }

    UIFont *origFont = objc_getAssociatedObject(label, kDateLyricsOriginalFontKey);
    if (origFont) {
        label.font = origFont;
        objc_setAssociatedObject(label, kDateLyricsOriginalFontKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }

    UIColor *origColor = objc_getAssociatedObject(label, kDateLyricsOriginalTextColorKey);
    if (origColor) {
        label.textColor = origColor;
        objc_setAssociatedObject(label, kDateLyricsOriginalTextColorKey, nil, OBJC_ASSOCIATION_ASSIGN);
        objc_setAssociatedObject(label, kDateLyricsAdlibLineKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }

    id origNumLines = objc_getAssociatedObject(label, kDateLyricsOriginalNumberOfLinesKey);
    if (origNumLines) {
        label.numberOfLines = [origNumLines integerValue];
        objc_setAssociatedObject(label, kDateLyricsOriginalNumberOfLinesKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }

    id origAdjusts = objc_getAssociatedObject(label, kDateLyricsOriginalAdjustsFontSizeKey);
    if (origAdjusts) {
        label.adjustsFontSizeToFitWidth = [origAdjusts boolValue];
        objc_setAssociatedObject(label, kDateLyricsOriginalAdjustsFontSizeKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }
    NSNumber *origScale = objc_getAssociatedObject(label, kDateLyricsOriginalMinimumScaleKey);
    if (origScale) {
        label.minimumScaleFactor = origScale.doubleValue;
        objc_setAssociatedObject(label, kDateLyricsOriginalMinimumScaleKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }

    id origLineBreak = objc_getAssociatedObject(label, kDateLyricsOriginalLineBreakModeKey);
    if (origLineBreak) {
        label.lineBreakMode = (NSLineBreakMode)[origLineBreak integerValue];
        objc_setAssociatedObject(label, kDateLyricsOriginalLineBreakModeKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }

    if (!dateView) {
        objc_setAssociatedObject(label, kDateLyricsLabelShowingLyricKey, nil, OBJC_ASSOCIATION_ASSIGN);
        NSAttributedString *detachedAttr = objc_getAssociatedObject(label, kDateLyricsOriginalAttributedTextKey);
        NSString *detachedText = objc_getAssociatedObject(label, kDateLyricsOriginalTextKey);
        if (detachedAttr) label.attributedText = detachedAttr;
        else if (detachedText) label.text = detachedText;
        objc_setAssociatedObject(label, kDateLyricsOriginalAttributedTextKey, nil, OBJC_ASSOCIATION_ASSIGN);
        objc_setAssociatedObject(label, kDateLyricsOriginalTextKey, nil, OBJC_ASSOCIATION_ASSIGN);
        objc_setAssociatedObject(label, kDateLyricsIsDateLabelKey, nil, OBJC_ASSOCIATION_ASSIGN);
        return;
    }

    label.hidden = NO;
    // the saved date is a formatting backup for detached labels, not the
    // current system date. avoid feeding old/nil/current strings through the
    // native animating label during the same restore.
    objc_setAssociatedObject(label, kDateLyricsOriginalAttributedTextKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(label, kDateLyricsOriginalTextKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(dateView, kDateLyricsRestoringStockDateKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [UIView performWithoutAnimation:^{
        if ([dateView respondsToSelector:@selector(_updateLabel)]) [dateView performSelector:@selector(_updateLabel)];
        [label setNeedsLayout]; [dateView setNeedsLayout]; [dateView layoutIfNeeded];
    }];
    [label.layer removeAllAnimations];
    objc_setAssociatedObject(dateView, kDateLyricsRestoringStockDateKey, nil, OBJC_ASSOCIATION_ASSIGN);
    // a widget may be about to take the place back. it is the one to come in then.
    if (leavingLine && [objc_getAssociatedObject(dateView, kDateLyricsForcedWidgetDateVisibleKey) boolValue]) {
        [objc_getAssociatedObject(dateView, kDateLyricsLeavingDateKey) removeFromSuperview];
        leavingLine.hidden = YES; // until the widget is there
        objc_setAssociatedObject(dateView, kDateLyricsLeavingDateKey, leavingLine, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else DateLyricsBringBack(label, label, leavingLine);

}

// gives the place back to a widget that made room for the lyric.
static void DateLyricsRestoreWidgetSlot(UIView *widgetSlot, CSProminentSubtitleDateView *dateView) {
    if (![objc_getAssociatedObject(dateView, kDateLyricsForcedWidgetDateVisibleKey) boolValue]) return;
    // after a switch to a lock screen with the normal date, a widget elsewhere must not hide it.
    if (!objc_getAssociatedObject(widgetSlot, kDateLyricsOriginalHiddenKey) && !DateLyricsWidgetSlotMatchesDateSlot(widgetSlot, dateView)) return;
    NSNumber *originalHidden = objc_getAssociatedObject(dateView, kDateLyricsOriginalHiddenKey);
    if (originalHidden) {
        dateView.hidden = originalHidden.boolValue;
        objc_setAssociatedObject(dateView, kDateLyricsOriginalHiddenKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }
    DateLyricsSetWidgetDateSlotHidden(widgetSlot.superview, dateView, NO);
    objc_setAssociatedObject(dateView, kDateLyricsForcedWidgetDateVisibleKey, nil, OBJC_ASSOCIATION_ASSIGN);
    UIView *leavingLine = objc_getAssociatedObject(dateView, kDateLyricsLeavingDateKey);
    objc_setAssociatedObject(dateView, kDateLyricsLeavingDateKey, nil, OBJC_ASSOCIATION_ASSIGN);
    if (leavingLine && !widgetSlot.hidden && widgetSlot.window) {
        leavingLine.hidden = NO;
        leavingLine.frame = [widgetSlot.superview convertRect:leavingLine.frame fromView:dateView];
        DateLyricsBringBack(widgetSlot, DateLyricsFindAnimatingLabel(dateView), leavingLine);
    } else [leavingLine removeFromSuperview];
}

static void DateLyricsUpdateWidgetDateView(UIView *widgetSlot) {
    if (!DateLyricsRenderingActive()) return;
    if (![widgetSlot isKindOfClass:UIView.class]) return;
    if (!DateLyricsFindWidgetHostView(widgetSlot)) return;

    CSProminentSubtitleDateView *dateView = DateLyricsFindSiblingDateView(widgetSlot);
    if (!dateView) return;

    NSDictionary *payload = DateLyricsCurrentRenderablePayload();
    BOOL hasLyric = [payload[@"text"] isKindOfClass:NSString.class];

    if (!gDateLyricsEnabled) hasLyric = NO;

    if (!hasLyric) {
        DateLyricsRestoreWidgetSlot(widgetSlot, dateView);
        return;
    }
    // the widget row under the clock does not share the date's place and never has to make room.
    if (!DateLyricsWidgetSlotMatchesDateSlot(widgetSlot, dateView)) return;

    BOOL wasForced = [objc_getAssociatedObject(dateView, kDateLyricsForcedWidgetDateVisibleKey) boolValue];
    if (wasForced && widgetSlot.hidden && !dateView.hidden) return;

    _UIAnimatingLabel *label = DateLyricsFindAnimatingLabel(dateView);
    UIView *leavingWidget = wasForced || !dateView.hidden || widgetSlot.hidden ? nil : DateLyricsCopyOfPlace(widgetSlot, label);
    if (!wasForced && !objc_getAssociatedObject(dateView, kDateLyricsOriginalHiddenKey)) {
        objc_setAssociatedObject(dateView, kDateLyricsOriginalHiddenKey, @(dateView.hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (dateView.hidden) dateView.hidden = NO;
    if (!wasForced || !widgetSlot.hidden) {
        DateLyricsSetWidgetDateSlotHidden(widgetSlot.superview, dateView, YES);
    }
    objc_setAssociatedObject(dateView, kDateLyricsForcedWidgetDateVisibleKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!wasForced) {
        // a lyric that is still leaving goes on doing so.
        UIView *returning = leavingWidget ? objc_getAssociatedObject(label, kDateLyricsReturningKey) : nil;
        if (returning) objc_setAssociatedObject(label, kDateLyricsReturningKey, nil, OBJC_ASSOCIATION_ASSIGN);
        DateLyricsForceApplyDateLabel(label);
        if (returning) objc_setAssociatedObject(label, kDateLyricsReturningKey, returning, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [dateView setNeedsLayout];
        if (leavingWidget && label.superview && !objc_getAssociatedObject(label, kDateLyricsAnimatingTransitionKey)) {
            [dateView layoutIfNeeded];
            NSUInteger generation = DateLyricsBeginLabelTransition(label);
            leavingWidget.frame = [label.superview convertRect:leavingWidget.frame fromView:widgetSlot.superview];
            [label.superview insertSubview:leavingWidget belowSubview:label];
            objc_setAssociatedObject(label, kDateLyricsOutgoingSnapshotKey, leavingWidget, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            UIView *track = objc_getAssociatedObject(label, kDateLyricsMarqueeContainerKey);
            if (track) label.alpha = 0.0;
            DateLyricsFinishLabelTransitionAfterDelay(label, generation, DateLyricsRunLineChange(leavingWidget, track ?: label, label, 0.0, HUGE_VAL, NO));
        }
    }
}

static void DateLyricsSetCoverSheetVisible(BOOL visible) {
    if (gDateLyricsCoverSheetVisible == visible) return;
    if (gDateLyricsScrubbing) DateLyricsScrubRestore();
    gDateLyricsCoverSheetVisible = visible;
    gDateLyricsCoverSheetSince = DateLyricsMonotonicTime();
    ++gDateLyricsRenderGeneration;
    ++gDateLyricsDisplayModeRequestGeneration;
    // uikit may retire the interactive coversheet while native aod continues
    // displaying its cached scene. its disappearance is not a display-off event.
    DateLyricsUpdateMusic();
    if (!DateLyricsRenderingActive()) {
        DateLyricsCancelTicker();
        DateLyricsSuspendPauseHideTimer();
        DateLyricsClearEarlyLinePreview();
        for (_UIAnimatingLabel *label in DateLyricsAttachedDateLabels()) {
            DateLyricsCancelDisplayMorph(label);
            DateLyricsCancelLabelTransition(label);
            DateLyricsStopMarquee(label);
            DateLyricsRemoveProgressOverlay(label);
            DateLyricsRemoveSmallLine(label, NO);
        }
        return;
    }
    gDateLyricsLastResolvedElapsed = -1.0;
    gDateLyricsLastResolvedAnchorGeneration = NSUIntegerMax;
    DateLyricsScheduleTicker();
    DateLyricsApplyCurrentLineToAllCoverSheets();
    DateLyricsRequestNowPlayingInfo();
}

%hook CSCoverSheetViewController
- (void)viewWillAppear:(BOOL)animated {
    // resume before uikit draws even the first sliver of an interactive reveal.
    DateLyricsSetCoverSheetVisible(YES);
    %orig;
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    // a cancelled interactive dismissal also ends in didappear.
    DateLyricsSetCoverSheetVisible(YES);
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    // do not stop at willdisappear: its pixels are still visible while sliding
    // away, and an interactive gesture can be cancelled.
    DateLyricsSetCoverSheetVisible(NO);
}
%end

%hook CSProminentSubtitleDateView

- (void)didMoveToWindow {
    %orig;
    if (!self.window) {
        if (gDateLyricsDateViews) [gDateLyricsDateViews removeObject:self];
        _UIAnimatingLabel *label = DateLyricsFindAnimatingLabel(self);
        DateLyricsCancelDisplayMorph(label);
        DateLyricsCancelLabelTransition(label);
        DateLyricsStopMarquee(label);
        DateLyricsRemoveProgressOverlay(label);
        DateLyricsRemoveBreakPicture(label);
        DateLyricsRemoveSmallLine(label, NO);
        if (gDateLyricsDateViews.count == 0 && gDateLyricsWidgetSlots.count == 0) {
            DateLyricsCancelTicker();
            DateLyricsSuspendPauseHideTimer();
        }
        return;
    }
    if (gDateLyricsDateViews) [gDateLyricsDateViews addObject:self];
    objc_setAssociatedObject(self, kDateLyricsSeenSinceKey, @(DateLyricsMonotonicTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    DateLyricsResetHybridVisibilityIfNeeded(self);
    DateLyricsForceApplyDateLabel(DateLyricsFindAnimatingLabel(self));
    DateLyricsScheduleTicker();
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    %orig;
    if (!DateLyricsRenderingActive()) return;

    _UIAnimatingLabel *label = DateLyricsFindAnimatingLabel(self);
    if (!label) return;

    DateLyricsResetHybridVisibilityIfNeeded(self);

    NSDictionary *payload = DateLyricsCurrentRenderablePayload();
    NSString *lyric = payload[@"text"];
    if (lyric.length > 0 && gDateLyricsEnabled) {
        label.hidden = NO;
        // while a transition runs, hold the label at the frame captured when it
        // started. uikit will otherwise re-size the label to its new (shorter or
        // longer) text mid-animation, which is what tears the outgoing and
        // incoming lines into each other.
        NSValue *frozen = objc_getAssociatedObject(label, kDateLyricsFrozenFrameKey);
        if (frozen) {
            CGRect frozenFrame = frozen.CGRectValue;
            if (!CGRectEqualToRect(label.frame, frozenFrame)) {
                label.frame = frozenFrame;
            }
            return;
        }

        CGRect frame = label.frame;
        frame.origin.x = 0.0;
        frame.size.width = self.bounds.size.width;
        if (!CGRectEqualToRect(frame, label.frame)) {
            label.frame = frame;
        }
        [label _amlApplyCurrentLyric];
    } else {
        DateLyricsRestoreSystemDateLabel(label);
        if (!DateLyricsShouldSuppressStockDate()) {
            label.hidden = NO;
        }
    }
}

- (void)_updateLabel {
    %orig;
    if ([objc_getAssociatedObject(self, kDateLyricsRestoringStockDateKey) boolValue]) return;
    _UIAnimatingLabel *label = DateLyricsFindAnimatingLabel(self);
    if (!label) return;
    BOOL lyricActive = DateLyricsHasRenderableLyricPayload() && [objc_getAssociatedObject(label, kDateLyricsLabelShowingLyricKey) boolValue];
    if (lyricActive) {
        DateLyricsApplyDateLabel(label);
    } else {
        DateLyricsForceApplyDateLabel(label);
    }
}

- (void)setDate:(id)date {
    %orig;
    if ([objc_getAssociatedObject(self, kDateLyricsRestoringStockDateKey) boolValue]) return;
    _UIAnimatingLabel *label = DateLyricsFindAnimatingLabel(self);
    if (!label) return;
    BOOL lyricActive = DateLyricsHasRenderableLyricPayload() && [objc_getAssociatedObject(label, kDateLyricsLabelShowingLyricKey) boolValue];
    if (lyricActive) {
        DateLyricsApplyDateLabel(label);
    } else {
        DateLyricsForceApplyDateLabel(label);
    }
}

%end

%hook CSProminentEmptyElementView

- (void)didMoveToWindow {
    %orig;
    if (!self.window) {
        if (gDateLyricsWidgetSlots) [gDateLyricsWidgetSlots removeObject:self];
        return;
    }
    if (gDateLyricsWidgetSlots) [gDateLyricsWidgetSlots addObject:self];
    objc_setAssociatedObject(self, kDateLyricsSeenSinceKey, @(DateLyricsMonotonicTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    DateLyricsUpdateWidgetDateView(self);
}

- (void)layoutSubviews {
    %orig;
    if (!self.window) return;
    if (gDateLyricsWidgetSlots && ![gDateLyricsWidgetSlots containsObject:self]) [gDateLyricsWidgetSlots addObject:self];
    DateLyricsUpdateWidgetDateView(self);
}

%end

%hook _UIAnimatingLabel

- (void)layoutSubviews {
    %orig;
    DateLyricsPlaceBreakPicture(self);
}

// ios recolours the date when the wallpaper behind it changes, for example under a big album
// artwork. that paints every letter alike, also the words that are not sung yet.
- (void)setTextColor:(UIColor *)color {
    if (!color || ![objc_getAssociatedObject(self, kDateLyricsIsDateLabelKey) boolValue] ||
        ![objc_getAssociatedObject(self, kDateLyricsLabelShowingLyricKey) boolValue] ||
        [objc_getAssociatedObject(self, kDateLyricsApplyingLyricContentKey) boolValue]) {
        %orig;
        return;
    }
    NSAttributedString *letters = [self.attributedText copy];
    BOOL sameColor = [color isEqual:objc_getAssociatedObject(self, kDateLyricsOriginalTextColorKey)];
    %orig;
    objc_setAssociatedObject(self, kDateLyricsOriginalTextColorKey, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (letters.length) DateLyricsApplyLabelContent(self, letters.string, DateLyricsRecolored(letters, DateLyricsBaseTextColorForLabel(self)), NO);
    if (sameColor) return;
    // the bright part and a long line's own copy take the new colour too.
    DateLyricsRecolorDisplayMorph(self);
    objc_setAssociatedObject(self, kDateLyricsLastRenderedAttrTextKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(self, kDateLyricsLastRenderedTextKey, nil, OBJC_ASSOCIATION_ASSIGN);
    DateLyricsForceApplyDateLabel(self);
}

// these setters fire for every _uianimatinglabel in springboard, not just ours, so
// the very first thing they must do is cheaply establish that this is our label.
// the tag is applied by datelyricsfindanimatinglabel when the date view adopts it.
- (void)didMoveToWindow {
    %orig;
    if (self.window) return;
    DateLyricsCancelDisplayMorph(self);
    DateLyricsStopMarquee(self);
    UIView *outgoingSnapshot = objc_getAssociatedObject(self, kDateLyricsOutgoingSnapshotKey);
    [outgoingSnapshot removeFromSuperview];
    objc_setAssociatedObject(self, kDateLyricsOutgoingSnapshotKey, nil, OBJC_ASSOCIATION_ASSIGN);
}

- (void)didMoveToSuperview {
    %orig;
    if (![objc_getAssociatedObject(self, kDateLyricsIsDateLabelKey) boolValue]) return;

    CSProminentSubtitleDateView *dateView = DateLyricsFindAncestorDateView(self);
    if (!dateView || ![self isDescendantOfView:dateView]) {
        DateLyricsRestoreSystemDateLabel(self);
        objc_setAssociatedObject(self, kDateLyricsIsDateLabelKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }
}

- (void)setText:(NSString *)text {
    if (![objc_getAssociatedObject(self, kDateLyricsIsDateLabelKey) boolValue]) {
        %orig;
        return;
    }
    if (![objc_getAssociatedObject(self, kDateLyricsApplyingLyricContentKey) boolValue] &&
        [objc_getAssociatedObject(self, kDateLyricsLabelShowingLyricKey) boolValue] &&
        DateLyricsHasRenderableLyricPayload()) {
        return;
    }
    if (text.length > 0 && [objc_getAssociatedObject(self, kDateLyricsLabelShowingLyricKey) boolValue]) {
        NSMutableAttributedString *cleanStr = [[NSMutableAttributedString alloc] initWithString:text];
        [cleanStr addAttribute:NSStrokeWidthAttributeName value:@0 range:NSMakeRange(0, cleanStr.length)];
        self.attributedText = cleanStr;
        return;
    }
    DateLyricsInvalidateLabelRenderCache(self);
    [UIView performWithoutAnimation:^{
        %orig;
    }];
}

- (void)setAttributedText:(NSAttributedString *)attributedText {
    if (![objc_getAssociatedObject(self, kDateLyricsIsDateLabelKey) boolValue]) {
        %orig;
        return;
    }
    if (![objc_getAssociatedObject(self, kDateLyricsApplyingLyricContentKey) boolValue] &&
        [objc_getAssociatedObject(self, kDateLyricsLabelShowingLyricKey) boolValue] &&
        DateLyricsHasRenderableLyricPayload()) {
        return;
    }
    if (attributedText.length > 0 && [objc_getAssociatedObject(self, kDateLyricsLabelShowingLyricKey) boolValue]) {
        NSMutableAttributedString *cleanStr = [attributedText mutableCopy];
        [cleanStr addAttribute:NSStrokeWidthAttributeName value:@0 range:NSMakeRange(0, cleanStr.length)];
        %orig(cleanStr);
        return;
    }
    DateLyricsInvalidateLabelRenderCache(self);
    [UIView performWithoutAnimation:^{
        %orig;
    }];
}

%new
- (BOOL)_amlApplyCurrentLyric {
    BOOL layoutNeeded = [self _amlApplyMainLine];
    DateLyricsUpdateSmallLine(self);
    return layoutNeeded;
}

%new
- (BOOL)_amlApplyMainLine {
    if (!DateLyricsRenderingActive()) {
        return YES;
    }
    if (!gDateLyricsEnabled) {
        DateLyricsRestoreSystemDateLabel(self);
        return YES;
    }
    NSDictionary *sourcePayload = DateLyricsCurrentRenderablePayload();
    NSDictionary *payload = sourcePayload;
    NSString *sourceLyric = payload[@"text"];
    if (sourceLyric.length == 0) {
        DateLyricsRestoreSystemDateLabel(self);
        return YES;
    }

    // the date leaves like a line before the first one. it has to be copied before anything changes.
    BOOL wasDate = ![objc_getAssociatedObject(self, kDateLyricsLabelShowingLyricKey) boolValue];
    UIView *leavingDate = wasDate && !objc_getAssociatedObject(self, kDateLyricsFrozenFrameKey) ? DateLyricsCopyOfPlace(self, self) : nil;

    // widen the content-sized stock label before its first lyric render.
    // waiting for layoutsubviews creates a narrow frame and then a visible jump.
    // an active transition keeps its pinned geometry.
    if (!objc_getAssociatedObject(self, kDateLyricsFrozenFrameKey)) {
        CSProminentSubtitleDateView *hostDateView = DateLyricsFindAncestorDateView(self);
        if (hostDateView && self.superview == hostDateView && CGRectGetWidth(hostDateView.bounds) > 1.0) {
            CGRect widened = self.frame;
            widened.origin.x = 0.0;
            widened.size.width = CGRectGetWidth(hostDateView.bounds);
            if (!CGRectEqualToRect(widened, self.frame)) {
                self.frame = widened;
            }
        }
    }

    UIFont *configuredFont = DateLyricsConfiguredFontForLabel(self);
    BOOL isShowingLyric = [objc_getAssociatedObject(self, kDateLyricsLabelShowingLyricKey) boolValue];
    NSDictionary *renderCache = objc_getAssociatedObject(self, kDateLyricsRenderCacheKey);
    NSUInteger appliedStyleGeneration = [objc_getAssociatedObject(self, kDateLyricsAppliedStyleGenerationKey) unsignedIntegerValue];
    BOOL styleNeedsApply = appliedStyleGeneration != gDateLyricsStyleGeneration, styleChanged = styleNeedsApply;
    UIFont *cachedFont = renderCache[@"font"];
    UITraitCollection *cachedTraits = renderCache[@"traits"];
    NSString *cachedDisplayText = renderCache[@"displayText"];
    // text equality alone is not line identity: a repeated chorus line renders
    // the same string, and without an explicit lineid term the cache would hit
    // and swallow the transition into the new line.  the old pointer-identity
    // check on the payload dictionary provided this implicitly.
    id cachedLineId = renderCache[@"lineId"];
    if (cachedLineId == (id)[NSNull null]) cachedLineId = nil;
    id sourceLineId = sourcePayload[@"lineId"];
    DateLyricsDisplayMorph *displayMorph = objc_getAssociatedObject(self, kDateLyricsDisplayMorphKey);
    CFTimeInterval continuingHandoffDeadline = 0;
    if (displayMorph && (![displayMorph.lineID isEqual:sourceLineId] ||
        (displayMorph.deadline > 0 && displayMorph.trackID != [gDateLyricsLocalAnchor[@"trackId"] integerValue]))) {
        if (DateLyricsDisplayMorphCanContinue(displayMorph)) continuingHandoffDeadline = displayMorph.deadline;
        DateLyricsCancelDisplayMorph(self);
        displayMorph = nil;
    }
    BOOL lineMatchesCache = (!cachedLineId && !sourceLineId) || [cachedLineId isEqual:sourceLineId];
    NSString *currentLabelText = self.attributedText.string ?: self.text ?: @"";
    BOOL labelMatchesCache = [cachedDisplayText isKindOfClass:NSString.class] && [currentLabelText isEqualToString:cachedDisplayText];
    BOOL sizingChanged = renderCache &&
        ([renderCache[@"splitLongLines"] boolValue] != gDateLyricsSplitLongLines ||
         [renderCache[@"showAdlibs"] boolValue] != gDateLyricsShowAdlibs ||
         [renderCache[@"marqueeEnabled"] boolValue] != DateLyricsMarqueeAvailableForLabel(self));
    BOOL cachedMarqueeNeeded = [renderCache[@"marqueeNeeded"] boolValue];
    id skippedLineId = objc_getAssociatedObject(self, kDateLyricsMarqueeSkippedLineIdKey);
    BOOL marqueeSkippedThisLine = skippedLineId && [skippedLineId isEqual:sourcePayload[@"lineId"]];
    BOOL marqueeReady = !cachedMarqueeNeeded || marqueeSkippedThisLine ||
        [objc_getAssociatedObject(self, kDateLyricsMarqueeActiveKey) boolValue];
    BOOL cacheMatches = isShowingLyric &&
        [renderCache[@"generation"] unsignedIntegerValue] == gDateLyricsRenderGeneration &&
        [renderCache[@"styleGeneration"] unsignedIntegerValue] == appliedStyleGeneration &&
        fabs([renderCache[@"width"] doubleValue] - CGRectGetWidth(self.bounds)) < 0.5 &&
        !styleNeedsApply && !sizingChanged && [cachedFont isEqual:configuredFont] &&
        [cachedTraits isEqual:self.traitCollection] && labelMatchesCache && lineMatchesCache && marqueeReady;

    if (cacheMatches) {
        return NO;
    }
    BOOL layoutNeeded = NO;

    objc_setAssociatedObject(self, kDateLyricsAdlibLineKey, payload[@"adlib"], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (payload && !gDateLyricsShowAdlibs && !gDateLyricsAdlibLines && ![payload[@"wordTimed"] boolValue]) {
        NSString *rawText = payload[@"text"];
        NSString *strippedText = DateLyricsStripParentheses(rawText) ?: @"";
        if (![strippedText isEqualToString:rawText]) {
            NSMutableDictionary *mutablePayload = [payload mutableCopy];
            mutablePayload[@"text"] = strippedText;

            NSUInteger strippedLen = strippedText.length;
            NSNumber *locNum = mutablePayload[@"loc"];
            NSNumber *lenNum = mutablePayload[@"len"];
            if (locNum && lenNum) {
                NSUInteger loc = locNum.unsignedIntegerValue;
                NSUInteger len = lenNum.unsignedIntegerValue;
                if (loc == NSNotFound || loc + len > strippedLen) {
                    [mutablePayload removeObjectForKey:@"loc"];
                    [mutablePayload removeObjectForKey:@"len"];
                }
            }

            NSNumber *bgLocNum = mutablePayload[@"bgLoc"];
            NSNumber *bgLenNum = mutablePayload[@"bgLen"];
            if (bgLocNum && bgLenNum) {
                NSUInteger bgLoc = bgLocNum.unsignedIntegerValue;
                NSUInteger bgLen = bgLenNum.unsignedIntegerValue;
                if (bgLoc == NSNotFound || bgLoc + bgLen > strippedLen) {
                    [mutablePayload removeObjectForKey:@"bgLoc"];
                    [mutablePayload removeObjectForKey:@"bgLen"];
                }
            }
            payload = [mutablePayload copy];
        }
    }
    if (gDateLyricsForceLowercase) payload = DateLyricsPayloadByApplyingLowercaseSafely(payload);
    NSDictionary *renderPayload = DateLyricsSplitPayloadForLabel(payload, self, configuredFont) ?: payload;
    NSString *lyric = renderPayload[@"text"];

    // a later split segment is a new visible lyric. retire the old handoff
    // before its frozen glyphs can overlap that segment's normal transition.
    if (displayMorph && gDateLyricsSplitLongLines && !gDateLyricsAlwaysOnDisplay &&
        !gDateLyricsDisplayWakeInProgress && ![displayMorph.shown ?: displayMorph.text isEqualToString:lyric]) {
        if (DateLyricsDisplayMorphCanContinue(displayMorph)) continuingHandoffDeadline = displayMorph.deadline;
        DateLyricsCancelDisplayMorph(self);
        displayMorph = nil;
    }

    if (lyric.length == 0) {
        DateLyricsRestoreSystemDateLabel(self);
        return YES;
    }

    NSString *displayText = lyric;
    NSString *previousDisplayText = objc_getAssociatedObject(self, @selector(_amlApplyCurrentLyric));

    NSAttributedString *attrDisplayText = nil;
    NSNumber *locNum = renderPayload[@"loc"];
    NSNumber *lenNum = renderPayload[@"len"];
        NSNumber *bgLocNum = renderPayload[@"bgLoc"];
        NSNumber *bgLenNum = renderPayload[@"bgLen"];
        NSNumber *completedLocNum = renderPayload[@"completedLoc"];
        NSNumber *completedLenNum = renderPayload[@"completedLen"];
    BOOL hasWordTiming = [renderPayload[@"wordTimed"] boolValue];
    BOOL splitApplied = [renderPayload[@"splitApplied"] boolValue];

    // marquee is only needed when the line remains wider than the available
    // container even at the user's selected minimum scale.
    CGFloat _marqueeTextWidth = 0.0;
    CGFloat _marqueeContainerWidth = 0.0;
    BOOL _textOverflows = NO;
    if (DateLyricsMarqueeAvailableForLabel(self) && !splitApplied) {
        BOOL canReuseMarqueeGeometry =
            [renderCache[@"marqueeEnabled"] boolValue] &&
            [cachedDisplayText isEqualToString:lyric] &&
            [cachedFont isEqual:configuredFont] &&
            fabs([renderCache[@"width"] doubleValue] - CGRectGetWidth(self.bounds)) < 0.5 &&
            [renderCache[@"marqueeTextWidth"] isKindOfClass:NSNumber.class] &&
            [renderCache[@"marqueeContainerWidth"] isKindOfClass:NSNumber.class];
        if (canReuseMarqueeGeometry) {
            _marqueeTextWidth = [renderCache[@"marqueeTextWidth"] doubleValue];
            _marqueeContainerWidth = [renderCache[@"marqueeContainerWidth"] doubleValue];
        } else {
            _marqueeContainerWidth = DateLyricsSplitAvailableWidth(self);
            if (_marqueeContainerWidth > 0) {
                _marqueeTextWidth = DateLyricsMeasuredLineWidth(lyric, configuredFont);
            }
        }
    }
    if (_marqueeContainerWidth > 0 && _marqueeTextWidth > 0) {
        _textOverflows = _marqueeTextWidth > _marqueeContainerWidth + 0.5f;
    }

    // progressivemode: fill animation is available for this label context.
    BOOL progressiveMode = DateLyricsProgressiveFillAvailable() && !DateLyricsTextIsRightToLeft(lyric) &&
        self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionLeftToRight;
    // progressiveactive: the overlay has something to show (drives overlay renderer).
    NSArray *progressSegmentsForEligibility = renderPayload[@"progressSegments"];
    BOOL swept = progressiveMode && renderPayload[@"sweep"] != nil;
    BOOL progressiveActive = swept || (progressiveMode && hasWordTiming &&
        [progressSegmentsForEligibility isKindOfClass:NSArray.class] &&
        progressSegmentsForEligibility.count > 0);
    BOOL isBreak = [renderPayload[@"break"] boolValue];
    if (isBreak) {
        attrDisplayText = DateLyricsClearText(lyric);
    } else if (hasWordTiming) {
        NSMutableAttributedString *mAttrStr = [[NSMutableAttributedString alloc] initWithString:lyric];

        UIColor *textColor = DateLyricsBaseTextColorForLabel(self);
        [mAttrStr addAttribute:NSStrokeWidthAttributeName value:@0 range:NSMakeRange(0, lyric.length)];

        NSUInteger loc = locNum ? locNum.unsignedIntegerValue : NSNotFound;
        NSUInteger len = lenNum ? lenNum.unsignedIntegerValue : 0;

        NSRange highlightRange = NSMakeRange(NSNotFound, 0);
        if (loc != NSNotFound && loc + len <= lyric.length) {
            highlightRange = NSMakeRange(loc, len);
        }

        NSRange backgroundHighlightRange = NSMakeRange(NSNotFound, 0);
        if (bgLocNum && bgLenNum) {
            NSUInteger bgLoc = bgLocNum.unsignedIntegerValue;
            NSUInteger bgLen = bgLenNum.unsignedIntegerValue;
            if (bgLoc != NSNotFound && bgLoc + bgLen <= lyric.length && bgLen > 0) {
                backgroundHighlightRange = NSMakeRange(bgLoc, bgLen);
            }
        }
        NSRange completedRange = NSMakeRange(NSNotFound, 0);
        if (completedLocNum && completedLenNum && completedLenNum.unsignedIntegerValue > 0 &&
            completedLocNum.unsignedIntegerValue + completedLenNum.unsignedIntegerValue <= lyric.length) {
            completedRange = NSMakeRange(completedLocNum.unsignedIntegerValue, completedLenNum.unsignedIntegerValue);
        }

        // opacity is the sole highlight style: dim upcoming syllables and retain
        // the normal colour for the spoken portion of the line.
        UIColor *dimmedColor = DateLyricsUnsungColor(textColor);
        BOOL finished = [renderPayload[@"finished"] boolValue];
        BOOL started = renderPayload[@"started"] ? [renderPayload[@"started"] boolValue] : YES;
        if (finished && !swept) {
            [mAttrStr addAttribute:NSForegroundColorAttributeName value:textColor range:NSMakeRange(0, lyric.length)];
        } else if (!started || swept) {
            [mAttrStr addAttribute:NSForegroundColorAttributeName value:dimmedColor range:NSMakeRange(0, lyric.length)];
        } else {
            [mAttrStr addAttribute:NSForegroundColorAttributeName value:dimmedColor range:NSMakeRange(0, lyric.length)];

            if (progressiveMode) {
                // progressive mode: the gradient overlay owns the active word.
                // only brighten words that have been fully sung, never the active one.
                if ([renderPayload[@"completedRanges"] isKindOfClass:NSArray.class]) {
                    for (NSDictionary *entry in renderPayload[@"completedRanges"]) {
                        NSRange completed = NSMakeRange([entry[@"loc"] unsignedIntegerValue], [entry[@"len"] unsignedIntegerValue]);
                        if (completed.length > 0 && NSMaxRange(completed) <= lyric.length) {
                            [mAttrStr addAttribute:NSForegroundColorAttributeName value:textColor range:completed];
                        }
                    }
                } else if (completedRange.location != NSNotFound && completedRange.length > 0) {
                    [mAttrStr addAttribute:NSForegroundColorAttributeName value:textColor range:completedRange];
                }
            } else {
                // right-to-left lines cannot be filled, so their words light up one by one.
                if (highlightRange.location != NSNotFound && highlightRange.length > 0) {
                    [mAttrStr addAttribute:NSForegroundColorAttributeName value:textColor range:highlightRange];
                }
                if (backgroundHighlightRange.location != NSNotFound && backgroundHighlightRange.length > 0) {
                    [mAttrStr addAttribute:NSForegroundColorAttributeName value:textColor range:backgroundHighlightRange];
                }
            }
        }
        attrDisplayText = mAttrStr;
    }

    if (!isShowingLyric) {
        if (self.font) {
            objc_setAssociatedObject(self, kDateLyricsOriginalFontKey, self.font, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (self.textColor) {
            objc_setAssociatedObject(self, kDateLyricsOriginalTextColorKey, self.textColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        objc_setAssociatedObject(self, kDateLyricsOriginalNumberOfLinesKey, @(self.numberOfLines), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(self, kDateLyricsOriginalAdjustsFontSizeKey, @(self.adjustsFontSizeToFitWidth), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(self, kDateLyricsOriginalLineBreakModeKey, @(self.lineBreakMode), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(self, kDateLyricsOriginalMinimumScaleKey, @(self.minimumScaleFactor), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(self, kDateLyricsOriginalClipsToBoundsKey, @(self.clipsToBounds), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        if (self.attributedText) {
            objc_setAssociatedObject(self, kDateLyricsOriginalAttributedTextKey, self.attributedText, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (self.text) {
            objc_setAssociatedObject(self, kDateLyricsOriginalTextKey, self.text, OBJC_ASSOCIATION_COPY_NONATOMIC);
        }
    }

    BOOL isTransitioning = [objc_getAssociatedObject(self, kDateLyricsAnimatingTransitionKey) boolValue];

    // reassigning these mid-flight dirties layout and fights the running animation,
    // so only touch them when the label is settled.
    if (!isTransitioning) {
        self.font = configuredFont;
        self.numberOfLines = 1;
        // a long line on always-on is drawn by a track of its own, see the hold below. the label is
        // only a fallback.
        self.adjustsFontSizeToFitWidth = gDateLyricsAlwaysOnDisplay;
        if (gDateLyricsAlwaysOnDisplay) self.minimumScaleFactor = kDateLyricsAODSmallest; // like the preview in settings
        // the scrolling overlay is created after an incoming transition. keep
        // the stock label clipped in the meantime so marquee mode never exposes
        // uikit's temporary trailing ellipsis.
        self.lineBreakMode = DateLyricsMarqueeAvailable()
            ? NSLineBreakByClipping
            : NSLineBreakByTruncatingTail;
        self.clipsToBounds = YES;
        objc_setAssociatedObject(self, kDateLyricsAppliedStyleGenerationKey,
                                 @(gDateLyricsStyleGeneration), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        appliedStyleGeneration = gDateLyricsStyleGeneration;
        styleNeedsApply = NO;
    }

    BOOL contentChanged = NO;
    BOOL lineChanged = ![previousDisplayText isEqualToString:displayText];

    id currentLineId = renderPayload[@"lineId"];
    id previousLineId = objc_getAssociatedObject(self, @selector(previousLineId));
    BOOL reverseDirection = NO;
    if (currentLineId && previousLineId) {
        if (![currentLineId isEqual:previousLineId]) {
            lineChanged = YES;
            reverseDirection = DateLyricsCompareLineIdentity(currentLineId, previousLineId) == NSOrderedAscending;
        }
    }

    if (attrDisplayText) {
        NSAttributedString *lastAttrText = objc_getAssociatedObject(self, kDateLyricsLastRenderedAttrTextKey);
        contentChanged = ![lastAttrText isEqualToAttributedString:attrDisplayText];
    } else {
        NSString *lastText = objc_getAssociatedObject(self, kDateLyricsLastRenderedTextKey);
        contentChanged = lastText == nil || ![lastText isEqualToString:displayText];
    }
    // a line that is sung twice looks the same but still has to change.
    contentChanged = contentChanged || lineChanged || sizingChanged || styleChanged;

    // coalesce line changes during an active transition; completion renders the
    // newest payload once. keep bookkeeping on the visible line until then,
    // so stale updates and rapid seeks cannot create overlapping transitions.

    // same-line syllable changes are safe: the outgoing line is now a static
    // sibling snapshot, while this label is the live incoming line. applying
    // its new attributed string here keeps the first syllable on timestamp.
    if (contentChanged && isTransitioning && lineChanged) {
        return YES;
    }

    objc_setAssociatedObject(self, @selector(_amlApplyCurrentLyric), displayText, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (currentLineId) {
        objc_setAssociatedObject(self, @selector(previousLineId), currentLineId, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        objc_setAssociatedObject(self, @selector(previousLineId), nil, OBJC_ASSOCIATION_ASSIGN);
    }
    objc_setAssociatedObject(self, kDateLyricsLabelShowingLyricKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    BOOL marqueeViewportReady = _marqueeContainerWidth > 0.0 &&
        fabs(CGRectGetWidth(self.bounds) - _marqueeContainerWidth) < 0.5;
    BOOL willMarquee = marqueeViewportReady && DateLyricsMarqueeAvailableForLabel(self) && !splitApplied && _textOverflows;

    if (contentChanged) {
        if (attrDisplayText) {
            objc_setAssociatedObject(self, kDateLyricsLastRenderedAttrTextKey, attrDisplayText, OBJC_ASSOCIATION_COPY_NONATOMIC);
            objc_setAssociatedObject(self, kDateLyricsLastRenderedTextKey, nil, OBJC_ASSOCIATION_ASSIGN);
        } else {
            objc_setAssociatedObject(self, kDateLyricsLastRenderedAttrTextKey, nil, OBJC_ASSOCIATION_ASSIGN);
            objc_setAssociatedObject(self, kDateLyricsLastRenderedTextKey, displayText, OBJC_ASSOCIATION_COPY_NONATOMIC);
        }

        if (lineChanged && continuingHandoffDeadline <= CACurrentMediaTime()) {
            if (leavingDate) {
                objc_setAssociatedObject(self, kDateLyricsLeavingDateKey, leavingDate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                previousDisplayText = currentLabelText;
            }
            CGFloat marqueeOverflow = willMarquee ? _marqueeTextWidth - _marqueeContainerWidth : 0.0;
            DateLyricsAnimateLabelTransition(self, previousDisplayText ?: @"", displayText, attrDisplayText, reverseDirection,
                                             willMarquee, marqueeOverflow, renderPayload, currentLineId);
            layoutNeeded = YES;
        } else {
            layoutNeeded = lineChanged || sizingChanged || styleChanged;
            DateLyricsApplyLabelContent(self, displayText, attrDisplayText, layoutNeeded);
        }
    }
    DateLyricsRefreshMarqueeContent(self);
    BOOL heldAODLine = gDateLyricsAlwaysOnDisplay && !isBreak && DateLyricsHoldAODLine(self);

    // marquee scrolling: start when text overflows and split isn't handling it;
    // restart only on a new line so syllable highlights mid-line don't stutter-restart the scroll.
    CGFloat latchedWidth = _marqueeContainerWidth > 0.0 ? _marqueeContainerWidth
                                                        : DateLyricsSplitAvailableWidth(self);
    UIView *marqueeContainer = objc_getAssociatedObject(self, kDateLyricsMarqueeContainerKey);
    BOOL marqueeViewportChanged = marqueeContainer &&
        fabs(CGRectGetWidth(marqueeContainer.bounds) - latchedWidth) >= 0.5;
    if (marqueeViewportChanged && !heldAODLine) {
        DateLyricsStopMarquee(self);
    }

    marqueeViewportReady = _marqueeContainerWidth > 0.0 &&
        fabs(CGRectGetWidth(self.bounds) - _marqueeContainerWidth) < 0.5;
    BOOL transitionRunning = [objc_getAssociatedObject(self, kDateLyricsAnimatingTransitionKey) boolValue];
    if (!transitionRunning && marqueeViewportReady &&
        DateLyricsMarqueeAvailableForLabel(self) && !splitApplied && _textOverflows) {
        id marqueeLineId = objc_getAssociatedObject(self, kDateLyricsMarqueeLineIdKey);
        BOOL alreadyMarqueeingThisLine = marqueeLineId && currentLineId && [marqueeLineId isEqual:currentLineId];
        BOOL marqueeNeedsResync = [objc_getAssociatedObject(self, kDateLyricsMarqueeAnchorGenerationKey) unsignedIntegerValue] != gDateLyricsAnchorGeneration;
        if (!alreadyMarqueeingThisLine || marqueeNeedsResync) {
            CGFloat overflow = _marqueeTextWidth - _marqueeContainerWidth;
            if (DateLyricsStartMarquee(self, overflow, renderPayload)) {
                objc_setAssociatedObject(self, kDateLyricsMarqueeLineIdKey, currentLineId, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                objc_setAssociatedObject(self, kDateLyricsMarqueeAnchorGenerationKey, @(gDateLyricsAnchorGeneration), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
    } else if (!heldAODLine && !_textOverflows && objc_getAssociatedObject(self, kDateLyricsMarqueeContainerKey)) {
        DateLyricsStopMarquee(self);
    }

    UILabel *progressTarget = objc_getAssociatedObject(self, kDateLyricsMarqueeContentLabelKey);
    if (![progressTarget isKindOfClass:UILabel.class]) progressTarget = self;
    if (isBreak) DateLyricsShowBreakPicture(self, renderPayload, configuredFont, DateLyricsBaseTextColorForLabel(self));
    else DateLyricsRemoveBreakPicture(self);
    DateLyricsUpdateProgressOverlay(self, progressTarget, renderPayload, lyric, configuredFont,
                                    DateLyricsBaseTextColorForLabel(self), progressiveActive && !isBreak);

    objc_setAssociatedObject(self, kDateLyricsRenderCacheKey, @{
        @"generation": @(gDateLyricsRenderGeneration),
        @"styleGeneration": @(appliedStyleGeneration),
        @"payload": sourcePayload,
        @"lineId": sourcePayload[@"lineId"] ?: [NSNull null],
        @"displayText": displayText,
        @"width": @(CGRectGetWidth(self.bounds)),

        @"splitLongLines": @(gDateLyricsSplitLongLines),
        @"showAdlibs": @(gDateLyricsShowAdlibs),
        @"marqueeEnabled": @(DateLyricsMarqueeAvailableForLabel(self)),
        @"marqueeNeeded": @(_textOverflows),
        @"marqueeTextWidth": @(_marqueeTextWidth),
        @"marqueeContainerWidth": @(_marqueeContainerWidth),
        @"font": configuredFont,
        @"traits": self.traitCollection ?: [NSNull null]
    }, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (continuingHandoffDeadline > CACurrentMediaTime()) DateLyricsContinueDisplayMorph(self, continuingHandoffDeadline);
    return layoutNeeded;
}

%end

%end


// looks up the current song once more, after a service setting changed or the signal came back.
// waits a moment, because dragging the services around sends one change after another.
static void DateLyricsSearchAgainSoon(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        static NSUInteger newest;
        NSUInteger generation = ++newest;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{
            if (generation != newest || !gDateLyricsEnabled) return;
            dispatch_async(gLyricsQueue, ^{
                for (NSNumber *track in [gMusixmatchPendingTaskIDs.allKeys copy]) DateLyricsCancelProviderLookup(track.integerValue);
                [gMusixmatchFailureRetryAfter removeAllObjects];
                gDateLyricsSelectedExternalTrack = 0;
                gLastHandledStoreID = 0;
                MRNowPlayingPlayerClient *client = gActivePlayerClient;
                if (!client) return;
                gDateLyricsSelectedStoreID = 0; // starts over with apple too, which then brings back the backup
                DateLyricsProcessNowPlayingClient(client);
            });
            DateLyricsRequestNowPlayingInfo(); // springboard selects its song again; does nothing in music
        });
    });
}

static void DateLyricsReloadPrefs(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    void (^reloadBlock)(void) = ^{
        BOOL wasEnabled = gDateLyricsEnabled;
        BOOL wasAODEnabled = gDateLyricsAODEnabled;
        BOOL wasMusixmatchEnabled = gDateLyricsMusixmatchEnabled;
        BOOL wasRelaxedMatching = gDateLyricsRelaxedMatching;
        CFPreferencesAppSynchronize((__bridge CFStringRef)@"com.shalamand3r.datelyrics");

        NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/jb/var/mobile/Library/Preferences/com.shalamand3r.datelyrics.plist"];
        if (!prefs) {
            prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.shalamand3r.datelyrics.plist"];
        }

        auto getPrefBool = ^BOOL(NSString *key) { return DateLyricsBoolPreference(key, prefs); };
        auto getPrefInteger = ^NSInteger(NSString *key) { return DateLyricsIntegerPreference(key, prefs); };
        auto getPrefString = ^NSString *(NSString *key) { return DateLyricsStringPreference(key, prefs); };

        gDateLyricsEnabled = getPrefBool(@"Enabled");
        gDateLyricsAODEnabled = getPrefBool(@"AODEnabled");
        gDateLyricsForceLowercase = getPrefBool(@"ForceLowercase");
        gDateLyricsUseCustomFont = getPrefBool(@"UseCustomFont");
        NSString *customFont = getPrefString(@"CustomFontName");
        gDateLyricsCustomFontName = [customFont isKindOfClass:NSString.class] ? customFont : nil;
        gDateLyricsSplitLongLines = getPrefBool(@"SplitLongLines");
        NSInteger adlibs = DateLyricsAdlibStylePreference(prefs);
        gDateLyricsShowAdlibs = adlibs == DateLyricsAdlibsInLine;
        gDateLyricsAdlibLines = adlibs == DateLyricsAdlibsSecondary;
        if (DateLyricsUpdateBreaks(gDateLyricsCurrentScore)) gDateLyricsResolverCursor = -1;

        gDateLyricsBreakDots = getPrefBool(@"BreakDots");
        gDateLyricsBreakStyle = getPrefInteger(@"BreakStyle");
        gDateLyricsRelaxedMatching = getPrefBool(@"RelaxedMatching");
        gDateLyricsMusixmatchEnabled = getPrefBool(@"MusixmatchEnabled");
        gDateLyricsLRCLIBEnabled = getPrefBool(@"LRCLIBEnabled");
        gDateLyricsMegalobizEnabled = getPrefBool(@"MegalobizEnabled");
        gDateLyricsNetEaseEnabled = getPrefBool(@"NetEaseEnabled");
        gDateLyricsQQMusicEnabled = getPrefBool(@"QQMusicEnabled");
        NSArray *savedOrder = (__bridge_transfer NSArray *)CFPreferencesCopyAppValue(
            CFSTR("LyricsProviderOrder"), CFSTR("com.shalamand3r.datelyrics"));
        gDateLyricsProviderOrder = DateLyricsSanitizedProviderOrder(savedOrder);
        static NSArray *searchSettings;
        NSArray *previousSearchSettings = searchSettings;
        searchSettings = @[gDateLyricsProviderOrder ?: @[], @(gDateLyricsLRCLIBEnabled), @(gDateLyricsMegalobizEnabled), @(gDateLyricsNetEaseEnabled),
            @(gDateLyricsQQMusicEnabled), getPrefString(@"MusixmatchUserToken") ?: @""];
        if (previousSearchSettings && ![previousSearchSettings isEqualToArray:searchSettings]) DateLyricsSearchAgainSoon();
        gDateLyricsRenderGeneration++;
        gDateLyricsStyleGeneration++;

        if (wasRelaxedMatching != gDateLyricsRelaxedMatching && gLyricsQueue) {
            dispatch_async(gLyricsQueue, ^{
                DateLyricsCancelAllProviderRequests();
                NSArray *tracks = gMusixmatchPendingTaskIDs.allKeys;
                [gMusixmatchPendingTaskIDs removeAllObjects];
                [gMusixmatchFailureRetryAfter removeAllObjects];
                gDateLyricsSelectedExternalTrack = 0;
                ++gDateLyricsMusixmatchGeneration;
                for (NSNumber *track in tracks) DateLyricsRemoveMusixmatchLoadingScore(track.integerValue);
            });
        }

        if ((!DateLyricsMusixmatchServiceEnabled() || !gDateLyricsEnabled) && gLyricsQueue) {
            // pending fallback requests are best-effort.  they cannot be
            // allowed to repopulate a score after the user turns the feature
            // off, and clearing the pending ids lets a later re-enable retry
            // the current track cleanly.
            dispatch_async(gLyricsQueue, ^{
                NSArray<NSNumber *> *pendingStoreIDs = [gMusixmatchPendingTaskIDs.allKeys copy];
                DateLyricsCancelAllProviderRequests();
                [gMusixmatchPendingTaskIDs removeAllObjects];
                gDateLyricsMusixmatchGeneration++;
                gDateLyricsSelectedExternalTrack = 0;
                for (NSNumber *storeID in pendingStoreIDs) DateLyricsRemoveMusixmatchLoadingScore(storeID.integerValue);
                [gMusixmatchFailureRetryAfter removeAllObjects];
            });
        }

        if (!DateLyricsIsSpringBoardHost() && gLyricsQueue) {
            // these stopped the running search or ignored apple's answer, so the song starts over.
            BOOL startOver = wasRelaxedMatching != gDateLyricsRelaxedMatching || (!wasMusixmatchEnabled && gDateLyricsMusixmatchEnabled) ||
                (!wasEnabled && gDateLyricsEnabled);
            dispatch_async(gLyricsQueue, ^{
                gLastHandledStoreID = 0;
                MRNowPlayingPlayerClient *client = gActivePlayerClient;
                if (!client) return;
                if (startOver) gDateLyricsSelectedStoreID = 0;
                DateLyricsProcessNowPlayingClient(client);
            });
        }

        if (DateLyricsIsSpringBoardHost() && (wasMusixmatchEnabled != gDateLyricsMusixmatchEnabled || wasRelaxedMatching != gDateLyricsRelaxedMatching) && gDateLyricsLocalAnchor) {
            NSInteger publicationTrack = [gDateLyricsLocalAnchor[@"trackId"] integerValue];
            // provider selection parses cached scores too: keep this rare
            // preferences path off springboard's main queue as well.
            dispatch_async(gLyricsQueue, ^{ DateLyricsPublishBestScore(publicationTrack); });
            if ((!gDateLyricsMusixmatchEnabled && [gDateLyricsCurrentScore.source hasPrefix:@"musixmatch"]) ||
                !DateLyricsSourceAllowedForMatchMode(gDateLyricsCurrentScore.source, gDateLyricsRelaxedMatching)) {
                gDateLyricsCurrentScore = nil;
                gDateLyricsCurrentPayload = nil;
                gDateLyricsResolverCursor = -1;
                DateLyricsClearEarlyLinePreview();
                gDateLyricsRenderGeneration++;
                DateLyricsApplyCurrentLineToAllCoverSheets();
            }
        }

        if (DateLyricsIsSpringBoardHost()) {
            if (wasEnabled != gDateLyricsEnabled || wasMusixmatchEnabled != gDateLyricsMusixmatchEnabled ||
                wasRelaxedMatching != gDateLyricsRelaxedMatching)
                DateLyricsInvalidateScoreLoad();
            if (wasAODEnabled != gDateLyricsAODEnabled) {
                if (!gDateLyricsAODEnabled)
                    for (_UIAnimatingLabel *label in DateLyricsAttachedDateLabels()) DateLyricsCancelDisplayMorph(label);
                DateLyricsRefreshDisplayState(gDateLyricsScreenIsOn);
            }
            DateLyricsSuspendPauseHideTimer();
            DateLyricsScheduleTicker();
        }
        BOOL searchesAgain = !wasMusixmatchEnabled && gDateLyricsMusixmatchEnabled;
        if (searchesAgain && gLyricsQueue) dispatch_async(gLyricsQueue, ^{ gDateLyricsSelectedExternalTrack = 0; }); // the song that plays was not searched
        if (DateLyricsIsSpringBoardHost() && ((!wasEnabled && gDateLyricsEnabled) || searchesAgain || wasRelaxedMatching != gDateLyricsRelaxedMatching)) {
            DateLyricsRequestNowPlayingInfo();
        }
        if (!gDateLyricsEnabled) {
            // nothing listens while switched off, so forget the song now.
            if (DateLyricsIsSpringBoardHost()) DateLyricsClearNowPlaying();
        } else {
            if (DateLyricsIsSpringBoardHost()) {
                DateLyricsApplyCurrentLineToAllCoverSheets();
            }
        }
    };

    if ([NSThread isMainThread]) {
        reloadBlock();
    } else {
        dispatch_async(dispatch_get_main_queue(), reloadBlock);
    }
}

// each injected host cancels pending writes and clears its own sandboxed cache.
static void DateLyricsClearCaches(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    pthread_mutex_lock(&gLyricsCacheMutex);
    [gLyricsCache removeAllObjects];
    [gWordLyricsCache removeAllObjects];
    [gLyricsCacheOrder removeAllObjects];
    [gUnsynchronizedLyricsIDs removeAllObjects];
    pthread_mutex_unlock(&gLyricsCacheMutex);

    NSNumber *requestedGeneration = DateLyricsIsMusicHost() ? (__bridge_transfer id)CFPreferencesCopyAppValue(
        CFSTR("CacheGeneration"), CFSTR("com.shalamand3r.datelyrics")) : nil;
    if (![requestedGeneration isKindOfClass:NSNumber.class]) requestedGeneration = nil;

    if ((DateLyricsIsMusicHost() || DateLyricsIsSpringBoardHost()) && gLyricsQueue) {
        dispatch_async(gLyricsQueue, ^{
            gDateLyricsSelectedExternalTrack = 0;
            gDateLyricsCacheGeneration++;
            gDateLyricsMusixmatchGeneration++;
            [gLyricsTaskQueue removeAllObjects];
            [gPendingLyricsIDs removeAllObjects];

            NSString *rootPath = DateLyricsIsSpringBoardHost()
                ? DateLyricsExternalScoreDirectory : GetLyricsRootPath();
            DateLyricsRemoveCachedLyrics(rootPath, NSFileManager.defaultManager);

            // invalidate pending callbacks so they cannot repopulate the cleared cache.
            DateLyricsCancelAllProviderRequests();
            [gMusixmatchPendingTaskIDs removeAllObjects];
            [gMusixmatchFailureRetryAfter removeAllObjects];
            gLastHandledStoreID = 0;
            gLastHandledAdamID = 0;
            gLastHandledLyricsAvailable = NO;
            // a live wipe also acknowledges its generation, preserving newly fetched
            // lyrics on the next launch instead of clearing them a second time.
            if (DateLyricsIsMusicHost() && requestedGeneration) {
                CFPreferencesSetAppValue(CFSTR("MusicProcessedCacheGeneration"),
                    (__bridge CFPropertyListRef)requestedGeneration, CFSTR("com.shalamand3r.datelyrics"));
                CFPreferencesAppSynchronize(CFSTR("com.shalamand3r.datelyrics"));
            }
        });
    }

    if (DateLyricsIsSpringBoardHost()) {
        dispatch_async(dispatch_get_main_queue(), ^{
            DateLyricsClearNowPlaying();
        });
    }
}


static void DateLyricsScrubForget(void) {
    gDateLyricsScrubbing = NO;
    gDateLyricsScrubReal = nil;
    gDateLyricsScrubSettleUntil = 0.0;
    gDateLyricsScrubGeneration++;
}

// back to where ios says the song is. the caller redraws.
static BOOL DateLyricsScrubRestore(void) {
    NSDictionary *real = gDateLyricsScrubReal;
    if (!real) return NO;
    DateLyricsScrubForget();
    if (![real[@"trackId"] isEqual:gDateLyricsLocalAnchor[@"trackId"]]) return NO;
    NSMutableDictionary *next = [real mutableCopy];
    next[@"seek"] = @YES;
    gDateLyricsLocalAnchor = [next copy];
    gDateLyricsAnchorGeneration++;
    gDateLyricsResolverCursor = -1;
    DateLyricsClearEarlyLinePreview();
    DateLyricsCancelPauseHideTimer();
    DateLyricsRequestNowPlayingInfo(); // what ios reported meanwhile
    return YES;
}

static void DateLyricsScrubShow(double elapsed, double rate) {
    NSMutableDictionary *next = [gDateLyricsLocalAnchor mutableCopy];
    NSTimeInterval now = DateLyricsMonotonicTime();
    // some apps always report a bit late. what was learned about that still counts after a drag.
    double lead = rate > 0.0 && DateLyricsIsExternalTrack([next[@"trackId"] integerValue]) ? gDateLyricsExternalLead : 0.0;
    [next addEntriesFromDictionary:@{ @"elapsed": @(elapsed + lead), @"raw": @(elapsed), @"rate": @(rate), @"seek": @YES,
                                      @"atHostTime": @(now), @"slip": @0.0, @"slipAt": @(now), @"lagged": @(lead > 0.0),
                                      @"sampleWall": @(NSDate.date.timeIntervalSince1970) }];
    gDateLyricsLocalAnchor = [next copy];
    gDateLyricsStagedAnchor = nil;
    gDateLyricsAnchorGeneration++;
    gDateLyricsResolverCursor = -1;
    DateLyricsClearEarlyLinePreview();
    DateLyricsScheduleTicker();
}

static void DateLyricsScrubReceived(uint64_t message) {
    double elapsed = 0.0;
    DateLyricsScrubPhase phase = DateLyricsScrubUnpack(message, &elapsed);
    if (!gDateLyricsEnabled || !gDateLyricsLocalAnchor || !DateLyricsRenderingActive() || gDateLyricsAlwaysOnDisplay ||
        phase == DateLyricsScrubPhaseNone || phase == DateLyricsScrubPhaseCancelled) {
        if (DateLyricsScrubRestore()) DateLyricsScheduleTicker();
        return;
    }
    NSTimeInterval wait;
    if (phase == DateLyricsScrubPhaseMoved) {
        if (gDateLyricsScrubbing && fabs([gDateLyricsLocalAnchor[@"elapsed"] doubleValue] - elapsed) < 0.001) return;
        if (!gDateLyricsScrubReal) gDateLyricsScrubReal = gDateLyricsLocalAnchor;
        gDateLyricsScrubbing = YES;
        gDateLyricsScrubSettleUntil = 0.0;
        // a paused song's lyric may already be hidden. dragging brings it back.
        DateLyricsCancelPauseHideTimer();
        DateLyricsScrubShow(elapsed, 0.0);
        wait = 15.0; // the player is gone, or the finger rests. moving on starts again.
    } else {
        // a touch that did not drag anything.
        if (!gDateLyricsScrubReal && fabs(elapsed - DateLyricsCurrentRenderElapsed()) < 1.0) return;
        if (!gDateLyricsScrubReal) gDateLyricsScrubReal = gDateLyricsLocalAnchor;
        // ios can be quicker than us and be there already.
        double real = [gDateLyricsScrubReal[@"elapsed"] doubleValue] +
            (DateLyricsMonotonicTime() - [gDateLyricsScrubReal[@"atHostTime"] doubleValue]) * [gDateLyricsScrubReal[@"rate"] doubleValue];
        BOOL there = gDateLyricsScrubbing && fabs(real - elapsed) < 1.0 &&
            [gDateLyricsScrubReal[@"sampleWall"] doubleValue] >= [gDateLyricsLocalAnchor[@"sampleWall"] doubleValue] - 0.05;
        if (there) {
            if (DateLyricsScrubRestore()) DateLyricsScheduleTicker();
            return;
        }
        gDateLyricsScrubbing = NO;
        wait = 2.5;
        gDateLyricsScrubSettleUntil = DateLyricsMonotonicTime() + wait;
        DateLyricsCancelPauseHideTimer();
        DateLyricsScrubShow(elapsed, [gDateLyricsScrubReal[@"rate"] doubleValue]);
    }
    NSUInteger generation = ++gDateLyricsScrubGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (generation != gDateLyricsScrubGeneration || !gDateLyricsScrubReal) return;
        if (gDateLyricsScrubbing) {
            if (DateLyricsScrubRestore()) DateLyricsScheduleTicker();
            return;
        }
        // ios never confirmed the new place. believe whatever it says now.
        DateLyricsScrubForget();
        NSMutableDictionary *open = [gDateLyricsLocalAnchor mutableCopy];
        open[@"sampleWall"] = @0.0;
        gDateLyricsLocalAnchor = [open copy];
        DateLyricsRequestNowPlayingInfo();
    });
}

static void DateLyricsClearNowPlaying(void) {
    DateLyricsScrubForget();
    DateLyricsSelectExternalTrack(0, nil);
    DateLyricsInvalidateScoreLoad();
    gDateLyricsLocalAnchor = nil;
    gDateLyricsStagedAnchor = nil;
    gDateLyricsCurrentScore = nil;
    gDateLyricsCurrentPayload = nil;
    gDateLyricsResolverCursor = -1;
    gDateLyricsLastResolvedTrackId = 0;
    gDateLyricsLastResolvedElapsed = -1.0;
    gDateLyricsLastResolutionWasBackwardSeek = NO;
    DateLyricsClearEarlyLinePreview();
    gDateLyricsRenderGeneration++;
    DateLyricsCancelPauseHideTimer();
    DateLyricsScheduleTicker();
    DateLyricsApplyCurrentLineToAllCoverSheets();
}


// the last sample that ios had held back, see below. it is read again on every wake.
static NSTimeInterval gDateLyricsHeldSampleWall, gDateLyricsHeldSampleRaw;

// the app that plays right now. nil until ios has said so.
static NSString *gDateLyricsPlayingApp;

// asked for every sample of a song, so remember the answer.
static BOOL DateLyricsHasAppleLyrics(NSInteger storeID) {
    static NSInteger asked;
    static BOOL saved;
    if (asked != storeID) {
        asked = storeID;
        saved = [[NSFileManager defaultManager] fileExistsAtPath:DateLyricsAppleScorePath(storeID)];
    }
    return saved;
}

static void DateLyricsAdoptNowPlayingInfo(NSDictionary *info) {
    if (info.count == 0) { DateLyricsClearNowPlaying(); return; }

    if (!gDateLyricsEnabled) { DateLyricsClearNowPlaying(); return; }
    NSNumber *storeIdNum = info[@"kMRMediaRemoteNowPlayingInfoiTunesStoreIdentifier"];
    BOOL hasStoreID = [storeIdNum isKindOfClass:NSNumber.class] && isfinite(storeIdNum.doubleValue) &&
        storeIdNum.doubleValue > 0 && storeIdNum.doubleValue < kDateLyricsExternalTrackBase;
    // other players can play apple music too. music is not running then, so only lyrics it saved before help.
    BOOL otherPlayer = gDateLyricsPlayingApp.length > 0 && ![gDateLyricsPlayingApp hasPrefix:@"com.apple."];
    NSInteger trackId = hasStoreID && (!otherPlayer || DateLyricsHasAppleLyrics(storeIdNum.integerValue)) ? storeIdNum.integerValue : DateLyricsExternalTrackID(info);
    if (trackId <= 0) { DateLyricsClearNowPlaying(); return; }

    NSNumber *elapsedNum = info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"];
    NSInteger previousTrackID = [gDateLyricsLocalAnchor[@"trackId"] integerValue];
    if (trackId != previousTrackID) {
        dispatch_async(gLyricsQueue, ^{ [gMusixmatchFailureRetryAfter removeAllObjects]; });
    }
    if (![elapsedNum isKindOfClass:NSNumber.class] || !isfinite(elapsedNum.doubleValue)) {
        if (trackId != previousTrackID) DateLyricsClearNowPlaying();
        return;
    }

    NSDate *sampledAt = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
    id rateValue = info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"];
    double rawRate = [rateValue isKindOfClass:NSNumber.class] ? [rateValue doubleValue] : 0.0;
    if ((rateValue && ![rateValue isKindOfClass:NSNumber.class]) || !isfinite(rawRate) || rawRate > FLT_MAX ||
        ([sampledAt isKindOfClass:NSDate.class] && !isfinite(sampledAt.timeIntervalSince1970))) {
        if (trackId != previousTrackID) DateLyricsClearNowPlaying();
        return;
    }
    float rate = (float)MAX(0.0, rawRate);

    NSTimeInterval sampleAge = [sampledAt isKindOfClass:NSDate.class] ? MAX(0.0, -[sampledAt timeIntervalSinceNow]) : 0.0;
    NSTimeInterval atHostTime = DateLyricsMonotonicTime() - sampleAge;
    if (!isfinite(sampleAge) || !isfinite(atHostTime) ||
        !isfinite(elapsedNum.doubleValue + sampleAge * rate)) {
        if (trackId != previousTrackID) DateLyricsClearNowPlaying();
        return;
    }
    DateLyricsSelectExternalTrack(DateLyricsIsExternalTrack(trackId) ? trackId : 0, info);
    NSTimeInterval sampleWall = [sampledAt isKindOfClass:NSDate.class] ? sampledAt.timeIntervalSince1970 : 0.0;
    NSTimeInterval previousSampleWall = [gDateLyricsLocalAnchor[@"sampleWall"] doubleValue];
    if (gDateLyricsScrubReal) {
        if (trackId != previousTrackID) DateLyricsScrubForget();
        else {
            NSTimeInterval now = DateLyricsMonotonicTime();
            BOOL settling = !gDateLyricsScrubbing && now < gDateLyricsScrubSettleUntil;
            BOOL arrived = fabs(elapsedNum.doubleValue + (now - atHostTime) * rate - DateLyricsCurrentRenderElapsed()) < 1.0 &&
                (sampleWall <= 0.0 || sampleWall >= previousSampleWall - 0.05);
            if (gDateLyricsScrubbing || (settling && !arrived)) {
                // still the old place. remember it in case the finger lets go of the whole thing.
                NSMutableDictionary *real = [gDateLyricsScrubReal mutableCopy];
                double lead = rate > 0.0 && [real[@"lagged"] boolValue] ? gDateLyricsExternalLead : 0.0;
                [real addEntriesFromDictionary:@{ @"elapsed": @(elapsedNum.doubleValue + lead), @"raw": elapsedNum, @"rate": @(rate), @"atHostTime": @(atHostTime),
                                                  @"sampleWall": @(sampleWall), @"slip": @0.0, @"slipAt": @(now) }];
                gDateLyricsScrubReal = [real copy];
                return;
            }
            DateLyricsScrubForget();
        }
    }
    // a stamp from the future means that the iphone's clock was set back since.
    if (trackId == previousTrackID && sampleWall > 0.0 && previousSampleWall > 0.0 &&
        sampleWall < previousSampleWall - 0.05 && previousSampleWall <= NSDate.date.timeIntervalSince1970 + 0.05) {
        return;
    }

    DateLyricsReleaseClockLead();
    NSTimeInterval visualBefore = DateLyricsCurrentRenderElapsed();
    NSTimeInterval anchorElapsed = elapsedNum.doubleValue;

    BOOL isSeek = NO;
    NSTimeInterval rawElapsed = anchorElapsed;
    NSTimeInterval appliedSlip = 0.0;
    NSTimeInterval expected = anchorElapsed;
    NSTimeInterval lead = 0.0;       // how far our clock runs ahead of the app's own numbers
    NSTimeInterval deviation = 0.0;  // how far those numbers moved away from a steady clock
    float previousRate = [gDateLyricsLocalAnchor[@"rate"] floatValue];

    if (gDateLyricsLocalAnchor && trackId == [gDateLyricsLocalAnchor[@"trackId"] integerValue]) {
        NSTimeInterval previousElapsed = [gDateLyricsLocalAnchor[@"elapsed"] doubleValue];
        NSTimeInterval previousHost = [gDateLyricsLocalAnchor[@"atHostTime"] doubleValue];
        NSNumber *savedRaw = gDateLyricsLocalAnchor[@"raw"];
        NSTimeInterval previousRaw = savedRaw ? savedRaw.doubleValue : previousElapsed;
        lead = previousElapsed - previousRaw;

        // dedupe check. compare what the app reported, not our own clock, which may run ahead.
        // a playing sample is only a duplicate if it is the same sample; the same
        // elapsed value at a later timestamp is new (repeat/restart at 0:00).
        // without timestamps (some external apps) fall back to arrival time.
        BOOL haveStamps = sampleWall > 0.0 && previousSampleWall > 0.0;
        BOOL sameSample = rate <= 0.0f ||
                          (haveStamps ? fabs(sampleWall - previousSampleWall) < 0.002
                                      : (atHostTime - previousHost) < 0.25);
        if (sameSample &&
            fabs(rawElapsed - previousRaw) < 0.01 &&
            fabs(rate - previousRate) < 0.01) {
            return;
        }
        if (haveStamps && fabs(sampleWall - gDateLyricsHeldSampleWall) < 0.002 &&
            fabs(rawElapsed - gDateLyricsHeldSampleRaw) < 0.01 && fabs(rate - previousRate) < 0.01) return;

        // while paused, later anchors differ from ours only by the boundary nudge.
        // without this the next repeat anchor snaps the playhead back.
        if (rate <= 0.0f && previousRate <= 0.0f &&
            anchorElapsed <= previousElapsed &&
            (previousElapsed - anchorElapsed) < 0.30) {
            return;
        }

        expected = previousElapsed + ((atHostTime - previousHost) * previousRate);
        deviation = rawElapsed + lead - expected;
        // when an app reports twice within half a second, ios sends the second report half a second
        // later and stamps it with that time, so its position is already old. our clock is right.
        if (DateLyricsIsExternalTrack(trackId) && haveStamps && rate > 0.0f && fabs(rate - previousRate) < 0.01 &&
            sampleWall - previousSampleWall >= 0.45 && sampleWall - previousSampleWall <= 1.1 &&
            deviation <= -0.15 && deviation >= -0.6 && !gDateLyricsStagedAnchor) {
            gDateLyricsHeldSampleWall = sampleWall; gDateLyricsHeldSampleRaw = rawElapsed;
            return;
        }
        // on a resume the app may correct its lag at once, which is no seek. our clock already includes it.
        BOOL lagResumes = [gDateLyricsLocalAnchor[@"lagged"] boolValue] && previousRate <= 0.0f && rate > 0.0f;
        isSeek = fabs(lagResumes ? rawElapsed - expected : deviation) > 0.35;
        BOOL normalPause = previousRate > 0.0f && rate <= 0.0f && !isSeek;

        BOOL atTransportBoundary = ((previousRate <= 0.0f) != (rate <= 0.0f));
        if (!isSeek && visualBefore >= 0.0) {
            NSTimeInterval candidate = anchorElapsed + (sampleAge * rate);
            NSTimeInterval rawSlip = visualBefore - candidate;
            // the lead only exists to avoid a backward jump, and is given back while playing.
            NSTimeInterval limit = atTransportBoundary ? 0.30 : MAX(0.15, [gDateLyricsLocalAnchor[@"slip"] doubleValue]);
            appliedSlip = MAX(0.0, MIN(rawSlip, limit));
            anchorElapsed += appliedSlip;
        }

        if (normalPause) {
            DateLyricsFreezeAllMarquees();
        }
    }

    BOOL rateUnchanged = fabs(rate - previousRate) < 0.01;
    BOOL hadAnchorForThisTrack = gDateLyricsLocalAnchor && trackId == [gDateLyricsLocalAnchor[@"trackId"] integerValue];
    BOOL keepsLag = hadAnchorForThisTrack && rate > 0.0f && [gDateLyricsLocalAnchor[@"lagged"] boolValue];
    if (hadAnchorForThisTrack && !isSeek && rateUnchanged && fabs(keepsLag ? deviation : anchorElapsed - expected) < 0.05) {
        // nothing to learn. refresh athosttime silently; do not bump the generation.
        if (keepsLag) { anchorElapsed = rawElapsed + lead; appliedSlip = [gDateLyricsLocalAnchor[@"slip"] doubleValue]; }
        gDateLyricsLocalAnchor = @{ @"trackId": @(trackId), @"elapsed": @(anchorElapsed),
                                    @"rate": @(rate), @"seek": @NO, @"atHostTime": @(atHostTime), @"sampleWall": @(sampleWall),
                                    @"lagged": gDateLyricsLocalAnchor[@"lagged"] ?: @NO, @"raw": @(rawElapsed),
                                    @"slip": @(appliedSlip), @"slipAt": @(DateLyricsMonotonicTime()) };
        return;
    }

    if (isSeek) {
        if (gDateLyricsStagedAnchor && atHostTime - [gDateLyricsStagedAnchor[@"hostTime"] doubleValue] > 2.0) {
            gDateLyricsStagedAnchor = nil; // stale staging from an earlier seek
        }
        if (!gDateLyricsStagedAnchor || [gDateLyricsStagedAnchor[@"trackId"] integerValue] != trackId) {
            gDateLyricsStagedAnchor = @{
                @"trackId": @(trackId),
                @"elapsed": @(anchorElapsed),
                @"rate": @(rate),
                @"hostTime": @(atHostTime),
                @"count": @1
            };
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                DateLyricsRequestNowPlayingInfo();
            });
            return;
        } else {
            NSTimeInterval stagedElapsed = [gDateLyricsStagedAnchor[@"elapsed"] doubleValue];
            NSTimeInterval stagedHost = [gDateLyricsStagedAnchor[@"hostTime"] doubleValue];
            NSTimeInterval timeDiff = atHostTime - stagedHost;
            NSTimeInterval projectedStaged = stagedElapsed + (timeDiff * rate);

            NSInteger stageCount = [gDateLyricsStagedAnchor[@"count"] integerValue];
            // after a few restages (scrubbing) stop waiting and take the latest sample.
            if (fabs(anchorElapsed - projectedStaged) < 0.10 || stageCount >= 4) {
                gDateLyricsStagedAnchor = nil;
                DateLyricsClearAllFrozenMarquees();
                // scrubbing while paused is activity.  the hide timer deliberately ignores
                // repeated identical paused anchors, but without this the countdown kept
                // running from the original pause and the lyric vanished a second or so after
                // a scrub.  cancelling lets the ticker's paused branch arm a fresh one.
                if (rate <= 0.0f) DateLyricsCancelPauseHideTimer();
            } else {
                gDateLyricsStagedAnchor = @{
                    @"trackId": @(trackId),
                    @"elapsed": @(anchorElapsed),
                    @"rate": @(rate),
                    @"hostTime": @(atHostTime),
                    @"count": @(stageCount + 1)
                };
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                    DateLyricsRequestNowPlayingInfo();
                });
                return;
            }
        }
    } else {
        gDateLyricsStagedAnchor = nil;
    }

    BOOL laggedAnchor = NO;
    if (DateLyricsIsExternalTrack(trackId)) {
        BOOL prevLagged = hadAnchorForThisTrack && [gDateLyricsLocalAnchor[@"lagged"] boolValue];
        // the song does not move while paused, so any jump between the pause sample and
        // the resume sample is the app's reporting lag. the resume sample is the accurate one.
        // a song that merely starts late was never playing before, so it teaches nothing.
        if (prevLagged && previousRate <= 0.0f && rate > 0.0f && !isSeek &&
            gDateLyricsLocalAnchor[@"raw"] && sampleAge < 0.1) {
            NSTimeInterval jump = rawElapsed - [gDateLyricsLocalAnchor[@"raw"] doubleValue];
            // an exact app shows no jump, which has to unlearn a lag as well.
            if (jump > -0.05 && jump < 0.5) {
                jump = jump > 0.03 ? jump : 0.0;
                NSTimeInterval blended = gDateLyricsExternalLead > 0.0
                    ? gDateLyricsExternalLead + 0.5 * (jump - gDateLyricsExternalLead) : jump;
                gDateLyricsExternalLead = blended < 0.02 ? 0.0 : MIN(blended, 0.35);
            }
        }
        if (rate > 0.0f && (isSeek || !hadAnchorForThisTrack || previousRate > 0.0f)) {
            // every playing sample from the app carries the same lag, including the
            // duplicate that follows a start/seek; replace the slip-based anchor outright
            // (visual continuity holds because the previous anchor already had the lead).
            anchorElapsed = rawElapsed + gDateLyricsExternalLead;
            appliedSlip = 0.0;
            laggedAnchor = YES;
        } else {
            laggedAnchor = prevLagged && !isSeek;
        }
    }

    gDateLyricsLocalAnchor = @{
        @"trackId": @(trackId),
        @"elapsed": @(anchorElapsed),
        @"rate": @(rate),
        @"seek": @(isSeek),
        @"atHostTime": @(atHostTime),
        @"sampleWall": @(sampleWall),
        @"lagged": @(laggedAnchor),
        @"raw": @(rawElapsed),
        @"slip": @(appliedSlip),
        @"slipAt": @(DateLyricsMonotonicTime()),
    };
    // a tiny pause correction is intentionally invisible to the render layer;
    // incrementing this generation would rebuild the marquee at the stale raw
    // anchor and undo the frozen presentation state.
    gDateLyricsAnchorGeneration++;

    BOOL cursorNeedsReset = isSeek;
    if (trackId != previousTrackID) {
        DateLyricsCancelPauseHideTimer();
        DateLyricsInvalidateScoreLoad();
        gDateLyricsCurrentScore = nil;
        gDateLyricsCurrentPayload = nil;
        ++gDateLyricsScoreGeneration;
        ++gDateLyricsRenderGeneration;
        cursorNeedsReset = YES;
        DateLyricsApplyCurrentLineToAllCoverSheets();
    }

    if (cursorNeedsReset) {
        gDateLyricsResolverCursor = -1;
        DateLyricsClearEarlyLinePreview();
    }

    DateLyricsScheduleTicker();

}

static void DateLyricsRequestScoreLoad(void) {
    // main queue owns selection/generations. a black screen remembers pending
    // invalidation without reading/parsing until its next wake.
    if (!DateLyricsRenderingActive() || !gDateLyricsEnabled || !gDateLyricsLocalAnchor ||
        gDateLyricsScoreLoadAttemptGeneration == gDateLyricsScoreLoadGeneration) return;
    NSInteger trackID = [gDateLyricsLocalAnchor[@"trackId"] integerValue];
    if (trackID <= 0) return;
    NSUInteger generation = gDateLyricsScoreLoadGeneration;
    gDateLyricsScoreLoadAttemptGeneration = generation;
    NSString *path = DateLyricsActiveScorePath(trackID);
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("com.shalamand3r.datelyrics.score-reader", DISPATCH_QUEUE_SERIAL); });
    dispatch_async(queue, ^{
        @autoreleasepool {
            DateLyricsScore *score = DateLyricsScoreAtPath(path);
            dispatch_async(dispatch_get_main_queue(), ^{
                // ignore old tracks, a->b->a selections, resets and setting changes.
                if (generation != gDateLyricsScoreLoadGeneration || !gDateLyricsEnabled ||
                    trackID != [gDateLyricsLocalAnchor[@"trackId"] integerValue]) return;
                DateLyricsScore *newScore = score;
                if (!DateLyricsSourceAllowedForMatchMode(newScore.source, gDateLyricsRelaxedMatching) || newScore.trackId != trackID ||
                    ([newScore.source hasPrefix:@"musixmatch"] && !gDateLyricsMusixmatchEnabled)) newScore = nil;
                if (newScore && gDateLyricsCurrentScore.trackId == trackID &&
                    newScore.revision && [newScore.revision isEqual:gDateLyricsCurrentScore.revision] &&
                    [newScore.source isEqual:gDateLyricsCurrentScore.source]) return;
                BOOL hadScore = gDateLyricsCurrentScore != nil || gDateLyricsCurrentPayload != nil;
                if (!newScore && !hadScore) return;
                DateLyricsUpdateBreaks(newScore);
                gDateLyricsCurrentScore = newScore;
                ++gDateLyricsScoreGeneration;
                gDateLyricsResolverCursor = -1;
                DateLyricsClearEarlyLinePreview();
                gDateLyricsLastResolvedTrackId = trackID;
                gDateLyricsLastResolvedElapsed = -1.0;
                ++gDateLyricsRenderGeneration;
                if (!newScore) gDateLyricsCurrentPayload = nil;
                DateLyricsScheduleTicker();
                if (!newScore) DateLyricsApplyCurrentLineToAllCoverSheets();
            });
        }
    });
}

static void DateLyricsHandleScoreChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        DateLyricsInvalidateScoreLoad();
        DateLyricsRequestScoreLoad();
    });
}

@interface SBBacklightController : NSObject
+ (instancetype)sharedInstanceIfExists;
- (NSInteger)backlightState;
- (BOOL)screenIsOn;
- (void)addObserver:(id)observer;
@end

@interface SBAlwaysOnDefaults : NSObject
- (BOOL)enableAlwaysOn;
@end

@interface BLSBacklight : NSObject
+ (instancetype)sharedBacklight;
- (BOOL)isAlwaysOnEnabled;
@end

// springboard asks for always-on at every lock, whether or not it can happen. low power
// mode, focuses, heat and more each hold a block on it, and this is what ios goes by.
static BOOL DateLyricsAODIsBlocked(void) {
    Class cls = NSClassFromString(@"BLSBacklight");
    if (![cls respondsToSelector:@selector(sharedBacklight)]) return NO;
    BLSBacklight *backlight = [cls sharedBacklight];
    return [backlight respondsToSelector:@selector(isAlwaysOnEnabled)] && !backlight.isAlwaysOnEnabled;
}

static BOOL DateLyricsSystemAODEnabled(void) {
    if (DateLyricsAODIsBlocked()) return NO;
    Class cls = NSClassFromString(@"SBBacklightController");
    if ([cls respondsToSelector:@selector(sharedInstanceIfExists)]) {
        id controller = [cls sharedInstanceIfExists];
        // observed on ios 17.0: this is the live setting backing display &
        // brightness, rather than the hardware capability or our own toggle.
        Ivar ivar = class_getInstanceVariable([controller class], "_alwaysOnDefaults");
        const char *type = ivar ? ivar_getTypeEncoding(ivar) : NULL;
        if (type && type[0] == '@') {
            SBAlwaysOnDefaults *defaults = object_getIvar(controller, ivar);
            if ([defaults respondsToSelector:@selector(enableAlwaysOn)]) return defaults.enableAlwaysOn;
        }
    }
    // on an unrecognised system, trust the actual dim backlight state. never
    // turn a bright lock screen off based on an unavailable private setting.
    return YES;
}

// date views can stay attached to a window while the backlight is off. their
// presence alone is not permission to keep resolving/animating the lyric.
static void DateLyricsSetDisplayMode(BOOL awake, BOOL alwaysOn) {
    BOOL wasSuppressed = gDateLyricsAODSuppressed;
    BOOL systemAODEnabled = !alwaysOn || DateLyricsSystemAODEnabled();
    BOOL suppressAOD = alwaysOn && (!gDateLyricsAODEnabled || !systemAODEnabled);
    gDateLyricsAODSuppressed = suppressAOD;
    if (suppressAOD) { awake = NO; alwaysOn = NO; }
    // reverse immediately; capture the currently displayed handoff before
    // resolving the new mode. the association guards stale completion callbacks.
    if (gDateLyricsScreenIsOn == awake && gDateLyricsAlwaysOnDisplay == alwaysOn &&
        !(suppressAOD && !wasSuppressed)) return;
    if (gDateLyricsScrubbing) DateLyricsScrubRestore();
    ++gDateLyricsDisplayModeRequestGeneration;
    if (!alwaysOn) DateLyricsLeaveAODFrame(awake);
    BOOL handoff = gDateLyricsAODEnabled && DateLyricsSystemAODEnabled() && awake && DateLyricsRenderingActive() && alwaysOn != gDateLyricsAlwaysOnDisplay;
    NSMutableArray<DateLyricsDisplayMorph *> *morphs = [NSMutableArray array];
    NSSet *labels = DateLyricsAttachedDateLabels();
    for (_UIAnimatingLabel *label in labels) {
        DateLyricsDisplayMorph *morph = handoff ? DateLyricsCaptureDisplayMorph(label) : nil;
        if (morph) [morphs addObject:morph];
        else DateLyricsCancelDisplayMorph(label);
        // a line transition's outgoing copy and delayed completion must not
        // survive into aod or later reset a newer handoff's alpha/geometry.
        DateLyricsCancelLabelTransition(label);
        DateLyricsStopMarquee(label);
        DateLyricsRemoveProgressOverlay(label);
    }
    gDateLyricsScreenIsOn = awake;
    gDateLyricsAlwaysOnDisplay = alwaysOn;
    if (awake && !alwaysOn) gDateLyricsCoverSheetSince = DateLyricsMonotonicTime();
    if (!alwaysOn) { gDateLyricsFrameActive = NO; gDateLyricsFramePayload = nil; }
    DateLyricsCancelTicker();
    DateLyricsUpdateMusic();
    if (!awake) {
        DateLyricsSuspendPauseHideTimer();
        DateLyricsClearEarlyLinePreview();
        if (suppressAOD) {
            for (_UIAnimatingLabel *label in labels) DateLyricsRestoreSystemDateLabel(label);
            for (UIView *slot in gDateLyricsWidgetSlots.allObjects) DateLyricsRestoreWidgetSlot(slot, DateLyricsFindSiblingDateView(slot));
            // restore the native date snapshot only for real, enabled aod.
            // an aod-capable/spoofed device can briefly dim on its way to black
            // even with the system switch off; never request a cache then.
            if (systemAODEnabled && [gDateLyricsBacklightEnvironment respondsToSelector:@selector(invalidateContentForReason:)])
                [gDateLyricsBacklightEnvironment invalidateContentForReason:@"DateLyrics AOD disabled"];
        }
        return;
    }
    if (!DateLyricsRenderingActive()) return;
    // arm the window before resolving: locking immediately before a new line
    // can replace the captured glyphs during the very first mode update.
    CFTimeInterval deadline = CACurrentMediaTime() + (alwaysOn ? gDateLyricsAODEntry : 0.85);
    if (alwaysOn) DateLyricsBeginAODHandoff(morphs.count > 0);
    for (DateLyricsDisplayMorph *morph in morphs) {
        morph.deadline = deadline; morph.enteringAOD = alwaysOn;
        morph.trackID = [gDateLyricsLocalAnchor[@"trackId"] integerValue];
    }
    // resolve the advancing clock immediately. the snapshots only bridge its
    // appearance; they never hold back the current line or word resolution.
    // a line that is already in stays in always-on.
    if (!alwaysOn) DateLyricsClearEarlyLinePreview();
    gDateLyricsLastResolvedElapsed = -1.0;
    gDateLyricsLastResolvedAnchorGeneration = NSUIntegerMax;
    gDateLyricsRenderGeneration++;
    gDateLyricsDisplayWakeInProgress = YES;
    DateLyricsScheduleTicker();
    DateLyricsApplyCurrentLineToAllCoverSheets();
    if (alwaysOn && !gDateLyricsCurrentPayload) DateLyricsRequestAODRefresh(@"display without lyrics");
    for (DateLyricsDisplayMorph *morph in morphs) DateLyricsStartDisplayMorph(morph, alwaysOn);
    gDateLyricsDisplayWakeInProgress = NO;
    DateLyricsRequestNowPlayingInfo();
}

// selectors and state values observed on ios 17.0. older systems retain the
// darwin notification fallback if their controller lacks these getters.


static NSInteger gDateLyricsPendingBacklightState = -1;
static NSUInteger gDateLyricsBacklightRampGeneration = 0;
static void DateLyricsRefreshDisplayState(BOOL fallbackAwake) {
    // darwin notifications can arrive before the controller commits its new
    // state. do not reverse a handoff using that old state during the ramp.
    if (gDateLyricsPendingBacklightState >= 0) return;
    Class cls = NSClassFromString(@"SBBacklightController");
    if ([cls respondsToSelector:@selector(sharedInstanceIfExists)]) {
        SBBacklightController *controller = [cls sharedInstanceIfExists];
        if ([controller respondsToSelector:@selector(backlightState)] &&
            [controller respondsToSelector:@selector(screenIsOn)]) {
            NSInteger state = controller.backlightState;
            BOOL alwaysOn = state == 3;
            // some devices pass through dim on the way to black even with
            // system aod disabled. keep the current pixels through that fade.
            if (alwaysOn && !DateLyricsSystemAODEnabled()) return;
            DateLyricsSetDisplayMode(state != 4 && (controller.screenIsOn || alwaysOn), alwaysOn);
            return;
        }
    }
    DateLyricsSetDisplayMode(fallbackAwake, NO);
}

static void DateLyricsBeginBacklightTransition(NSInteger state) {
    if (state == 1) DateLyricsSetDisplayMode(YES, NO);
    else if (state == 3 && gDateLyricsAODEnabled && DateLyricsSystemAODEnabled())
        DateLyricsSetDisplayMode(YES, YES);
    // a black/suppressed-aod destination is not black yet. leave the existing
    // glyphs and animations alone until the committed/blanked callback arrives.
}

static void DateLyricsCommitDisplayBlank(void) {
    // rapid lock/wake can deliver the old zero-factor/blanked notification
    // after will awake. it must not cancel the newer wake's handoff or timer.
    if (gDateLyricsPendingBacklightState == 1) return;
    // on native aod, factor zero and hasblankedscreen are normal: the bright
    // backlight is off while the dim scene remains visible. keep its ramp and
    // line timer alive. an explicit state-4 destination still means fully off.
    if (gDateLyricsPendingBacklightState == 3 && DateLyricsSystemAODEnabled()) return;
    if (gDateLyricsPendingBacklightState != 4 && DateLyricsSystemAODEnabled()) {
        Class cls = NSClassFromString(@"SBBacklightController");
        SBBacklightController *controller = [cls respondsToSelector:@selector(sharedInstanceIfExists)]
            ? [cls sharedInstanceIfExists] : nil;
        if ([controller respondsToSelector:@selector(backlightState)] && controller.backlightState == 3) {
            DateLyricsSetDisplayMode(YES, YES);
            return;
        }
    }
    gDateLyricsPendingBacklightState = -1;
    ++gDateLyricsBacklightRampGeneration;
    DateLyricsSetDisplayMode(NO, NO);
}

@interface DateLyricsBacklightObserver : NSObject
@end
@implementation DateLyricsBacklightObserver
- (void)backlightController:(id)controller willTransitionToBacklightState:(NSInteger)state source:(NSInteger)source {
    // begin during the backlight ramp, while the display can still show the
    // brief fill/unfill. waiting for the dim snapshot makes the handoff late.
    if (state != 1 && state != 3 && state != 4) return;
    void (^change)(void) = ^{
        gDateLyricsPendingBacklightState = state;
        NSUInteger generation = ++gDateLyricsBacklightRampGeneration;
        DateLyricsBeginBacklightTransition(state);
        // a cancelled ramp may omit its completion callback. reconcile once,
        // without letting an older ramp clear a newer pending transition.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (generation != gDateLyricsBacklightRampGeneration) return;
            gDateLyricsPendingBacklightState = -1;
            DateLyricsRefreshDisplayState(gDateLyricsScreenIsOn);
        });
    };
    if (NSThread.isMainThread) change(); else dispatch_async(dispatch_get_main_queue(), change);
}
- (void)backlightController:(id)controller didTransitionToBacklightState:(NSInteger)state source:(NSInteger)source {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gDateLyricsPendingBacklightState >= 0 && gDateLyricsPendingBacklightState != state) return;
        gDateLyricsPendingBacklightState = -1;
        ++gDateLyricsBacklightRampGeneration;
        DateLyricsRefreshDisplayState(gDateLyricsScreenIsOn);
    });
}
- (void)backlightController:(id)controller didAnimateBacklightToFactor:(float)factor source:(NSInteger)source {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (factor <= 0.0f) DateLyricsCommitDisplayBlank();
        else DateLyricsRefreshDisplayState(gDateLyricsScreenIsOn);
    });
}
@end


static void DateLyricsObserveDisplayState(void) {
    static int blankedToken = 0;
    static int awakeToken = 0;
    if (notify_register_dispatch("com.apple.springboard.hasBlankedScreen", &blankedToken,
                                dispatch_get_main_queue(), ^(int token) {
        uint64_t blanked = 0;
        if (notify_get_state(token, &blanked) != NOTIFY_STATUS_OK) return;
        if (blanked) DateLyricsCommitDisplayBlank();
        else DateLyricsRefreshDisplayState(YES);
    }) == NOTIFY_STATUS_OK) {
        uint64_t blanked = 0;
        if (notify_get_state(blankedToken, &blanked) == NOTIFY_STATUS_OK) gDateLyricsScreenIsOn = blanked == 0;
    }
    notify_register_dispatch("com.apple.springboard.didTurnOnDisplay", &awakeToken,
                             dispatch_get_main_queue(), ^(__unused int token) {
        DateLyricsRefreshDisplayState(YES);
    });
    dispatch_async(dispatch_get_main_queue(), ^{
        static DateLyricsBacklightObserver *observer;
        // native hardware capability, independent of the user's ios aod switch.
        Class provider = NSClassFromString(@"SBBacklightPlatformProvider");
        BOOL supported = [provider respondsToSelector:@selector(deviceSupportsAlwaysOn)] && [provider deviceSupportsAlwaysOn];
        CFPreferencesSetAppValue(CFSTR("AODDeviceSupported"), supported ? kCFBooleanTrue : kCFBooleanFalse, CFSTR("com.shalamand3r.datelyrics"));
        CFPreferencesAppSynchronize(CFSTR("com.shalamand3r.datelyrics"));
        // refresh effective options after capability discovery on the first launch.
        gDateLyricsAODEnabled = supported && DateLyricsBoolPreference(@"AODEnabled", nil);
        Class cls = NSClassFromString(@"SBBacklightController");
        if ([cls respondsToSelector:@selector(sharedInstanceIfExists)]) {
            SBBacklightController *controller = [cls sharedInstanceIfExists];
            if ([controller respondsToSelector:@selector(addObserver:)]) {
                observer = [DateLyricsBacklightObserver new];
                [controller addObserver:observer];
            }
        }
        // in a pocket or face down ios switches the always-on panel off, and later on again,
        // without telling the observer. springboard posts this after every finished change.
        [NSNotificationCenter.defaultCenter addObserverForName:@"SBBlankScreenStateChangeNotification" object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            DateLyricsRefreshDisplayState(gDateLyricsScreenIsOn);
        }];
        DateLyricsRefreshDisplayState(gDateLyricsScreenIsOn);
    });
}

// the plain call also sends the cover, 100 kb and more for every play, pause and seek.
typedef void (*MRGetNowPlayingInfoFn)(void *origin, BOOL cover, dispatch_queue_t queue, void (^handler)(NSDictionary *info));
typedef void (*MRRegisterForNotificationsFn)(dispatch_queue_t queue);
static void (*gDateLyricsGetPlayingApp)(dispatch_queue_t queue, void (^handler)(CFStringRef app)) = NULL;

static MRGetNowPlayingInfoFn gDateLyricsGetNowPlayingInfo = NULL;
static void (*gDateLyricsGetInfoWithCover)(dispatch_queue_t queue, void (^handler)(NSDictionary *info)) = NULL;
static void DateLyricsGetInfoWithCover(__unused void *origin, __unused BOOL cover, dispatch_queue_t queue, void (^handler)(NSDictionary *info)) {
    gDateLyricsGetInfoWithCover(queue, handler);
}
static BOOL gDateLyricsNowPlayingFetchInFlight = NO;
static BOOL gDateLyricsNowPlayingFetchPending = NO;

static void DateLyricsRequestNowPlayingInfo(void) {
    if (!gDateLyricsGetNowPlayingInfo || !gDateLyricsEnabled) return;
    if (gDateLyricsNowPlayingFetchInFlight) { gDateLyricsNowPlayingFetchPending = YES; return; }
    gDateLyricsNowPlayingFetchInFlight = YES;
    gDateLyricsNowPlayingFetchPending = NO;
    gDateLyricsGetNowPlayingInfo(NULL, NO, dispatch_get_main_queue(), ^(NSDictionary *info) {
        gDateLyricsNowPlayingFetchInFlight = NO;
        DateLyricsAdoptNowPlayingInfo(info);
        if (gDateLyricsNowPlayingFetchPending) {
            gDateLyricsNowPlayingFetchPending = NO;
            DateLyricsRequestNowPlayingInfo();
        }
    });
}

static void DateLyricsReadPlayingApp(void) {
    if (!gDateLyricsGetPlayingApp) return;
    gDateLyricsGetPlayingApp(dispatch_get_main_queue(), ^(CFStringRef app) {
        NSString *playing = [(__bridge NSString *)app copy];
        if (playing == gDateLyricsPlayingApp || [playing isEqualToString:gDateLyricsPlayingApp]) return;
        gDateLyricsPlayingApp = playing;
        DateLyricsRequestNowPlayingInfo();
    });
}

%ctor {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        gLyricsCache = [[NSMutableDictionary alloc] init];
        gWordLyricsCache = [[NSMutableDictionary alloc] init];
        gLyricsCacheOrder = [NSMutableArray array];
        gUnsynchronizedLyricsIDs = [NSMutableSet set];
        gMusixmatchPendingTaskIDs = [NSMutableDictionary dictionary];
        gMusixmatchFailureRetryAfter = [NSMutableDictionary dictionary];
        gLyricsQueue = dispatch_queue_create("com.shalamand3r.datelyrics.queue", DISPATCH_QUEUE_SERIAL);
        gLyricsTaskQueue = [NSMutableArray array];
        gActiveLyricsTasks = [NSMutableSet set];
        gPendingLyricsIDs = [NSMutableSet set];
    });

    DateLyricsReloadPrefs(NULL, NULL, NULL, NULL, NULL);
    if (DateLyricsIsMusicHost()) {
        NSNumber *requestedGeneration = (__bridge_transfer NSNumber *)CFPreferencesCopyAppValue(
            CFSTR("CacheGeneration"), CFSTR("com.shalamand3r.datelyrics"));
        NSNumber *processedGeneration = (__bridge_transfer NSNumber *)CFPreferencesCopyAppValue(
            CFSTR("MusicProcessedCacheGeneration"), CFSTR("com.shalamand3r.datelyrics"));
        NSUInteger requested = [requestedGeneration isKindOfClass:NSNumber.class] ? requestedGeneration.unsignedIntegerValue : 0;
        NSUInteger processed = [processedGeneration isKindOfClass:NSNumber.class] ? processedGeneration.unsignedIntegerValue : 0;
        if (requested != processed) DateLyricsClearCaches(NULL, NULL, NULL, NULL, NULL);
    }
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, DateLyricsReloadPrefs, CFSTR("com.shalamand3r.datelyrics/ReloadPrefs"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, DateLyricsClearCaches, CFSTR("com.shalamand3r.datelyrics/ClearCaches"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

    BOOL isSpringBoardHost = DateLyricsIsSpringBoardHost();
    if (isSpringBoardHost || DateLyricsIsMusicHost())
        [NSNotificationCenter.defaultCenter addObserverForName:@"com.shalamand3r.corelyrics/ConnectionReturned" object:nil queue:nil
            usingBlock:^(__unused NSNotification *note) { DateLyricsSearchAgainSoon(); }];

    if (isSpringBoardHost) {
        dlopen("/System/Library/PrivateFrameworks/AppSupport.framework/AppSupport", RTLD_NOW);
        gDateLyricsDateViews = [NSHashTable weakObjectsHashTable];
        gDateLyricsWidgetSlots = [NSHashTable weakObjectsHashTable];
        gDateLyricsCurrentPayload = nil;
        DateLyricsObserveDisplayState();

        dispatch_async(dispatch_get_main_queue(), ^{
            void *mrHandle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
            if (mrHandle) {
                MRGetNowPlayingInfoFn getInfo = (MRGetNowPlayingInfoFn)dlsym(mrHandle, "MRMediaRemoteGetNowPlayingInfoWithOptionalArtwork");
                *(void **)&gDateLyricsGetInfoWithCover = dlsym(mrHandle, "MRMediaRemoteGetNowPlayingInfo");
                if (!getInfo && gDateLyricsGetInfoWithCover) getInfo = DateLyricsGetInfoWithCover;
                MRRegisterForNotificationsFn regNotifs = (MRRegisterForNotificationsFn)dlsym(mrHandle, "MRMediaRemoteRegisterForNowPlayingNotifications");
                if (getInfo && regNotifs) {
                    gDateLyricsGetNowPlayingInfo = getInfo;
                    *(void **)&gDateLyricsGetPlayingApp = dlsym(mrHandle, "MRMediaRemoteGetNowPlayingApplicationDisplayID");
                    regNotifs(dispatch_get_main_queue());
                    void (^observeBlock)(NSNotification *) = ^(__unused NSNotification *note) {
                        DateLyricsRequestNowPlayingInfo();
                    };
                    [NSNotificationCenter.defaultCenter addObserverForName:@"kMRMediaRemoteNowPlayingInfoDidChangeNotification"
                                                                    object:nil queue:NSOperationQueue.mainQueue usingBlock:observeBlock];
                    [NSNotificationCenter.defaultCenter addObserverForName:@"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"
                                                                    object:nil queue:NSOperationQueue.mainQueue usingBlock:observeBlock];
                    [NSNotificationCenter.defaultCenter addObserverForName:@"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"
                                                                    object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                        gDateLyricsExternalLead = 0.0; // learned from another app
                        DateLyricsReadPlayingApp();
                        observeBlock(note);
                    }];
                    DateLyricsReadPlayingApp();
                    DateLyricsRequestNowPlayingInfo();
                }
            }
        });

        DateLyricsTellMusicWanted(NO); // left over from before a respring
        static int musicToken;
        notify_register_dispatch(kDateLyricsMusicNotification, &musicToken, dispatch_get_main_queue(), ^(int token) {
            uint64_t message = 0;
            if (notify_get_state(token, &message) == NOTIFY_STATUS_OK) DateLyricsMusicReceived(message);
        });
        static int scrubToken;
        notify_register_dispatch(kDateLyricsScrubNotification, &scrubToken, dispatch_get_main_queue(), ^(int token) {
            uint64_t message = 0;
            if (notify_get_state(token, &message) == NOTIFY_STATUS_OK) DateLyricsScrubReceived(message);
        });
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, DateLyricsHandleScoreChanged, CFSTR("com.shalamand3r.datelyrics/score.changed"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, DateLyricsRefreshSharedLyrics, CFSTR("com.shalamand3r.corelyrics/CacheUpdated"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

        %init(DateLyricsSpringBoard);
    } else if (DateLyricsIsMusicHost()) {
        dlopen("/System/Library/PrivateFrameworks/AppSupport.framework/AppSupport", RTLD_NOW);
        %init(DateLyricsPrimary);
        dispatch_async(dispatch_get_main_queue(), ^{
            DateLyricsRefreshStorefront();
        });


    }
}
