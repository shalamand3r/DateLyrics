#import <Foundation/Foundation.h>

// exact integers below 2^53 survive the json bridge. keep metadata-derived ids
// in their own namespace so external caches cannot replace apple music scores.
static const NSInteger kDateLyricsExternalTrackBase = (NSInteger)1 << 52;

static inline BOOL DateLyricsIsExternalTrack(NSInteger trackID) {
    return trackID >= kDateLyricsExternalTrackBase;
}

// labels that a video carries and a song does not, like "official video" or "lyrics".
static inline BOOL DateLyricsIsVideoLabel(NSString *text) {
    static NSRegularExpression *label;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        label = [NSRegularExpression regularExpressionWithPattern:@"^\\s*(?!music\\s*$)(?:(?:official|music|with|lyrics?|video|audio|clip|visuali[sz]er|mv|m/v|hd|hq|4k|uhd|720p|1080p|upgrade)(?:\\s+|$))+$"
            options:NSRegularExpressionCaseInsensitive error:nil];
    });
    return [label firstMatchInString:text options:0 range:NSMakeRange(0, text.length)] != nil;
}

// the part after a dash that names a version and not a song, like "2015 remaster" or "live at home".
static inline BOOL DateLyricsIsVersionLabel(NSString *text) {
    static NSSet<NSString *> *labels, *extras;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        labels = [NSSet setWithArray:[@"remaster remastered rerecorded recorded version edition edit mix remix live acoustic instrumental demo mono stereo bonus session" componentsSeparatedByString:@" "]];
        extras = [NSSet setWithArray:[@"the re digital digitally track studio original single album radio extended deluxe expanded anniversary special lp ep" componentsSeparatedByString:@" "]];
    });
    NSMutableArray<NSString *> *words = [[text.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet] mutableCopy];
    [words removeObject:@""];
    if (words.count > 1 && [words[0] isEqualToString:@"live"] && [@[@"at", @"in", @"from", @"on"] containsObject:words[1]]) return YES;
    BOOL named = NO;
    for (NSString *word in words) {
        if ([labels containsObject:word]) named = YES;
        else if (![extras containsObject:word] && ![NSCharacterSet.decimalDigitCharacterSet characterIsMember:[word characterAtIndex:0]]) return NO; // a year or "25th"
    }
    return named;
}

static inline NSString *DateLyricsChannelKey(NSString *name) {
    NSString *folded = [name stringByFoldingWithOptions:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch locale:nil];
    NSString *key = [[folded componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet] componentsJoinedByString:@""];
    for (NSString *ending in @[@"vevo", @"official"])
        if ([key hasSuffix:ending] && key.length > ending.length) key = [key substringToIndex:key.length - ending.length];
    return key;
}

/// title and artist the way a song service writes them, or nil without both. music apps send them like
/// that already and are left alone. video apps and browsers send "artist - title (official video)" and a channel.
static inline NSArray<NSString *> *DateLyricsExternalSong(NSString *title, NSString *artist) {
    static NSRegularExpression *brackets, *dash;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        brackets = [NSRegularExpression regularExpressionWithPattern:@"\\s*(?:\\(([^()]*)\\)|\\[([^\\[\\]]*)\\]|【([^【】]*)】)" options:0 error:nil];
        dash = [NSRegularExpression regularExpressionWithPattern:@"\\s+[-–—]\\s+" options:0 error:nil];
    });
    NSCharacterSet *whitespace = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    if (title.length > 300) return artist.length ? @[title, artist] : nil; // no song is called that. do not search through it.
    NSString *name = title;
    BOOL video = NO;
    for (NSTextCheckingResult *match in [brackets matchesInString:title options:0 range:NSMakeRange(0, title.length)].reverseObjectEnumerator) {
        for (NSUInteger i = 1; i < match.numberOfRanges; i++) {
            if ([match rangeAtIndex:i].location == NSNotFound || !DateLyricsIsVideoLabel([title substringWithRange:[match rangeAtIndex:i]])) continue;
            name = [name stringByReplacingCharactersInRange:match.range withString:@""];
            video = YES;
            break;
        }
    }
    name = [name stringByTrimmingCharactersInSet:whitespace];
    if (!name.length) { name = title; video = NO; }
    if ([artist hasSuffix:@" - Topic"]) artist = [[artist substringToIndex:artist.length - 8] stringByTrimmingCharactersInSet:whitespace];
    NSTextCheckingResult *split = [dash firstMatchInString:name options:0 range:NSMakeRange(0, name.length)];
    if (split.range.location > 0 && NSMaxRange(split.range) < name.length) {
        NSString *left = [name substringToIndex:split.range.location], *right = [name substringFromIndex:NSMaxRange(split.range)];
        NSString *channel = DateLyricsChannelKey(artist);
        BOOL ownName = channel.length && [channel isEqualToString:DateLyricsChannelKey(left)];
        // some write "title - artist".
        if (!ownName && channel.length && [channel isEqualToString:DateLyricsChannelKey(right)]) return @[left, right];
        // a music app's own title can hold a dash too. only split it when it cannot be one of those.
        // a song can be named after its band, so "some band - 2015 remaster" stays whole.
        if ((video || !artist.length || ownName) && !DateLyricsIsVersionLabel(right)) return @[right, left];
    }
    return name.length && artist.length ? @[name, artist] : nil;
}

static inline NSArray<NSString *> *DateLyricsExternalSongInInfo(NSDictionary *info) {
    id title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
    id artist = info[@"kMRMediaRemoteNowPlayingInfoArtist"];
    id advertisement = info[@"kMRMediaRemoteNowPlayingInfoIsAdvertisement"];
    if (![title isKindOfClass:NSString.class] || ([advertisement isKindOfClass:NSNumber.class] && [advertisement boolValue])) return nil;
    if (![artist isKindOfClass:NSString.class]) artist = @"";
    NSCharacterSet *whitespace = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    title = [[title stringByTrimmingCharactersInSet:whitespace] precomposedStringWithCanonicalMapping];
    artist = [[artist stringByTrimmingCharactersInSet:whitespace] precomposedStringWithCanonicalMapping];
    return DateLyricsExternalSong(title, artist);
}

static inline NSInteger DateLyricsExternalTrackID(NSDictionary *info) {
    NSArray<NSString *> *song = DateLyricsExternalSongInInfo(info);
    if (!song) return 0;
    // length-delimited json avoids ambiguity from punctuation in either field.
    // do not include elapsed time, duration or album: apps may update/omit them
    // between transport notifications for the same song.
    NSData *identity = [NSJSONSerialization dataWithJSONObject:song options:0 error:nil];
    uint64_t hash = UINT64_C(14695981039346656037);
    const uint8_t *bytes = (const uint8_t *)identity.bytes;
    for (NSUInteger i = 0; i < identity.length; ++i) {
        hash ^= bytes[i];
        hash *= UINT64_C(1099511628211);
    }
    return kDateLyricsExternalTrackBase | (hash & (kDateLyricsExternalTrackBase - 1));
}
