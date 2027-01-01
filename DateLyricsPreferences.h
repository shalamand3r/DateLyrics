#pragma once
#import <Foundation/Foundation.h>
#import "DateLyricsJSON.h"
#import "DateLyricsProviderOrder.h"
#import "DateLyricsAdlibs.h"

static NSString *const kDateLyricsPrefsSuite = @"com.shalamand3r.datelyrics";

// what every choice starts as.
static inline NSDictionary<NSString *, id> *DateLyricsPreferenceDefaults(void) {
    static NSDictionary *defaults;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        defaults = @{
            @"Enabled": @YES, @"AODEnabled": @YES,
            @"UseCustomFont": @NO, @"CustomFontName": @"AvenirNext-Regular",
            @"ForceLowercase": @NO,
            @"SplitLongLines": @NO, @"AdlibStyle": @2, @"BreakDots": @YES, @"BreakStyle": @0,
            @"MusixmatchEnabled": @YES,
            @"LRCLIBEnabled": @YES, @"MegalobizEnabled": @YES, @"NetEaseEnabled": @YES, @"QQMusicEnabled": @YES,
            @"LyricsProviderOrder": DateLyricsDefaultProviderOrder(),
            @"RelaxedMatching": @NO,
            @"MusixmatchUserToken": @""
        };
    });
    return defaults;
}

static inline id DateLyricsPreferenceValue(NSString *key, NSDictionary *legacy) {
    id value = (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)kDateLyricsPrefsSuite);
    return value ?: legacy[key];
}

static inline BOOL DateLyricsBoolPreference(NSString *key, NSDictionary *legacy) {
    if ([key isEqualToString:@"AODEnabled"]) {
        id capability = DateLyricsPreferenceValue(@"AODDeviceSupported", legacy);
        if (![capability isKindOfClass:NSNumber.class] || ![capability boolValue]) return NO;
    }
    id value = DateLyricsPreferenceValue(key, legacy);
    return [value isKindOfClass:NSNumber.class] || [value isKindOfClass:NSString.class]
        ? [value boolValue] : [DateLyricsPreferenceDefaults()[key] boolValue];
}

static inline NSInteger DateLyricsIntegerPreference(NSString *key, NSDictionary *legacy) {
    NSInteger fallback = [DateLyricsPreferenceDefaults()[key] integerValue];
    double value = DateLyricsJSONDouble(DateLyricsPreferenceValue(key, legacy), (double)fallback);
    return value > (double)NSIntegerMin && value < (double)NSIntegerMax ? (NSInteger)value : fallback;
}

/// before there was a list, ad-libs could only be switched off. that still counts until another choice is made.
static inline NSInteger DateLyricsAdlibStylePreference(NSDictionary *legacy) {
    id old = DateLyricsPreferenceValue(@"ShowAdlibs", legacy);
    if (!DateLyricsPreferenceValue(@"AdlibStyle", legacy) && [old isKindOfClass:NSNumber.class] && ![old boolValue]) return DateLyricsAdlibsOff;
    NSInteger style = DateLyricsIntegerPreference(@"AdlibStyle", legacy);
    return style >= 0 && style < DateLyricsAdlibStyleCount ? style : DateLyricsAdlibsSecondary;
}

static inline NSString *DateLyricsStringPreference(NSString *key, NSDictionary *legacy) {
    return DateLyricsJSONString(DateLyricsPreferenceValue(key, legacy)) ?: DateLyricsPreferenceDefaults()[key];
}

static inline NSDictionary *DateLyricsPreferenceSnapshot(void) {
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    NSDictionary *defaults = DateLyricsPreferenceDefaults();
    for (NSString *key in defaults) {
        id fallback = defaults[key];
        if ([fallback isKindOfClass:NSString.class]) values[key] = DateLyricsStringPreference(key, nil);
        else if ([fallback isKindOfClass:NSArray.class]) values[key] = DateLyricsSanitizedProviderOrder(DateLyricsPreferenceValue(key, nil));
        else if (CFGetTypeID((__bridge CFTypeRef)fallback) == CFBooleanGetTypeID()) values[key] = @(DateLyricsBoolPreference(key, nil));
        else if ([key isEqualToString:@"AdlibStyle"]) values[key] = @(DateLyricsAdlibStylePreference(nil));
        else values[key] = @(DateLyricsIntegerPreference(key, nil));
    }
    id capability = DateLyricsPreferenceValue(@"AODDeviceSupported", nil);
    values[@"AODDeviceSupported"] = @([capability isKindOfClass:NSNumber.class] && [capability boolValue]);
    return values;
}
