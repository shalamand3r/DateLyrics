#import "DateLyricsPreviewSample.h"
#import "../DateLyricsBreaks.h"

static NSDictionary *DateLyricsPreviewBreak(double begin, double end) {
    NSMutableArray<NSDictionary *> *dots = [NSMutableArray array];
    for (NSUInteger i = 0; i < DateLyricsBreakDots; i++) {
        [dots addObject:@{@"text": [DateLyricsBreakText(DateLyricsBreakDots) substringWithRange:NSMakeRange(i * 2, 1)],
                          @"begin": @(DateLyricsBreakDotTime(begin, end, i)), @"end": @(DateLyricsBreakDotTime(begin, end, i + 1)), @"bg": @NO}];
    }
    return @{@"begin": @(begin), @"end": @(end), @"words": dots, @"break": @YES};
}

/// adds the breaks where the tweak shows them, see datelyricsaddbreaks there.
NSArray<NSDictionary *> *DateLyricsPreviewLinesWithBreaks(NSArray<NSDictionary *> *lines) {
    NSMutableArray<NSDictionary *> *all = [NSMutableArray arrayWithCapacity:lines.count];
    double sungUntil = 0.0;
    lines = [lines sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *x, NSDictionary *y) { return [x[@"begin"] compare:y[@"begin"]]; }];
    for (NSDictionary *line in lines) {
        double begin = [line[@"begin"] doubleValue];
        if (begin - sungUntil > DateLyricsBreakLength) [all addObject:DateLyricsPreviewBreak(sungUntil, begin)];
        [all addObject:line];
        sungUntil = MAX(sungUntil, [line[@"end"] doubleValue]);
        for (NSDictionary *word in line[@"words"]) sungUntil = MAX(sungUntil, [word[@"end"] doubleValue]);
    }
    return all;
}

@interface DateLyricsPreviewWord : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) BOOL isBackground;
@property (nonatomic, assign) double beginTime;
@property (nonatomic, assign) double endTime;
@end
@implementation DateLyricsPreviewWord
@end

@interface DateLyricsPreviewLine : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSArray<NSValue *> *wordRanges;
@property (nonatomic, copy) NSArray<NSNumber *> *wordIsBackground;
@property (nonatomic, assign) double beginTime;
@property (nonatomic, assign) double endTime;
@property (nonatomic, copy) NSArray<NSNumber *> *wordBeginTimes;
@property (nonatomic, copy) NSArray<NSNumber *> *wordEndTimes;
@property (nonatomic, assign) NSUInteger verse;
@end
@implementation DateLyricsPreviewLine
@end

@interface DateLyricsTTMLParser : NSObject <NSXMLParserDelegate>
@property (nonatomic, strong) NSMutableArray<DateLyricsPreviewLine *> *lines;
@property (nonatomic, strong) NSMutableArray<DateLyricsPreviewWord *> *currentWords;
@property (nonatomic, assign) NSInteger backgroundDepth;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *spanIsBgStack;
@property (nonatomic, assign) BOOL insideP;
@property (nonatomic, assign) NSUInteger verse;
@property (nonatomic, assign) double currentPBegin;
@property (nonatomic, assign) double currentPEnd;
@property (nonatomic, assign) double currentSpanBegin;
@property (nonatomic, assign) double currentSpanEnd;
@end

@implementation DateLyricsTTMLParser

- (instancetype)init {
    self = [super init];
    if (self) {
        _lines = [NSMutableArray array];
        _currentWords = [NSMutableArray array];
        _backgroundDepth = 0;
        _spanIsBgStack = [NSMutableArray array];
        _insideP = NO;
        _currentPBegin = 0.0;
        _currentPEnd = 0.0;
        _currentSpanBegin = 0.0;
        _currentSpanEnd = 0.0;
    }
    return self;
}

- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)elementName namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName attributes:(NSDictionary<NSString *, NSString *> *)attributeDict {
    if ([elementName isEqualToString:@"div"]) {
        _verse++;
    } else if ([elementName isEqualToString:@"p"]) {
        _insideP = YES;
        [_currentWords removeAllObjects];
        _backgroundDepth = 0;
        [_spanIsBgStack removeAllObjects];
        _currentPBegin = [attributeDict[@"begin"] doubleValue];
        _currentPEnd = [attributeDict[@"end"] doubleValue];
    } else if ([elementName isEqualToString:@"span"] && _insideP) {
        BOOL isThisSpanBg = NO;
        NSString *role = attributeDict[@"ttm:role"] ?: attributeDict[@"role"];
        if ([role isEqualToString:@"x-bg"]) {
            isThisSpanBg = YES;
            _backgroundDepth++;
        }
        [_spanIsBgStack addObject:@(isThisSpanBg)];

        if (attributeDict[@"begin"]) {
            _currentSpanBegin = [attributeDict[@"begin"] doubleValue];
        } else {
            _currentSpanBegin = 0.0;
        }
        if (attributeDict[@"end"]) {
            _currentSpanEnd = [attributeDict[@"end"] doubleValue];
        } else {
            _currentSpanEnd = 0.0;
        }
    }
}

- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)string {
    if (!_insideP) return;
    NSString *trimmed = [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    DateLyricsPreviewWord *word = [[DateLyricsPreviewWord alloc] init];
    word.text = trimmed;
    word.isBackground = (_backgroundDepth > 0);
    word.beginTime = _currentSpanBegin;
    word.endTime = _currentSpanEnd;
    [_currentWords addObject:word];
}

- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)elementName namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName {
    if ([elementName isEqualToString:@"span"] && _insideP) {
        if (_spanIsBgStack.count > 0) {
            BOOL wasThisSpanBg = [[_spanIsBgStack lastObject] boolValue];
            [_spanIsBgStack removeLastObject];
            if (wasThisSpanBg && _backgroundDepth > 0) {
                _backgroundDepth--;
            }
        }
    } else if ([elementName isEqualToString:@"p"] && _insideP) {
        _insideP = NO;
        if (_currentWords.count == 0) return;

        NSMutableString *text = [NSMutableString string];
        NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
        NSMutableArray<NSNumber *> *bgFlags = [NSMutableArray array];
        NSMutableArray<NSNumber *> *wordBegins = [NSMutableArray array];
        NSMutableArray<NSNumber *> *wordEnds = [NSMutableArray array];
        for (DateLyricsPreviewWord *word in _currentWords) {
            if (text.length > 0) [text appendString:@" "];
            NSRange range = NSMakeRange(text.length, word.text.length);
            [text appendString:word.text];
            [ranges addObject:[NSValue valueWithRange:range]];
            [bgFlags addObject:@(word.isBackground)];
            [wordBegins addObject:@(word.beginTime)];
            [wordEnds addObject:@(word.endTime)];
        }

        DateLyricsPreviewLine *line = [[DateLyricsPreviewLine alloc] init];
        line.text = [text copy];
        line.verse = _verse;
        line.wordRanges = [ranges copy];
        line.wordIsBackground = [bgFlags copy];
        line.beginTime = _currentPBegin;
        line.endTime = _currentPEnd;
        line.wordBeginTimes = [wordBegins copy];
        line.wordEndTimes = [wordEnds copy];
        [_lines addObject:line];
    }
}

@end

static NSArray<DateLyricsPreviewLine *> *DateLyricsLoadPreviewLines(void) {
    NSString *path = [[NSBundle bundleForClass:NSClassFromString(@"DateLyricsRootListController")] pathForResource:@"preview" ofType:@"xml"];
    if (!path) return nil;
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return nil;
    DateLyricsTTMLParser *delegate = [[DateLyricsTTMLParser alloc] init];
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:data];
    parser.delegate = delegate;
    [parser parse];
    return delegate.lines.count > 0 ? [delegate.lines copy] : nil;
}

static NSArray<NSDictionary *> *DateLyricsPreviewLineDictionaries(NSArray<DateLyricsPreviewLine *> *lines, double later) {
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    for (DateLyricsPreviewLine *line in lines) {
        NSMutableArray<NSDictionary *> *words = [NSMutableArray array];
        for (NSUInteger i = 0; i < line.wordRanges.count; i++) {
            NSRange r = [line.wordRanges[i] rangeValue];
            if (NSMaxRange(r) > line.text.length) continue;
            [words addObject:@{@"text": [line.text substringWithRange:r],
                               @"begin": @(line.wordBeginTimes[i].doubleValue + later),
                               @"end": @(line.wordEndTimes[i].doubleValue + later),
                               @"bg": line.wordIsBackground[i]}];
        }
        [out addObject:@{@"begin": @(line.beginTime + later), @"end": @(line.endTime + later), @"words": words}];
    }
    return out;
}

/// the verses in any order, with a short break after each, so that the sample shows its picture too.
static NSArray<NSDictionary *> *DateLyricsShuffledPreview(NSArray<DateLyricsPreviewLine *> *lines) {
    NSMutableDictionary<NSNumber *, NSMutableArray<DateLyricsPreviewLine *> *> *verses = [NSMutableDictionary dictionary];
    for (DateLyricsPreviewLine *line in lines) {
        if (!verses[@(line.verse)]) verses[@(line.verse)] = [NSMutableArray array];
        [verses[@(line.verse)] addObject:line];
    }
    NSMutableArray<NSNumber *> *order = [verses.allKeys mutableCopy];
    for (NSUInteger i = order.count; i > 1; i--) [order exchangeObjectAtIndex:i - 1 withObjectAtIndex:arc4random_uniform((uint32_t)i)];
    NSMutableArray<NSDictionary *> *all = [NSMutableArray array];
    double start = 0.0;
    for (NSNumber *verse in order) {
        [all addObjectsFromArray:DateLyricsPreviewLineDictionaries(verses[verse], start)];
        double end = 0.0;
        for (DateLyricsPreviewLine *line in verses[verse]) end = MAX(end, line.endTime);
        start += end + 4.0;
        [all addObject:DateLyricsPreviewBreak(start - 3.9, start)];
    }
    return all;
}

/// the built-in sample shown when no song is playing. shared by the settings page and the font page.
NSArray<NSDictionary *> *DateLyricsSharedPreviewData(void) {
    static NSArray<NSDictionary *> *data = nil;
    if (data) return data;
    NSArray<DateLyricsPreviewLine *> *lines = DateLyricsLoadPreviewLines();
    if (lines.count > 0) {
        data = DateLyricsShuffledPreview(lines);
    } else {
        // preview.xml missing: a single line, so the preview still works.
        data = @[
            @{@"begin": @0.5, @"end": @2.5, @"words": @[
                @{@"text": @"Pancakes", @"begin": @0.5, @"end": @1.0, @"bg": @NO},
                @{@"text": @"on", @"begin": @1.0, @"end": @1.2, @"bg": @NO},
                @{@"text": @"the", @"begin": @1.2, @"end": @1.4, @"bg": @NO},
                @{@"text": @"ceiling", @"begin": @1.4, @"end": @2.5, @"bg": @NO}]},
        ];
    }
    return data;
}
