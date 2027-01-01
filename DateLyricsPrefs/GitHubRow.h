// The GitHub row under Source Code. This file is the same in every tweak.
//
// The row shows the profile picture as it is on GitHub right now. Opening Settings loads it, and it
// is kept until Settings is opened again. Nothing stands in for it: until it is here the row has a
// spinner, and without internet that is all it has.
//
// The row's id is GitHubCell. The page it is on calls
//     GitHubRowLoad(self)               in viewWillAppear:
//     GitHubRowStyle(cell, specifier)   in tableView:cellForRowAtIndexPath:, for every row
//
// These are functions because Settings loads all tweaks into one process, where two classes with the
// same name would collide. Include this in one file only: everything below belongs to that file.
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>

static UIImage *GitHubPicture; // nil until it is here
static NSData *GitHubPictureData;
static BOOL GitHubPictureIsCurrent, GitHubPictureIsLoading;
static int GitHubPictureAttempt, GitHubPictureFailures;
static __weak UIViewController *GitHubPicturePage; // the one that asked last
static void (^GitHubPictureShow)(id page);

static inline void GitHubPictureFetch(void) {
    if (GitHubPictureIsCurrent || GitHubPictureIsLoading) return;
    GitHubPictureIsLoading = YES;
    int attempt = ++GitHubPictureAttempt; // only the newest one counts
    static NSURLSession *session;
    if (!session) {
        // No cookies and nothing on disk. Without internet it waits for some instead of failing.
        NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        configuration.URLCache = nil;
        configuration.HTTPCookieStorage = nil;
        configuration.waitsForConnectivity = YES;
        configuration.timeoutIntervalForRequest = 15;
        configuration.timeoutIntervalForResource = 60;
        session = [NSURLSession sessionWithConfiguration:configuration];
    }
    NSURL *address = [NSURL URLWithString:@"https://github.com/shalamand3r.png?size=120"];
    [[session dataTaskWithURL:address completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        UIImage *picture = data && !error ? [UIImage imageWithData:data] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (attempt != GitHubPictureAttempt) return;
            GitHubPictureIsLoading = NO;
            if (!picture) {
                // Tries again in 2 seconds, then 4, 8, 16 and 32, for as long as the page is open.
                GitHubPictureFailures = MIN(GitHubPictureFailures + 1, 5);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (1 << GitHubPictureFailures) * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                    if (attempt == GitHubPictureAttempt && GitHubPicturePage.viewIfLoaded.window) GitHubPictureFetch();
                });
                return;
            }
            GitHubPictureFailures = 0;
            GitHubPictureIsCurrent = YES;
            if ([data isEqualToData:GitHubPictureData]) return;
            GitHubPictureData = data;
            CGRect frame = CGRectMake(0, 0, 29, 29);
            GitHubPicture = [[[UIGraphicsImageRenderer alloc] initWithSize:frame.size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
                [[UIBezierPath bezierPathWithRoundedRect:frame cornerRadius:7] addClip];
                [picture drawInRect:frame];
            }];
            UIViewController *page = GitHubPicturePage;
            if (page) GitHubPictureShow(page);
        });
    }] resume];
}

// Calls show with the page right away, and again once there is a new picture.
static inline void GitHubPictureLoad(UIViewController *page, void (^show)(id page)) {
    GitHubPicturePage = page;
    GitHubPictureShow = show;
    show(page);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // Settings can stay in the background for days, so coming back to it counts as opening it.
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:nil usingBlock:^(NSNotification *notification) {
            GitHubPictureIsCurrent = GitHubPictureIsLoading = NO;
            GitHubPictureAttempt++;
            GitHubPictureFailures = 0;
            if (GitHubPicturePage.viewIfLoaded.window) GitHubPictureFetch();
        }];
    });
    GitHubPictureFetch();
}

static inline void GitHubRowStyle(UITableViewCell *cell, PSSpecifier *row) {
    static const NSInteger tag = 1234;
    UIActivityIndicatorView *spinner = [cell.imageView viewWithTag:tag];
    BOOL isGitHub = [[row propertyForKey:@"id"] isEqual:@"GitHubCell"];
    if (isGitHub) {
        UIImage *icon = GitHubPicture ?: [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(29, 29)] imageWithActions:^(UIGraphicsImageRendererContext *context) {}];
        [row setProperty:icon forKey:@"iconImage"];
        cell.imageView.image = icon;
        cell.textLabel.textColor = UIColor.systemBlueColor;
    }
    if (!isGitHub || GitHubPicture) {
        [spinner removeFromSuperview];
        return;
    }
    if (!spinner) {
        spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        spinner.tag = tag;
        spinner.center = CGPointMake(14.5, 14.5);
        [cell.imageView addSubview:spinner];
    }
    [spinner startAnimating];
}

static inline void GitHubRowLoad(PSListController *page) {
    GitHubPictureLoad(page, ^(PSListController *open) {
        // Not reloadSpecifier:, which keeps the cell and with it the spinner.
        PSSpecifier *row = [open specifierForID:@"GitHubCell"];
        NSIndexPath *place = row ? [open indexPathForSpecifier:row] : nil;
        UITableViewCell *cell = place ? [open.table cellForRowAtIndexPath:place] : nil;
        if (cell) GitHubRowStyle(cell, row);
    });
}
