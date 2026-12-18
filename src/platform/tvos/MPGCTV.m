#import "NativeSheets.h"
// Platform catalogs and live guide supply data to the same UIKit stage as Movies.
#include "MPGCBoard.h"
#import "MPGCData.h"
#import "MPGCSearch.h"
#include "NativeScene.h"
#include "core/app.h"
#include "core/hit.h"
#include "core/video.h"
#include "core/keys.h"
#include "core/prof.h"
#include "core/stprof.h"
#include "screens/board.h"
#include "screens/player.h"
#include "screens/profiles.h"
#include "screens/profpanel.h"
#include "ui/text.h"
#import <AVKit/AVKit.h>
#import <UIKit/UIKit.h>
extern UIViewController *mp_presenter(void);
extern void mp_program(UIImage *, NSArray *, BOOL, float, float, float, float);
extern void mp_filter_tile(NSString *, BOOL, BOOL, float, float, float, float);
extern void mp_brand(UIImage *);
extern void mp_tile(UIImage *, float, float, float, float);

static __weak UIWindow *origin;
UIWindow *mp_origin_window(void) { return origin; }
void mpgc_bind(UIWindow *window) { origin = window; }
static ColFolder providerFolder;
const ColFolder *mpgc_provider(void) { return &providerFolder; }
static BOOL onGuide(void) { return SCR == SCR_DISC && board_is_live() && !player_open(); }
static UIColor *ink(unsigned hex) {
  return [UIColor colorWithRed:(hex >> 16) / 255. green:((hex >> 8) & 255) / 255. blue:(hex & 255) / 255. alpha:1];
}
static NSArray *platforms(void) {
  static NSArray *all;
  if (!all)
    all = @[
      @{@"name" : @"Netflix",
        @"code" : @"nfx",
        @"bg" : @0xffffff},
      @{@"name" : @"Disney+",
        @"code" : @"dnp",
        @"bg" : @0x006e74},
      @{@"name" : @"HBO Max",
        @"code" : @"hbm",
        @"bg" : @0x050506},
      @{@"name" : @"Apple TV",
        @"code" : @"atp",
        @"bg" : @0x050506},
      @{@"name" : @"Prime Video",
        @"code" : @"amp",
        @"bg" : @0x0668ff}
    ];
  return all;
}
static NSURLSessionDataTask *download(NSURL *url, NSTimeInterval timeout, void (^done)(NSData *)) {
  if (![url.scheme.lowercaseString isEqual:@"https"] || !url.host.length || url.user || url.password) {
    dispatch_async(dispatch_get_main_queue(), ^{
      done(nil);
    });
    return nil;
  }
  NSURLRequest *request = [NSURLRequest
       requestWithURL:url
          cachePolicy:timeout <= 6 ? NSURLRequestReloadIgnoringLocalCacheData : NSURLRequestUseProtocolCachePolicy
      timeoutInterval:timeout];
  NSURLSessionDataTask *task =
      [NSURLSession.sharedSession dataTaskWithRequest:request
                                    completionHandler:^(NSData *data, NSURLResponse *res, NSError *error) {
                                      NSHTTPURLResponse *http = (NSHTTPURLResponse *)res;
                                      BOOL ok = !error && http.statusCode == 200 &&
                                                [http.URL.scheme isEqual:@"https"] && data.length <= 16 * 1024 * 1024;
                                      dispatch_async(dispatch_get_main_queue(), ^{
                                        done(ok ? data : nil);
                                      });
                                    }];
  [task resume];
  return task;
}

static NSString *airtime(NSDictionary *item) {
  if (!item[@"start"])
    return item[@"group"] ?: @"";
  NSDateFormatter *fmt = [NSDateFormatter new];
  fmt.dateFormat = @"HH:mm";
  if ([item[@"started"] boolValue])
    return [@"INICIO · " stringByAppendingString:[fmt stringFromDate:item[@"start"]]];
  if (item[@"fixture"]) {
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"es_ES"];
    fmt.dateFormat = @"EEE d MMM · HH:mm";
    return [fmt stringFromDate:item[@"start"]].uppercaseString;
  }
  NSString *prefix = [item[@"live"] boolValue]
                         ? @"EN DIRECTO"
                         : ([NSCalendar.currentCalendar isDateInTomorrow:item[@"start"]] ? @"MAÑANA" : @"HOY");
  if ([prefix isEqual:@"HOY"] && ![NSCalendar.currentCalendar isDateInToday:item[@"start"]]) {
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"es_ES"];
    fmt.dateFormat = @"EEE d";
    prefix = [fmt stringFromDate:item[@"start"]].uppercaseString;
    fmt.dateFormat = @"HH:mm";
  }
  return [NSString
      stringWithFormat:@"%@   %@ – %@", prefix, [fmt stringFromDate:item[@"start"]], [fmt stringFromDate:item[@"end"]]];
}
static UIImage *brand(NSDictionary *item) {
  static NSMutableDictionary *images;
  if (!images)
    images = [NSMutableDictionary dictionary];
  NSString *code = item[@"code"];
  if (!code)
    return nil;
  if (!images[code]) {
    NSString *file = [NSBundle.mainBundle pathForResource:code ofType:@"png" inDirectory:@"Providers"];
    UIImage *logo = file ? [UIImage imageWithContentsOfFile:file] : nil;
    UIColor *tint = [code isEqual:@"nfx"] ? ink(0xe50914) : UIColor.whiteColor;
    if (logo)
      images[code] = [logo imageWithTintColor:tint renderingMode:UIImageRenderingModeAlwaysOriginal];
  }
  return images[code];
}
// Only request art for visible broadcasts. A missing image must never block the guide.
static UIImage *broadcastImage(NSString *url) {
  if (!url.length)
    return nil;
  static NSCache *cache;
  static NSMutableSet *pending;
  if (!cache) {
    cache = [NSCache new];
    cache.totalCostLimit = 20 * 1024 * 1024;
    pending = [NSMutableSet set];
  }
  id hit = [cache objectForKey:url];
  if (hit)
    return hit == NSNull.null ? nil : hit;
  if (pending.count < 8 && ![pending containsObject:url]) {
    [pending addObject:url];
    download([NSURL URLWithString:url], 10, ^(NSData *data) {
      [pending removeObject:url];
      UIImage *photo = data.length ? [UIImage imageWithData:data] : nil;
      if (photo)
        photo = [photo imageByPreparingThumbnailOfSize:CGSizeMake(1080, 860)] ?: photo;
      [cache setObject:photo ?: NSNull.null forKey:url cost:photo ? photo.size.width * photo.size.height * 4 : 4096];
    });
  }
  return nil;
}
static void liveText(NSString *text, CGRect rect, CGFloat size, UIFontWeight weight, UIColor *color) {
  NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
  style.lineBreakMode = rect.size.height >= 2.4 * size ? NSLineBreakByWordWrapping : NSLineBreakByTruncatingTail;
  [text drawWithRect:rect
             options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine
          attributes:@{
            NSParagraphStyleAttributeName : style,
            NSFontAttributeName : [UIFont systemFontOfSize:size weight:weight],
            NSForegroundColorAttributeName : color
          }
             context:nil];
}
static void pill(CGRect rect, UIColor *color) {
  [color setFill];
  [[UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:rect.size.height / 2] fill];
}
static NSArray *guideFields(NSDictionary *it, BOOL hero, NSUInteger index, NSUInteger total) {
  NSString *station = it[@"station"] ?: it[@"group"] ?: @"";
  NSString *time = airtime(it);
  if ([it[@"sport"] boolValue] && hero)
    time = [time stringByReplacingOccurrencesOfString:@"EN DIRECTO" withString:@"EN ANTENA"];
  NSString *heading = !hero             ? [time stringByReplacingOccurrencesOfString:@"EN DIRECTO" withString:@"AHORA"]
                      : !it[@"sources"] ? @"TV EN DIRECTO"
                      : !it[@"start"]   ? station
                                        : [NSString stringWithFormat:@"%@    ·    %@", station, time];
  if (it[@"aceIDs"]) heading = it[@"group"];
  if (it[@"fixture"] && hero)
    heading = [NSString stringWithFormat:@"%@   ·   %@", it[@"fixture"], time];
  NSString *detail = hero ? ([it[@"description"] length] ? it[@"description"] : it[@"next"] ?: @"")
                          : it[@"station"] ?: it[@"next"] ?: @"Ver canal";
  if (hero && it[@"aceIDs"]) detail = @"Canal P2P · La disponibilidad depende de la emisión.";
  if (hero && it[@"fixture"])
    detail = [NSString stringWithFormat:@"%@   ·   %@", station, it[@"description"]];
  double duration = it[@"start"] && it[@"end"] ? [it[@"end"] timeIntervalSinceDate:it[@"start"]] : 0;
  double progress =
      [it[@"live"] boolValue] && duration > 0 ? MIN(1, MAX(0, -[it[@"start"] timeIntervalSinceNow] / duration)) : -1;
  NSString *remaining =
      progress < 0
          ? @""
          : [NSString stringWithFormat:@"Quedan %ld min", (long)MAX(0, ceil([it[@"end"] timeIntervalSinceNow] / 60))];
  return @[
    hero ? @"1" : @"0", (it[@"fixture"] && ![it[@"started"] boolValue]) || [it[@"start"] timeIntervalSinceNow] > 0 ? @"2" : (it[@"sources"] || it[@"aceIDs"] || it[@"fixture"]) ? @"1" : @"0", [it[@"sport"] boolValue] ? @"1" : @"0", @(progress).stringValue,
    heading, it[@"name"] ?: @"", detail, remaining, @(index).stringValue, @(total).stringValue,
    it[@"fixture"] ?: @"", it[@"homeBadge"] ?: @"", it[@"awayBadge"] ?: @"",
    it[@"key"] ?: ((!it[@"start"] && [it[@"group"] isEqual:@"Deportivos"]) ? it[@"id"] : @""),
    [it[@"confirmed"] boolValue] ? @"1" : @"0"
  ];
}
static UIImage *broadcast(CGSize size, NSDictionary *it, UIImage *photo, BOOL hero) {
  UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
  format.scale = 1;
  return [[[UIGraphicsImageRenderer alloc]
      initWithSize:size
            format:format] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
    CGFloat w = size.width, h = size.height;
    CGRect bounds = (CGRect){CGPointZero, size};
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:hero ? 32 : 22];
    [path addClip];
    BOOL sport = [it[@"sport"] boolValue];
    UIColor *base = ink(sport ? 0x092b2b : 0x151d31);
    [base setFill];
    UIRectFill(bounds);
    CGFloat artW = hero ? 1010 : 135;
    if (photo) {
      // XMLTV often supplies portrait covers. Keep the subject in the visible part of the banner.
      if (hero && photo.size.height > photo.size.width) artW = 590;
      CGFloat k = MAX(artW / photo.size.width, h / photo.size.height);
      CGSize scaled = CGSizeMake(photo.size.width * k, photo.size.height * k);
      [photo drawInRect:CGRectMake(w - (scaled.width + artW) / 2, (h - scaled.height) * .5, scaled.width,
                                   scaled.height)];
    } else {
      // Missing programme art: identify the broadcaster even if the EPG has no picture.
      NSString *station = it[@"station"] ?: it[@"name"] ?: @"";
      CGFloat hue = fmod(([station hash] % 360) / 360. + .55, 1);
      UIColor *tint = [UIColor colorWithHue:hue saturation:.76 brightness:.86 alpha:1];
      CGContextRef c = ctx.CGContext;
      CGContextSaveGState(c);
      CGRect panel = CGRectMake(w - artW, 0, artW, h);
      CGContextClipToRect(c, panel);
      [tint setFill];
      UIRectFill(panel);
      for (int j = 0; j < 5; j++) {
        [[UIColor colorWithWhite:j % 2 ? 1 : 0 alpha:.12] setStroke];
        CGFloat radius = artW * (.18 + .16 * j);
        CGContextSetLineWidth(c, artW * .14);
        CGContextStrokeEllipseInRect(c, CGRectMake(w - .15 * artW - radius, .16 * h - radius, 2 * radius, 2 * radius));
      }
      CGContextRestoreGState(c);
      if (it[@"fixture"]) station = it[@"fixture"];
      if (station.length && (it[@"sources"] || it[@"aceIDs"] || it[@"fixture"])) {
        NSString *mark = [station stringByReplacingOccurrencesOfString:@"Teledeporte" withString:@"tdp"];
        if (!hero && mark.length > 6) {
          NSArray *words = [mark componentsSeparatedByString:@" "];
          NSMutableString *shortName = [NSMutableString string];
          for (NSString *word in words)
            if (word.length && shortName.length < 3)
              [shortName appendString:[word substringWithRange:[word rangeOfComposedCharacterSequenceAtIndex:0]]];
          mark = words.count == 1 ? [mark substringToIndex:NSMaxRange([mark rangeOfComposedCharacterSequenceAtIndex:1])]
                                  : shortName.uppercaseString;
        }
        CGFloat fs = hero ? 124 : 41, limit = hero ? 590 : 100;
        UIFont *font;
        CGSize textSize;
        do {
          font = [UIFont systemFontOfSize:fs weight:UIFontWeightHeavy];
          textSize = [mark sizeWithAttributes:@{NSFontAttributeName : font}];
          fs -= 2;
        } while (textSize.width > limit && fs > 16);
        CGFloat left = w - artW * (hero ? .357 : .426) - textSize.width / 2;
        [mark drawAtPoint:CGPointMake(left, (h - textSize.height) / 2)
            withAttributes:@{NSFontAttributeName : font, NSForegroundColorAttributeName : UIColor.whiteColor}];
      }
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[
      (id)base.CGColor, (id)[base colorWithAlphaComponent:hero ? .85 : .38].CGColor,
      (id)[base colorWithAlphaComponent:.04].CGColor
    ];
    CGFloat stops[] = {0, .33, 1};
    CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, stops);
    CGContextDrawLinearGradient(ctx.CGContext, gradient, CGPointMake(w - artW - 45, 0),
                                CGPointMake(w - artW * (hero ? .32 : .56), 0),
                                kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
  }];
}

static UIImage *tile(CGSize size, NSDictionary *item, BOOL focused) {
  return [[[UIGraphicsImageRenderer alloc] initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
    CGRect rect = (CGRect){CGPointZero, size};
    [[UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:19] addClip];
    BOOL filter = item[@"action"] != nil;
    [ink(filter ? (focused ? 0xf3f3f5 : 0x28282c) : ([item[@"bg"] unsignedIntValue] ?: 0x1e1e22)) setFill];
    UIRectFill(rect);
    if (item[@"code"]) {
      NSString *code = item[@"code"];
      if ([code isEqual:@"atp"] || [code isEqual:@"hbm"]) {
        UIImage *icon = [UIImage imageNamed:[@"Providers/" stringByAppendingFormat:@"%@.jpg", code]];
        if (icon) {
          // Keep the full-colour mark at its natural aspect. Extend only
          // the empty margins of the square App Store artwork to fill 5:3.
          CGFloat side = size.height * ([code isEqual:@"atp"] ? 1.43 : 1.34);
          CGFloat margin = .07 * side;
          CGFloat start = (size.width - side) / 2;
          CGFloat y = (size.height - side) / 2;
          CGContextSaveGState(ctx.CGContext);
          CGContextClipToRect(ctx.CGContext, CGRectMake(start + margin, 0, side - 2 * margin, size.height));
          [icon drawInRect:CGRectMake(start, y, side, side)];
          CGContextRestoreGState(ctx.CGContext);
          for (int i = 0; i < 2; ++i) {
            CGFloat pos = (i ? .93 : .07) * icon.size.width;
            CGImageRef line =
                CGImageCreateWithImageInRect(icon.CGImage, CGRectMake(floor(pos), 0, 1, icon.size.height));
            if (line) {
              [[UIImage imageWithCGImage:line]
                  drawInRect:CGRectMake(i ? size.width - start - margin - 1 : 0, y, start + margin + 1, side)];
              CGImageRelease(line);
            }
          }
          return;
        }
      }
      if ([code isEqual:@"dnp"]) {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        NSArray *colors = @[
          (id)ink(0x67eff5).CGColor, (id)ink(0x099fb4).CGColor, (id)ink(0x074f66).CGColor, (id)ink(0x042337).CGColor
        ];
        CGFloat stops[] = {0, .28, .62, 1};
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, stops);
        CGContextSaveGState(ctx.CGContext);
        CGContextScaleCTM(ctx.CGContext, 2.2, 1);
        CGPoint light = CGPointMake(0, size.height * 1.12);
        CGContextDrawRadialGradient(ctx.CGContext, gradient, light, 0, light, size.height * 1.25,
                                    kCGGradientDrawsAfterEndLocation);
        CGContextRestoreGState(ctx.CGContext);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
      }
      UIImage *logo = brand(item);
      if (logo) {
        CGFloat width = [code isEqual:@"amp"] ? .68 : .79;
        CGFloat factor = MIN(width * size.width / logo.size.width, .74 * size.height / logo.size.height);
        CGFloat w = logo.size.width * factor, h = logo.size.height * factor;
        [logo drawInRect:CGRectMake((size.width - w) / 2, (size.height - h) / 2, w, h)];
        return;
      }
    }
    if ([item[@"chosen"] boolValue]) {
      pill(CGRectMake(size.width / 2 - 26, size.height - 10, 52, 5), focused ? ink(0x235ac0) : ink(0x91bdff));
    }
    NSString *name = item[@"name"];
    UIFont *font = [UIFont systemFontOfSize:26 weight:UIFontWeightSemibold];
    CGFloat width = [name sizeWithAttributes:@{NSFontAttributeName : font}].width;
    liveText(name, CGRectMake((size.width - width) / 2, (size.height - 34) / 2, width + 5, 36), 26,
             UIFontWeightSemibold, focused ? UIColor.blackColor : UIColor.whiteColor);
  }];
}

// Diagnostics are local to this run. Never log the URL or content identifier.
static NSCache *signalHistory(void) {
  static NSCache *cache;
  if (!cache) { cache = [NSCache new]; cache.countLimit = 256; }
  return cache;
}
static void signalResult(id key, NSString *result) {
  if (key) [signalHistory() setObject:result forKey:key];
}
static void chooseSignal(NSDictionary *channel, NSDictionary *game, void (^automatic)(void));

#if MPGC_OUTPACE
extern void *mpgc_ace_start(const char *, const char *);
extern int mpgc_ace_status(void *);
extern void mpgc_ace_stop(void *);
static void *aceHandle;
static NSString *aceKey;
static BOOL acePlaying;
static __weak UIAlertController *aceProgress;

static NSMutableArray<NSString *> *aceQueue;
static NSString *aceTitle;
static NSUInteger aceRevision;
static BOOL aceAuto, aceRetry, aceInternational, aceDelayed, aceFrozen;
static NSString *runningID;
static double acePlayed;
static MPGCLiveRecovery *recovery(void) {
  static MPGCLiveRecovery *policy;
  if (!policy) policy = [MPGCLiveRecovery new];
  return policy;
}
static NSArray *numberedIDs;
static void recordAce(NSString *cid, NSString *result) {
  if (!cid) return;
  signalResult(cid, result);
  NSUInteger i = [numberedIDs indexOfObject:cid];
  if (numberedIDs && i != NSNotFound)
    fprintf(stderr, "[live-tv] %s #%lu %s\n", aceTitle.UTF8String, (unsigned long)i + 1, result.UTF8String);
}
static NSString *aceFixture, *lastFixture, *lastSource;
static NSMutableSet *skippedSources;
static double lastSelected;
static NSString *fixtureKey(NSDictionary *game) {
  return [NSString stringWithFormat:@"%@/%@",game[@"id"],game[@"start"]];
}
static void queueMatch(NSDictionary *game, NSArray *ids) {
  aceFixture = fixtureKey(game);
  numberedIDs = [ids copy];
  aceQueue = [recovery() automaticQueue:ids now:app_now()];
  if ([aceFixture isEqual:lastFixture] && app_now() - lastSelected < 4 * 3600)
    [aceQueue removeObjectsInArray:skippedSources.allObjects ?: @[]];
  else
    skippedSources = [NSMutableSet set];
  if (!aceQueue.count && ids.count) {
    [skippedSources removeAllObjects];
    lastSource = nil;
  }
}
static double aceLastTime, aceMovedAt;

static double aceGrace;
#define ACE_SLOTS 3
static NSString *pendingID[ACE_SLOTS];
static void *pendingAce[ACE_SLOTS];
static NSString *pendingKey[ACE_SLOTS];
static double pendingSince[ACE_SLOTS];

static void clearProbes(void) {
  for (int i = 0; i < ACE_SLOTS; ++i) {
    if (pendingAce[i])
      mpgc_ace_stop(pendingAce[i]);
    pendingAce[i] = NULL;
    pendingKey[i] = pendingID[i] = nil;
  }
  aceQueue = nil;
  aceGrace = 0;
}
static void stopAce(void) {
  ++aceRevision;
  clearProbes();
  if (aceHandle)
    mpgc_ace_stop(aceHandle);
  aceHandle = NULL;
  aceInternational = acePlaying = aceAuto = aceRetry = NO;
  aceKey = aceTitle = aceFixture = nil;
  aceDelayed = aceFrozen = NO;
  runningID = nil;
  [recovery() reset];
  numberedIDs = nil;
  [aceProgress dismissViewControllerAnimated:NO completion:nil];
  aceProgress = nil;
}

static void showAceProgress(NSString *text) {
  UIAlertController *progress = [UIAlertController alertControllerWithTitle:aceTitle
      message:text preferredStyle:UIAlertControllerStyleAlert];
  aceProgress = progress;
  [progress addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
    aceProgress = nil;
    stopAce();
  }]];
  [mp_presenter() presentViewController:progress animated:YES completion:nil];
}

static void startFixture(NSDictionary *game) {
  stopAce();
  aceAuto = YES;
  aceTitle = game[@"name"];
  NSUInteger rev = aceRevision;
  showAceProgress(@"Consultando los canales de España…\nLa reproducción P2P comparte tu IP con otros pares.");
  BOOL cup = [game[@"fixture"] isEqual:@"Champions"];
  BOOL copa = [game[@"fixture"] isEqual:@"Copa del Rey"];
  NSString *url = [@"https://www.futbolenlatv.es/competicion/" stringByAppendingString:copa ? @"copa-del-rey" : cup ? @"liga-campeones" : @"la-liga"];
  NSArray *feeds = [NSArray arrayWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"MatchSources" ofType:@"plist"]];
  NSMutableArray *urls = [NSMutableArray arrayWithObject:url];
  for (NSString *feed in feeds)
    if ([feed isKindOfClass:NSString.class] && [feed hasPrefix:@"https://"] && urls.count < 7)
      [urls addObject:feed];
  NSMutableArray *results = [NSMutableArray array];
  for (NSUInteger i = 0; i < urls.count; ++i)
    [results addObject:@""];
  __block NSUInteger left = urls.count;
  for (NSUInteger i = 0; i < urls.count; ++i) {
    download([NSURL URLWithString:urls[i]], 6, ^(NSData *data) {
      if (rev != aceRevision)
        return;
      if (data.length && data.length <= 3000000)
        results[i] = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
      if (--left)
        return;
      dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *keys = MPGCMatchChannels(game, results.firstObject);
        NSArray *lists = [results subarrayWithRange:NSMakeRange(1, results.count-1)];
        NSArray *ids = keys.count ? MPGCAceIDs(lists, keys) : @[];
        NSMutableDictionary *qualities = [NSMutableDictionary dictionary];
        if (game[@"manual"])
          for (NSDictionary *ch in MPGCOperatorChannels(lists))
            if ([keys containsObject:ch[@"key"]]) [qualities addEntriesFromDictionary:ch[@"qualities"]];
        dispatch_async(dispatch_get_main_queue(), ^{
          if (rev != aceRevision)
            return;
          if (!ids.count) {
            stopAce();
            toast(keys.count ? "Sin fuentes para este canal." : "No se ha podido confirmar el canal de este partido.", 4500, NULL);
            return;
          }
          if (game[@"manual"]) {
            NSMutableDictionary *copy = [game mutableCopy];
            [copy removeObjectForKey:@"manual"];
            UIAlertController *progress = aceProgress;
            aceProgress = nil;
            stopAce();
            [progress dismissViewControllerAnimated:YES completion:^{
              if (onGuide() && !app_away())
                chooseSignal(@{@"name":game[@"station"], @"aceIDs":ids, @"qualities":qualities}, copy, ^{
                  startFixture(copy);
                });
            }];
            return;
          }
          queueMatch(game, ids);
          aceProgress.message = [NSString stringWithFormat:@"%@ · %lu señales disponibles", game[@"station"], (unsigned long)aceQueue.count];
        });
      });
    });
  }
}

static void raceAce(void) {
  int active = 0, best = -1, top = 0;
  double now = app_now();
  for (int i = 0; i < ACE_SLOTS; ++i) {
    int status = pendingAce[i] ? mpgc_ace_status(pendingAce[i]) : -1;
    if (status == -2) aceFrozen = YES;
    BOOL delayed = aceFixture && status > 0 && (status & (1 << 24));
    if (delayed) {
      aceDelayed = YES;
      status = -1;
    }
    int language = status > 0 ? (status >> 16) & 255 : 0;
    if (aceInternational && status > 0 && !language) language = 1;
    if (pendingAce[i] && (status < 0 || (status > 0 && !language) ||
        (!status && now - pendingSince[i] > 52))) {
      recordAce(pendingID[i], delayed ? @"Atrasada" : status == -2 ? @"Sin avance" : status < 0 ? @"Sin conexión" :
                status > 0 ? @"Otro idioma" : @"Tiempo agotado");
      if (!delayed && status <= 0) [recovery() record:pendingID[i] playing:NO now:now];
      mpgc_ace_stop(pendingAce[i]);
      pendingAce[i] = NULL;
      status = -1;
    }
    while (!pendingAce[i] && aceQueue.count) {
      NSString *cid = aceQueue.firstObject;
      [aceQueue removeObjectAtIndex:0];
      pendingKey[i] = [NSUUID.UUID.UUIDString stringByReplacingOccurrencesOfString:@"-" withString:@""];
      pendingID[i] = cid;
      pendingSince[i] = now;
      pendingAce[i] = mpgc_ace_start(cid.UTF8String, pendingKey[i].UTF8String);
      if (!pendingAce[i]) recordAce(cid, @"Error al iniciar");
    }
    if (pendingAce[i])
      ++active;
    if (status > 0 && language > top) {
      top = language;
      best = i;
    }
  }
  if (!active) {
    if (aceRetry)
      player_close();
    const char *why = aceDelayed ? "Se descartó una señal atrasada y no hay otra compatible." :
                      aceFrozen ? "La emisión no avanza y no hay otra señal disponible." :
                      (aceFixture && !lastSource) ? "No quedan alternativas. Pulsa de nuevo para reiniciar." :
                      "Ninguna señal ha entregado vídeo y audio compatibles. Prueba más tarde.";
    stopAce();
    toast(why, 5000, NULL);
    return;
  }
  if (best < 0)
    return;
  if (!aceGrace)
    aceGrace = now + 3;
  if (top < 2 && active > 1 && now < aceGrace)
    return;
  // Preserve the untested tail. Only sustained playback earns a bounded retry.
  NSMutableArray *rest = [NSMutableArray array];
  for (int i = 0; i < ACE_SLOTS; ++i)
    if (i != best && pendingAce[i] && pendingID[i])
      [rest addObject:pendingID[i]];
  [rest addObjectsFromArray:aceQueue];
  if (aceFixture) {
    lastFixture = aceFixture;
    lastSource = pendingID[best];
    lastSelected = app_now();
  }
  runningID = pendingID[best];
  recordAce(runningID, @"Conectó");
  aceHandle = pendingAce[best];
  pendingAce[best] = NULL;
  aceKey = pendingKey[best];
  clearProbes();
  aceQueue = rest;
}


static void startAce(NSString *input) {
  NSString *cid = [input.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if ([cid hasPrefix:@"acestream://"])
    cid = [cid substringFromIndex:12];
  if (cid.length != 40 || [cid rangeOfCharacterFromSet:
        [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"].invertedSet].location != NSNotFound) {
    toast("Se necesita un identificador de 40 caracteres hexadecimales.", 4000, NULL);
    return;
  }
  stopAce();
  aceKey = [NSUUID.UUID.UUIDString stringByReplacingOccurrencesOfString:@"-" withString:@""];
  aceHandle = mpgc_ace_start(cid.UTF8String, aceKey.UTF8String);
  if (!aceHandle) {
    toast("No se pudo iniciar Outpace.", 3000, NULL);
    return;
  }
  aceTitle = @"Ace Stream";
  showAceProgress(@"Buscando la señal P2P…");
}

static void promptAce(void) {
  UIAlertController *panel = [UIAlertController alertControllerWithTitle:@"Abrir Ace Stream"
      message:@"Introduce el ID de una emisión autorizada. Outpace es experimental. Otros participantes pueden ver tu dirección IP."
      preferredStyle:UIAlertControllerStyleAlert];
  [panel addTextFieldWithConfigurationHandler:^(UITextField *field) {
    field.placeholder = @"acestream://… o ID";
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
  }];
  __weak UIAlertController *weakPanel = panel;
  [panel addAction:[UIAlertAction actionWithTitle:@"Reproducir" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
    NSString *input = weakPanel.textFields.firstObject.text;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 450 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
      if (onGuide() && !app_away() && !mp_presenter().presentedViewController)
        startAce(input);
    });
  }]];
  [panel addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
  [mp_presenter() presentViewController:panel animated:YES completion:nil];
}

static void tickAce(void) {
  if (!aceHandle && !aceAuto)
    return;
  if (app_away() || (acePlaying ? !player_open() : !onGuide())) {
    stopAce();
    return;
  }
  if (aceProgress.isBeingPresented)
    return;
  if (acePlaying && !aceRetry) {
    if (!aceAuto)
      return;
    double clock = video_reported_time();
    BOOL paused = video_pause_intent() || player_paused();
    if (paused || clock > aceLastTime + .1) {
      // Ignore initial MPEG timestamps, seeks and paused time.
      if (!paused && aceLastTime >= 0 && acePlayed < 20) {
        acePlayed += MIN(clock - aceLastTime, MIN(1.0, MAX(0.0, app_now() - aceMovedAt)));
        if (acePlayed >= 20) {
          [recovery() record:runningID playing:YES now:app_now()];
          recordAce(runningID, @"Reprodujo vídeo");
        }
      }
      aceLastTime = clock;
      aceMovedAt = app_now();
      return;
    }
    if (app_now() - aceMovedAt < (aceLastTime > 0 ? 10 : 20))
      return;
    recordAce(runningID, @"Se cortó");
    [recovery() record:runningID playing:NO now:app_now()];
    BOOL reconnect = [recovery() retry:runningID afterPlayback:acePlayed queue:aceQueue];
    if (!aceQueue.count) {
      player_close();
      stopAce();
      toast("Se ha perdido la señal y no hay más alternativas.", 4000, NULL);
      return;
    }
    mpgc_ace_stop(aceHandle);
    aceHandle = NULL;
    aceRetry = YES;
    toast(reconnect ? "Se ha interrumpido la señal. Reconectando…" :
          "Se ha interrumpido la señal. Buscando otra emisión…", 4000, NULL);
  }
  if (!aceHandle && aceQueue)
    raceAce();
  if (!aceHandle)
    return;
  int status = mpgc_ace_status(aceHandle);
  int port = status < 0 ? -1 : status & 0xffff;
  if (port < 0) {
    stopAce();
    toast(status == -2 ? "La señal tiene vídeo, pero la emisión no avanza." : "No se encontró una señal disponible para ese ID.", 4500, NULL);
  } else if (port > 0) {
    [aceProgress dismissViewControllerAnimated:NO completion:nil];
    aceProgress = nil;
    Stream stream = {0};
    snprintf(stream.url, sizeof stream.url, "http://127.0.0.1:%d/%s.ts", port, aceKey.UTF8String);
    snprintf(stream.title, sizeof stream.title, "%s", aceTitle.UTF8String);
    snprintf(stream.name, sizeof stream.name, "Outpace");
    acePlayed = 0;
    aceLastTime = -1;
    aceMovedAt = app_now();
    aceRetry = NO;
    acePlaying = YES;
    app_play(&stream, "tv", "mpgc-live", "mpgc-live", 1);
  }
}
#endif


@interface MPCatalog : NSObject {
@public
  NSArray *_rows, *_movies, *_shows, *_events;
  NSDictionary *_provider;
  NSMutableDictionary *_cache;
  MPGCGuide *_guide;
  NSDate *_guideTime, *_fixturesTime;
  NSArray *_scores, *_otherFootball, *_basketball;
  NSDate *_listingsTime;
  NSArray *_operators;
  NSDate *_operatorsTime;
  BOOL _loadingOperators;
  NSArray *_liga, *_uefa, *_sportHD, *_copa;
  BOOL _loadingFixtures;
  BOOL _live, _busy, _dirty;
  NSString *_kind, *_query, *_genre, *_order;
  NSUInteger _revision;
  NSCache *_tiles;
  // Keep the visible live tiles alive across cache eviction. A transient image miss must not swap back to a
  // placeholder, or restart UIKit animations, on every render pass.
  NSMutableDictionary *_visible, *_previous;
  NSInteger _visibleMinute;
  NSArray *_featured;
  NSUInteger _featureIndex;
  double _rotateAt;
  NSDate *_builtAt;
}
- (void)rebuild;
- (void)open:(NSDictionary *)provider live:(BOOL)live;
@end
@implementation MPCatalog
- (instancetype)init {
  if ((self = [super init])) {
    _cache = [NSMutableDictionary dictionary];
    _tiles = [NSCache new];
    _tiles.totalCostLimit = 32 * 1024 * 1024;
  }
  return self;
}
- (void)menu:(NSString *)title choices:(NSArray *)choices select:(void (^)(NSString *))select {
  MPSheetController *panel = [MPSheetController new];
  panel.modalPresentationStyle = UIModalPresentationOverFullScreen;
  panel.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
  __weak MPSheetController *weakPanel = panel;
  [panel display:title
        subtitle:@""
         choices:[choices arrayByAddingObject:@"Cancelar"]
            menu:YES
         initial:0
          choose:^(int32_t i) {
            [weakPanel dismissViewControllerAnimated:YES
                                          completion:^{
                                            if (i >= 0 && i < choices.count)
                                              select(choices[i]);
                                          }];
          }];
  [mp_presenter() presentViewController:panel animated:YES completion:nil];
}
static void fillItem(NSDictionary *it, Item *out) {
#define COPY_FIELD(field) snprintf(out->field, sizeof out->field, "%s", [it[@ #field] UTF8String] ?: "")
  COPY_FIELD(id);
  COPY_FIELD(type);
  COPY_FIELD(name);
  COPY_FIELD(poster);
  COPY_FIELD(background);
  COPY_FIELD(description);
#undef COPY_FIELD
}
- (void)query {
  NSString *title = _live ? @"Buscar programa o canal" : [@"Buscar en " stringByAppendingString:_provider[@"name"]];
  if (_kind.length)
    title = [title stringByAppendingFormat:@" · %@", _kind];
  if (_genre.length)
    title = [title stringByAppendingFormat:@" · %@", _genre];
  __block NSArray *snapshot = nil, *matches = nil;
  mp_find(
      title, _query,
      ^NSArray *(NSString *q) {
        if (snapshot == self->_rows && [q isEqual:self->_query] && matches)
          return matches;
        snapshot = self->_rows;
        self->_query = q;
        NSMutableArray *items = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        for (NSDictionary *row in self->_rows) {
          if ([row[@"kind"] isEqual:@"filter"])
            continue;
          for (NSDictionary *it in row[@"items"]) {
            id key = self->_live ? @[ it[@"id"], it[@"start"] ?: NSNull.null ] : it[@"id"];
            if ([seen containsObject:key])
              continue;
            [seen addObject:key];
            [items addObject:it];
          }
        }
        matches = MPGCFilter(items, q, nil, nil);
        return matches;
      },
      ^(NSDictionary *it) {
        if (it[@"sources"] || it[@"aceIDs"] || it[@"fixture"]) {
          if (!self->_busy)
            [self play:it];
        } else {
          Item item = {0};
          fillItem(it, &item);
          app_open_item(&item);
        }
      });
}
- (void)loadOperators:(BOOL)force {
#if MPGC_OUTPACE
  if (_loadingOperators || (!force && _operatorsTime && [_operatorsTime timeIntervalSinceNow] > -600)) return;
  NSString *path = [NSBundle.mainBundle pathForResource:@"MatchSources" ofType:@"plist"];
  if (!path) return;
  NSMutableArray *feeds = [NSMutableArray array];
  for (id feed in [NSArray arrayWithContentsOfFile:path])
    if ([feed isKindOfClass:NSString.class] && [feed hasPrefix:@"https://"] && feeds.count < 6)
      [feeds addObject:feed];
  if (!feeds.count) return;
  _loadingOperators = YES;
  __block NSUInteger left = feeds.count;
  NSMutableArray *lists = [NSMutableArray arrayWithArray:feeds];
  [feeds enumerateObjectsUsingBlock:^(NSString *url, NSUInteger i, BOOL *stop) {
    download([NSURL URLWithString:url], 8, ^(NSData *data) {
      lists[i] = data.length && data.length <= 1500000 ? [[NSString alloc] initWithData:data encoding:4] ?: @"" : @"";
      if (--left) return;
      dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *channels = MPGCOperatorChannels(lists);
        dispatch_async(dispatch_get_main_queue(), ^{
          self->_loadingOperators = NO;
          self->_operatorsTime = NSDate.date;
          if (!channels.count && self->_operators.count) return;
          self->_operators = channels;
          if (self->_live) [self rebuild];
        });
      });
    });
  }];
#endif
}
- (void)fixtures:(BOOL)force {
  if (_loadingFixtures || (!force && [_fixturesTime timeIntervalSinceNow] < 0 && [_fixturesTime timeIntervalSinceNow] > -75))
    return;
  _loadingFixtures = YES;
  NSDateFormatter *utc = [NSDateFormatter new];
  utc.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  utc.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
  utc.dateFormat = @"yyyy-MM-dd";
  NSString *url = [NSString stringWithFormat:@"https://match.uefa.com/v5/matches?competitionId=1&fromDate=%@&toDate=%@&limit=100&offset=0",
      [utc stringFromDate:[NSDate dateWithTimeIntervalSinceNow:-10800]],
      [utc stringFromDate:[NSDate dateWithTimeIntervalSinceNow:45 * 86400]]];
  NSMutableArray *scores = [NSMutableArray array];
  void (^finish)(void) = ^{
    self->_scores = scores;
    self->_fixturesTime = [NSDate date];
    self->_loadingFixtures = NO;
    if ([self->_kind isEqual:@"Deportes"] || !self->_kind)
      [self rebuild];
  };
  NSArray *urls = @[@"https://www.laliga.com/iframes/external-consumer-broadcast", url,
                    @"https://www.futbolenlatv.es/competicion/copa-del-rey",
                    @"https://site.api.espn.com/apis/site/v2/sports/soccer/all/scoreboard?limit=300",
                    @"https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard",
                    @"https://site.api.espn.com/apis/site/v2/sports/racing/f1/scoreboard",
                    @"https://site.api.espn.com/apis/site/v2/sports/soccer/esp.copa_del_rey/scoreboard"];
  if (!_listingsTime || [_listingsTime timeIntervalSinceNow] < -1800) {
    _listingsTime = NSDate.date;
    urls = [urls arrayByAddingObjectsFromArray:@[@"https://www.futbolenlatv.es/", @"https://www.futbolenlatv.es/deporte/baloncesto"]];
  }
  __block NSUInteger remaining = urls.count;
  for (int i = 0; i < urls.count; i++) {
    download([NSURL URLWithString:urls[i]], 6, ^(NSData *data) {
      dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *items = i >= 7 ? MPGCStationGuide(data, i == 7 ? @"Fútbol" : @"Baloncesto") :
                         i >= 3 ? MPGCScoreboard(data, i == 5 ? @"f1" : @"teams") : i == 2 ? MPGCCopa(data) : MPGCFixtures(data, i);
        dispatch_async(dispatch_get_main_queue(), ^{
          if (i == 7) self->_otherFootball = items;
          else if (i == 8) self->_basketball = items;
          else if (i >= 3) [scores addObjectsFromArray:items];
          else if (i == 2) {
            if (data.length || !self->_copa) self->_copa = items;
          } else if (i) self->_uefa = items;
          else self->_liga = items;
          if (--remaining)
            return;
          self->_sportHD = nil;
          if (self->_liga.count && self->_uefa.count)
            finish();
          else
            download([NSURL URLWithString:@"https://tvsport.guide/proxy.php?source=index"], 5, ^(NSData *backup) {
              self->_sportHD = MPGCFixtures(backup, 2);
              finish();
            });
        });
      });
    });
  }
}
- (void)navigate:(NSString *)action {
  if (_busy)
    return;
  if (_live && [action isEqual:@"Más"]) {
    NSMutableArray *options = [@[@"Categorías", @"Actualizar"] mutableCopy];
#if MPGC_OUTPACE
    [options addObject:@"Abrir enlace Ace Stream"];
#endif
    [self menu:@"TV en directo" choices:options select:^(NSString *choice) {
#if MPGC_OUTPACE
      if ([choice isEqual:@"Abrir enlace Ace Stream"]) {
        promptAce();
        return;
      }
#endif
      [self navigate:choice];
    }];
    return;
  }
  if ([action isEqual:@"Actualizar"]) {
    [_cache removeAllObjects];
    _guide = nil;
    if (_live) {
      [self loadOperators:YES];
      [self fixtures:YES];
      [self rebuild];
      [self loadGuide:++_revision];
    } else {
      [self open:_provider live:NO];
    }
    return;
  }
  if (_provider || _live) {
    if ([action isEqual:@"Buscar"]) {
      [self query];
      return;
    }
    if ([action isEqual:@"Géneros"] || [action isEqual:@"Categorías"]) {
      NSMutableSet *genres = [NSMutableSet set];
      if (_live) {
        for (NSDictionary *ch in [(_guide.channels ?: @[]) arrayByAddingObjectsFromArray:_operators ?: @[]])
          if ([ch[@"group"] length])
            [genres addObject:ch[@"group"]];
      } else {
        for (NSDictionary *it in [_movies arrayByAddingObjectsFromArray:_shows])
          [genres addObjectsFromArray:it[@"genres"]];
      }
      NSArray *sorted = [genres.allObjects sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
      [self menu:action
          choices:[@[ @"Todos" ] arrayByAddingObjectsFromArray:sorted]
           select:^(NSString *g) {
             if (self->_live) self->_kind = @"Canales";
             self->_genre = [g isEqual:@"Todos"] ? nil : g;
             [self rebuild];
           }];
      return;
    }
    if ([action isEqual:@"Ordenar"]) {
      [self menu:@"Ordenar por"
          choices:@[ @"Popularidad", @"Estreno", @"Valoración", @"Título" ]
           select:^(NSString *o) {
             self->_order = o;
             [self rebuild];
           }];
      return;
    }
    if ([action isEqual:@"Todo"] || [action isEqual:@"Mis canales"])
      _kind = _query = _genre = _order = nil;
    if (_live)
      _genre = nil;
    if (![action isEqual:@"Todo"])
      _kind = action;
    [self rebuild];
  }
}
- (void)rebuild {
  NSMutableArray *rows = [NSMutableArray array];
  void (^add)(NSString *, NSString *, NSArray *) = ^(NSString *name, NSString *kind, NSArray *items) {
    if (items.count)
      [rows addObject:@{@"name" : name, @"kind" : kind, @"items" : items}];
  };
  NSMutableArray *status = [NSMutableArray array];
  if (_live) {
    [status addObject:@"TV en directo"];
    NSDate *now = [NSDate date];
    _builtAt = now;
    _events = [_guide eventsAt:now];
    BOOL sports = [_kind isEqual:@"Deportes"];
    BOOL channelsOnly = [_kind isEqual:@"Canales"];
    NSArray *sportsRows = nil;
    if (sports || !_kind) {
      NSArray *domestic = [(_liga ?: @[]) arrayByAddingObjectsFromArray:_copa ?: @[]];
      NSArray *scores = [_fixturesTime timeIntervalSinceNow] < -150 ? @[] : _scores;
      NSArray *games = MPGCVerifiedGames(MPGCUpcoming(domestic, _uefa, _sportHD, now), scores);
      NSArray *listings = [(_otherFootball ?: @[]) arrayByAddingObjectsFromArray:_basketball ?: @[]];
      NSArray *stations = [(_guide.channels ?: @[]) arrayByAddingObjectsFromArray:_operators ?: @[]];
      games = [games arrayByAddingObjectsFromArray:MPGCExtraGames(listings, scores, games, stations)];
      NSArray *broadcasts = MPGCLiveBroadcasts(_events, _operators, scores, now);
      sportsRows = MPGCSportsRows(broadcasts, _guide.channels, games, now);
    }
    NSMutableArray *picks = [NSMutableArray array];
    void (^operators)(void) = ^{
      for (NSString *brand in @[@"Movistar Plus+", @"DAZN", @"beIN SPORTS"]) {
        if (self->_genre && ![self->_genre isEqual:brand]) continue;
        NSMutableArray *line = [NSMutableArray array];
        for (NSDictionary *ch in self->_operators)
          if ([ch[@"group"] isEqual:brand]) [line addObject:ch];
        add(brand, @"tv", line);
      }
    };
    if (sports) {
      if ([sportsRows.firstObject[@"name"] isEqual:@"Ahora en deportes"]) [rows addObject:sportsRows.firstObject];
      operators();
      for (NSDictionary *row in sportsRows)
        if (![row[@"name"] isEqual:@"Ahora en deportes"]) [rows addObject:row];
      [picks addObjectsFromArray:MPGCSportsHighlights(sportsRows)];
      if (!picks.count && rows.count) [picks addObjectsFromArray:rows.firstObject[@"items"]];
    } else if (![_kind isEqual:@"Mis canales"]) {
      NSMutableArray *live = [NSMutableArray array], *later = [NSMutableArray array], *channels = [NSMutableArray array];
      for (NSDictionary *e in _events) {
        if (!e[@"start"] || (_genre && ![e[@"group"] isEqual:_genre])) continue;
        [([e[@"live"] boolValue] ? live : later) addObject:e];
      }
      for (NSDictionary *ch in _guide.channels)
        if (!_genre || [ch[@"group"] isEqual:_genre]) [channels addObject:ch];
      [later sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"start" ascending:YES]]];
      if (!channelsOnly) [picks addObjectsFromArray:MPGCSportsHighlights(sportsRows)];
      if (!picks.count)
        for (NSDictionary *e in live)
          if ([e[@"poster"] length]) [picks addObject:e];
      if (!picks.count) [picks addObjectsFromArray:live.count ? live : channels];
      if (!channelsOnly) {
        add(@"Ahora en directo", @"tv", live);
        if ([sportsRows.firstObject[@"name"] isEqual:@"Ahora en deportes"])
          [rows addObject:sportsRows.firstObject];
        add(@"A continuación", @"tv", later);
      }
      operators();
      if (!picks.count && rows.count) [picks addObjectsFromArray:rows.firstObject[@"items"]];
      add(_genre ?: @"Canales", @"tv", channels);
      if (!_genre.length) {
        for (NSString *group in [NSOrderedSet orderedSetWithArray:[channels valueForKey:@"group"]]) {
          NSMutableArray *local = [NSMutableArray array];
          for (NSDictionary *ch in channels)
            if ([ch[@"group"] isEqual:group]) [local addObject:ch];
          if (local.count > 2 && group.length) add(group, @"tv", local);
        }
      }
    }
    NSMutableArray *featured = [NSMutableArray array];
    NSMutableSet *names = [NSMutableSet set];
    for (NSDictionary *e in picks) {
      if ([names containsObject:e[@"name"]]) continue;
      [names addObject:e[@"name"]];
      [featured addObject:e];
      if (featured.count == 6) break;
    }
    if ([_kind isEqual:@"Mis canales"])
      [featured addObject:@{@"name":@"Mis canales", @"description":@"Televisión de tus complementos de Stremio."}];
    _featured = featured;
    _featureIndex = 0;
    _rotateAt = app_now() + 9;
    if (![_kind isEqual:@"Mis canales"]) {
      if (_guide && !_guide.schedule.count)
        [status addObject:@"Guía no disponible"];
      if (!_guide)
        [status addObject:@"Cargando…"];
      else if (!_guide.channels.count)
        [status addObject:@"Sin conexión a los canales. Pulsa Actualizar."];
    }
  } else {
    [status addObject:_provider[@"name"]];
    NSMutableSet *history = [NSMutableSet set];
    if ((_movies.count || _shows.count) && sb_signed_in()) {
      ItemList watching = {0};
      lib_cw_items(&watching);
      for (int i = 0; i < watching.n; i++)
        [history addObject:@(watching.items[i].id)];
      itemlist_clear(&watching);
    }
    NSArray *films = [_kind isEqual:@"Series"] ? @[] : MPGCSections(_movies, @"Películas", _genre, _order, history);
    NSArray *series = [_kind isEqual:@"Películas"] ? @[] : MPGCSections(_shows, @"Series", _genre, _order, history);
    for (NSUInteger i = 0; i < MAX(films.count, series.count); i++) {
      if (i < films.count)
        [rows addObject:films[i]];
      if (i < series.count)
        [rows addObject:series[i]];
    }
    if (!_movies || !_shows)
      [status addObject:@"Cargando…"];
    else if (!_movies.count || !_shows.count)
      [status addObject:@"Faltan títulos. Vuelve a cargar la sección."];
  }
  for (NSString *s in @[ _kind ?: @"", _genre ?: @"", _order ?: @"" ])
    if (s.length && !(_live && [s isEqual:_kind]))
      [status addObject:s];
  if (!_loadingFixtures && ![_kind isEqual:@"Mis canales"] && !rows.count && (!_live || _guide) && (_live || (_movies && _shows)))
    [status addObject:@"Sin resultados"];
  NSMutableArray *actions =
      _live ? [@[ @"Todo", @"Deportes", @"Canales" ] mutableCopy] : nil;
  if (_live && sb_live_available())
    [actions addObject:@"Mis canales"];
  [actions addObjectsFromArray:@[@"Buscar", @"Más"]];
  NSMutableArray *buttons = [NSMutableArray array];
  for (NSString *action in actions) {
    BOOL chosen = [action isEqual:_kind ?: @"Todo"] || ([action isEqual:@"Categorías"] && _genre.length);
    [buttons addObject:@{@"action" : action, @"name" : action, @"chosen" : @(chosen)}];
  }
  [rows insertObject:@{@"name" : [status componentsJoinedByString:@"   ·   "], @"kind" : @"filter", @"items" : buttons}
             atIndex:0];
  if (_live && !_featured.count && ![_kind isEqual:@"Mis canales"]) {
    NSString *message = !_guide                  ? @"Cargando la programación…"
                        : !_guide.channels.count ? @"No hay conexión con la guía"
                                                 : @"Sin emisiones para este filtro";
    _featured = @[ @{
      @"name" : message,
      @"description" : !_guide ? @"Preparando los canales y los horarios de hoy."
                               : @"Prueba otro filtro o pulsa Actualizar para volver a cargar la guía."
    } ];
  }
  _rows = rows;
  [_visible removeAllObjects];
  [_previous removeAllObjects];
  [_tiles removeAllObjects];
  _dirty = YES;
}
- (void)catalog:(NSString *)kind revision:(NSUInteger)revision {
  NSString *path = [NSString
      stringWithFormat:@"https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/catalog/%@/%@.json", kind,
                       _provider[@"code"]];
  void (^finish)(NSArray *) = ^(NSArray *titles) {
    if (revision != self->_revision)
      return;
    if (titles.count)
      self->_cache[path] = titles;
    if ([kind isEqual:@"movie"])
      self->_movies = titles;
    else
      self->_shows = titles;
    if (self->_movies && self->_shows)
      [self rebuild];
  };
  if (_cache[path]) {
    finish(_cache[path]);
    return;
  }
  download([NSURL URLWithString:path], 14, ^(NSData *data) {
    finish(MPGCTitles(data, kind));
  });
}
- (void)loadGuide:(NSUInteger)rev {
  if (_guide.channels.count && [_guideTime timeIntervalSinceNow] > -3600) {
    [self rebuild];
    return;
  }

  __block NSArray *channels;
  __block MPGCGuide *guide;
  void (^finish)(void) = ^{
    if (!guide || !channels || rev != self->_revision)
      return;
    guide.channels = channels;
    self->_guide = guide;
    self->_guideTime = [NSDate date];
    [self rebuild];
  };
  download([NSURL URLWithString:@"https://www.tdtchannels.com/lists/tv.m3u8"], 12, ^(NSData *list) {
    channels = [MPGCGuide channelsFromM3U:[[NSString alloc] initWithData:list encoding:NSUTF8StringEncoding] ?: @""];
    finish();
  });
  download([NSURL URLWithString:@"https://www.tdtchannels.com/epg/TV.xml.gz"], 15, ^(NSData *data) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      MPGCGuide *result = [MPGCGuide guide:data at:[NSDate date]];
      dispatch_async(dispatch_get_main_queue(), ^{
        guide = result;
        finish();
      });
    });
  });
}
- (void)open:(NSDictionary *)provider live:(BOOL)live {

  _revision++;
  _busy = NO;
  _provider = provider;
  _live = live;
  _query = _kind = _genre = _order = nil;
  _movies = _shows = _rows = nil;
  [self rebuild];
  if (live)
    [self loadGuide:_revision];
  else {
    [self catalog:@"movie" revision:_revision];
    [self catalog:@"series" revision:_revision];
  }
}
// Direct HLS can use Apple's full transport. The alternate action retains the
// advanced player features (including its audio and subtitle tools).
- (void)presentChannel:(NSDictionary *)entry url:(NSURL *)url {

  AVPlayerViewController *vc = [AVPlayerViewController new];
  AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
  AVMutableMetadataItem *title = [AVMutableMetadataItem metadataItem];
  title.identifier = AVMetadataCommonIdentifierTitle;
  title.value = entry[@"name"];
  title.extendedLanguageTag = @"es";
  item.externalMetadata = @[ title ];
  vc.player = [AVPlayer playerWithPlayerItem:item];
  __weak AVPlayerViewController *weakVC = vc;
  void (^compatibility)(void) = ^{
    AVPlayerViewController *video = weakVC;
    if (!video || video.isBeingDismissed || !video.presentingViewController)
      return;
    [video.player pause];
    [video dismissViewControllerAnimated:YES
                              completion:^{
                                if (!onGuide() || app_away())
                                  return;
                                Stream stream = {0};
                                snprintf(stream.url, sizeof stream.url, "%s", url.absoluteString.UTF8String);
                                snprintf(stream.title, sizeof stream.title, "%s", [entry[@"name"] UTF8String]);
                                snprintf(stream.name, sizeof stream.name, "%s",
                                         [(entry[@"station"] ?: entry[@"name"]) UTF8String]);
                                const char *ident = [entry[@"id"] UTF8String];

                                app_play_auto(&stream, "tv", ident, ident, 0);
                              }];
  };
  vc.transportBarCustomMenuItems = @[ [UIAction actionWithTitle:@"Abrir con controles avanzados"
                                                          image:[UIImage systemImageNamed:@"slider.horizontal.3"]
                                                     identifier:nil
                                                        handler:^(UIAction *action) {
                                                          compatibility();
                                                        }] ];
  [mp_presenter()
      presentViewController:vc
                   animated:YES
                 completion:^{
                   [vc.player play];
                   dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                     if (weakVC.player.currentItem.status == AVPlayerItemStatusFailed)
                       compatibility();
                   });
                 }];
}
- (void)play:(NSDictionary *)entry {
  NSString *url = entry[@"fixture"] ? MPGCListingURL(entry) : nil;
  if (!url || fabs([entry[@"start"] timeIntervalSinceNow]) > 6 * 3600) {
    [self playChecked:entry listing:nil];
    return;
  }
  NSUInteger rev = _revision;
  _busy = YES;
  download([NSURL URLWithString:url], 4, ^(NSData *data) {
    self->_busy = NO;
    if (rev != self->_revision) return;
    if (!onGuide() || app_away() || mp_presenter().presentedViewController) return;
    [self playChecked:entry listing:MPGCListing(entry, data, NSDate.date)];
  });
}
- (void)playChecked:(NSDictionary *)entry listing:(NSDictionary *)listing {
  NSDate *from = [listing[@"from"] isKindOfClass:NSDate.class] ? listing[@"from"] : nil;
  if ([listing[@"empty"] boolValue] || [listing[@"conflict"] boolValue]) {
    NSDateFormatter *fmt = [NSDateFormatter new];
    fmt.dateFormat = @"HH:mm";
    NSString *message = [listing[@"conflict"] boolValue] ?
      [NSString stringWithFormat:@"La programación de %@ indica otro evento: %@.",entry[@"station"],listing[@"title"]] :
      [from timeIntervalSinceNow] > 0 ?
        [NSString stringWithFormat:@"%@ empieza a emitir el partido a las %@. Vuelve a pulsar la ficha a partir de esa hora.",entry[@"station"],[fmt stringFromDate:from]] :
        [NSString stringWithFormat:@"%@ no anuncia ninguna emisión ahora.",entry[@"station"]];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:entry[@"name"] message:message preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Volver" style:UIAlertActionStyleCancel handler:nil]];
    [mp_presenter() presentViewController:sheet animated:YES completion:nil];
    return;
  }
#if MPGC_OUTPACE
  if (!entry[@"manual"] && entry[@"fixture"] && lastSource && [lastFixture isEqual:fixtureKey(entry)] && app_now() - lastSelected < 4 * 3600) {
    [self menu:entry[@"name"] choices:@[@"Seguir viendo", @"Probar otra señal"] select:^(NSString *action) {
      if ([action isEqual:@"Probar otra señal"]) [skippedSources addObject:lastSource];
      [self tune:entry airing:[listing[@"same"] boolValue]];
    }];
    return;
  }
#endif
  [self tune:entry airing:[listing[@"same"] boolValue]];
}
- (void)tune:(NSDictionary *)entry airing:(BOOL)airing {
  if (entry[@"manual"]) {
    NSDictionary *target = entry[@"tune"] ?: entry;
    if ([entry[@"broadcastID"] length])
      for (NSDictionary *ch in _guide.channels)
        if ([ch[@"id"] isEqual:entry[@"broadcastID"]]) { target = ch; break; }
    if ([target[@"aceIDs"] count] || [target[@"sources"] count]) {
      NSMutableDictionary *copy = [entry mutableCopy];
      [copy removeObjectForKey:@"manual"];
      chooseSignal(target, entry[@"fixture"] ? copy : nil, ^{ [self tune:copy airing:airing]; });
      return;
    }
  }
#if MPGC_OUTPACE
  if ([entry[@"tune"][@"aceIDs"] count]) {
    stopAce();
    aceAuto = YES;
    aceTitle = entry[@"name"];
    queueMatch(entry, entry[@"tune"][@"aceIDs"]);
    showAceProgress([NSString stringWithFormat:@"%@ · Buscando la señal del partido…\nLa reproducción P2P comparte tu IP con otros pares.",entry[@"station"]]);
    return;
  }
  if ([entry[@"aceIDs"] count]) {
    stopAce();
    aceAuto = YES;
    aceInternational = [entry[@"group"] isEqual:@"beIN SPORTS"];
    aceTitle = entry[@"name"];
    numberedIDs = entry[@"aceIDs"];
    aceQueue = [recovery() automaticQueue:numberedIDs now:app_now()];
    showAceProgress(@"Buscando señal del canal…\nLa reproducción P2P comparte tu IP con otros pares.");
    return;
  }
#endif
  if (entry[@"tune"]) {
    [self play:entry[@"tune"]];
    return;
  }
  if (entry[@"fixture"]) {
    NSTimeInterval until = [entry[@"start"] timeIntervalSinceNow];
    BOOL window = airing || [entry[@"confirmed"] boolValue] || (until <= 300 && until >= -MPGCFixtureDuration(entry));
    if (window && [entry[@"broadcastID"] length]) {
      for (NSDictionary *ch in _guide.channels)
        if ([ch[@"id"] isEqual:entry[@"broadcastID"]]) {
          [self play:ch];
          return;
        }
    }
#if MPGC_OUTPACE
    if (window && [NSBundle.mainBundle pathForResource:@"MatchSources" ofType:@"plist"]) {
      startFixture(entry);
      return;
    }
#endif
    NSDictionary *direct = nil;
    for (NSDictionary *ch in _guide.channels)
      if ([ch[@"id"] isEqual:entry[@"broadcastID"]]) { direct = ch; break; }
    BOOL canTune = direct != nil;
#if MPGC_OUTPACE
    canTune |= [NSBundle.mainBundle pathForResource:@"MatchSources" ofType:@"plist"] != nil &&
        ![entry[@"station"] containsString:@"confirmar"] && ![entry[@"station"] containsString:@"España"];
#endif
    NSString *hint = until < 0 ? @"El horario de este partido ha terminado." :
        canTune ? @"El partido aún no ha comenzado. Puedes ver lo que emite el canal ahora." :
        @"Todavía no hay una señal identificada para este partido. Consulta la agenda más tarde.";
    NSString *info = [NSString stringWithFormat:@"%@   ·   %@\n%@\n\n%@", entry[@"fixture"], airtime(entry),
                      entry[@"station"], hint];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:entry[@"name"] message:info
                                                           preferredStyle:UIAlertControllerStyleAlert];
    if (until > 0 && canTune)
      [sheet addAction:[UIAlertAction actionWithTitle:@"Ver el canal ahora" style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *action) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 450 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
          if (!onGuide() || app_away() || mp_presenter().presentedViewController) return;
          if (direct) [self play:direct];
#if MPGC_OUTPACE
          else startFixture(entry);
#endif
        });
      }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Volver" style:UIAlertActionStyleCancel handler:nil]];
    [mp_presenter() presentViewController:sheet animated:YES completion:nil];
    return;
  }
  if ([entry[@"start"] timeIntervalSinceNow] > 0) {
    NSString *info = [NSString stringWithFormat:@"%@   ·   %@\n\n%@", entry[@"station"], airtime(entry), entry[@"description"] ?: @""];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:entry[@"name"] message:info
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Ver el canal ahora" style:UIAlertActionStyleDefault
                                           handler:^(UIAlertAction *action) {
      for (NSDictionary *ch in self->_guide.channels)
        if ([ch[@"id"] isEqual:entry[@"id"]] && !self->_busy) {
          [self play:ch];
          break;
        }
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Volver" style:UIAlertActionStyleCancel handler:nil]];
    [mp_presenter() presentViewController:sheet animated:YES completion:nil];
    return;
  }
  if (entry[@"end"] && [entry[@"end"] timeIntervalSinceNow] <= 0) {
    [self rebuild];
    NSString *message = [entry[@"name"] stringByAppendingString:@"   ·   Emisión terminada"];
    toast(message.UTF8String, 3000, NULL);
    return;
  }
  NSArray *sources = entry[@"sources"];
  __block NSUInteger left = MIN(sources.count, 4);
  if (!left)
    return;
  NSUInteger revision = _revision;
  _busy = YES;
  toast("Comprobando la emisión…", 1500, NULL);
  __block NSURL *winner;
  __block long long best = 0;
  for (NSUInteger i = 0; i < MIN(sources.count, 4); i++) {
    NSURL *url = sources[i];
    download(url, 5, ^(NSData *data) {
      if (self->_revision != revision)
        return;
      long long score = MPGCVariant(data);
      signalResult(url, score > 0 ? @"Lista válida" : @"Sin respuesta");
      if (score > best) {
        best = score;
        winner = url;
      }
      if (--left)
        return;
      self->_busy = NO;
      if (!onGuide() || app_away())
        return;
      if (!winner) {
        toast("No hay señal disponible. Prueba otro canal.", 3000, NULL);
        return;
      }
      [self presentChannel:entry url:winner];
    });
  }
}
@end
static MPCatalog *catalog(int live) {
  static MPCatalog *model[2];
  if (!model[!!live])
    model[!!live] = [MPCatalog new];
  return model[!!live];
}
void mpgc_feature_move(int direction) {
  MPCatalog *m = catalog(1);
  NSUInteger n = m->_featured.count;
  if (n < 2)
    return;
  m->_featureIndex = (m->_featureIndex + (direction > 0 ? 1 : n - 1)) % n;
  m->_rotateAt = app_now() + 9;
}
static NSDictionary *entry(int live, int section, int index) {
  if (live && section == -2) {
    MPCatalog *m = catalog(1);
    return m->_featureIndex < m->_featured.count ? m->_featured[m->_featureIndex] : nil;
  }
  NSArray *rows = catalog(live)->_rows;
  NSArray *items = section < 0 ? platforms() : (section < rows.count ? rows[section][@"items"] : nil);
  return index >= 0 && index < items.count ? items[index] : nil;
}
void mpgc_live_enter(void) {
  MPCatalog *m = catalog(1);
  if (!m->_rows)
    [m open:nil live:YES];
  else if (!m->_busy)
    [m loadGuide:++m->_revision];
}
int mpgc_addon_channels(void) { return [catalog(1)->_kind isEqual:@"Mis canales"]; }
void mpgc_rows(void *board, int live, MPRowSink add) {
  if (live < 0) {
    add(board, "Plataformas", MP_DOCK, -1, (int)platforms().count);
    return;
  }
  MPCatalog *m = catalog(live);
  m->_dirty = NO;
  if (live && m->_featured.count)
    add(board, "Destacados", MP_FEATURE, -2, 1);
  int i = 0;
  for (NSDictionary *row in m->_rows) {
    if (!live && i == 0) {
      i++;
      continue;
    }
    int role = i == 0 ? MP_FILTER : (live ? MP_CHANNEL : 0);
    add(board, [row[@"name"] UTF8String], role, i++, (int)[row[@"items"] count]);
  }
}
void mpgc_fill(int live, int section, int index, Item *out, ColFolder *folder) {
  NSDictionary *it = entry(live, section, index);
  if (folder) {
    NSString *title = (it[@"sources"] || it[@"aceIDs"] || it[@"fixture"])
                          ? [NSString stringWithFormat:@"%@ %@ %@", it[@"station"] ?: @"", it[@"name"], airtime(it)]
                          : it[@"name"];
    snprintf(folder->title, sizeof folder->title, "%s", title.UTF8String ?: "");
    return;
  }
  fillItem(it, out);
}
static NSDictionary *heldTile;
int mpgc_hold_tile(int section, int index) {
  NSDictionary *it = entry(1, section, index);
  if (!onGuide() || !(it[@"sources"] || it[@"fixture"] || it[@"aceIDs"])) return 0;
  heldTile = it;
  return 1;
}
void mpgc_release_tile(int menu) {
  NSMutableDictionary *item = [heldTile mutableCopy];
  heldTile = nil;
  if (!item || !onGuide() || topNav.active || app_overlay || app_away() || catalog(1)->_busy ||
      mp_presenter().presentedViewController) return;
  if (menu) item[@"manual"] = @YES;
  [catalog(1) play:item];
}

static void chooseSignal(NSDictionary *channel, NSDictionary *game, void (^automatic)(void)) {
  BOOL p2p = [channel[@"aceIDs"] count] > 0;
  NSArray *choices = p2p ? channel[@"aceIDs"] : channel[@"sources"];
  NSMutableArray *titles = [NSMutableArray arrayWithObject:@"Automática"];
  for (NSUInteger i = 0; i < choices.count; i++) {
    id key = choices[i];
    NSString *quality = p2p ? channel[@"qualities"][key] : @"HLS";
    NSString *result = [signalHistory() objectForKey:key] ?: @"Sin probar";
    [titles addObject:[NSString stringWithFormat:@"Señal %lu  ·  %@  ·  %@", (unsigned long)i+1,
                       quality ?: @"P2P", result]];
  }
  [titles addObject:@"Cancelar"];
  MPSheetController *panel = [MPSheetController new];
  panel.modalPresentationStyle = UIModalPresentationOverFullScreen;
  panel.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
  __weak MPSheetController *weakPanel = panel;
  [panel display:game[@"name"] ?: channel[@"name"]
        subtitle:p2p ? @"Calidad anunciada y último intento. P2P comparte tu IP con otros pares." : @"Elige una señal del canal"
         choices:titles menu:YES initial:0 choose:^(int32_t i) {
    [weakPanel dismissViewControllerAnimated:YES completion:^{
      if (!onGuide() || app_away() || i < 0 || i > (int)choices.count) return;
      if (!i) { automatic(); return; }
      if (!p2p) {
        NSMutableDictionary *selected = [channel mutableCopy];
        [selected removeObjectForKey:@"manual"];
        selected[@"sources"] = @[choices[i-1]];
        [catalog(1) play:selected];
        return;
      }
#if MPGC_OUTPACE
      stopAce();
      aceAuto = YES;
      aceInternational = [channel[@"group"] isEqual:@"beIN SPORTS"];
      aceTitle = game[@"name"] ?: channel[@"name"];
      if (game) aceFixture = fixtureKey(game);
      numberedIDs = choices;
      aceQueue = [NSMutableArray arrayWithObject:choices[i-1]];
      showAceProgress([NSString stringWithFormat:@"Comprobando la señal %d…", i]);
#endif
    }];
  }];
  [mp_presenter() presentViewController:panel animated:YES completion:nil];
}

static int headerIndex;
void mpgc_choose(int live, int section, int index) {
  NSDictionary *it = entry(live, section, index);
  if (!it)
    return;
  MPCatalog *m = catalog(live);
  if (live && section == -2) {
    if ((it[@"sources"] || it[@"aceIDs"] || it[@"fixture"]) && !m->_busy)
      [m play:it];
    return;
  }
  if (section < 0) {
    [m open:it live:NO];
    const ColFolder *f = mpgc_provider();
    app_go(SCR_COL, &f, 0);
    headerIndex = 0;
    topnav_focus();
  } else if (it[@"action"])
    [m navigate:it[@"action"]];
  else if ((it[@"sources"] || it[@"aceIDs"] || it[@"fixture"]) && !m->_busy)
    [m play:it];
}
void mpgc_draw(int live, int section, int index, int focused, float x, float y, float w, float h) {
  MPCatalog *m = catalog(live);
  NSDictionary *it = entry(live, section, index);
  if (!it)
    return;
  BOOL hero = live && section == -2;
  if (hero && !heldTile && app_now() >= m->_rotateAt && !m->_busy && !UIAccessibilityIsReduceMotionEnabled() &&
      !UIAccessibilityIsVoiceOverRunning() && !mp_presenter().presentedViewController) {
    mpgc_feature_move(1);
    it = entry(live, section, index);
  }
  BOOL program = hero || (live && section > 0);
  NSString *key =
      [NSString stringWithFormat:@"%d/%lu/%g", section, (unsigned long)(hero ? m->_featureIndex : index), w];
  if (program) {
    // Keep only visible artwork across frames. Recompute the timeline once a minute.
    NSDictionary *saved = m->_previous[key];
    UIImage *photo = saved[@"photo"] ?: broadcastImage(it[@"poster"]);
    if (!saved || photo != saved[@"photo"] || [saved[@"minute"] integerValue] != m->_visibleMinute) {
      UIImage *art = photo == saved[@"photo"] ? saved[@"tile"] : nil;
      NSMutableDictionary *record = [@{
        @"tile" : art ?: broadcast(CGSizeMake(w, h), it, photo, hero),
        @"minute" : @(m->_visibleMinute),
        @"fields" : guideFields(it, hero, m->_featureIndex, m->_featured.count)
      } mutableCopy];
      if (photo)
        record[@"photo"] = photo;
      saved = record;
    }
    m->_visible[key] = saved;
    mp_program(saved[@"tile"], saved[@"fields"], focused, x, y, w, h);
  } else {
    UIImage *art = nil;
    if (it[@"code"]) {
      art = [m->_tiles objectForKey:key];
      if (!art) {
        art = tile(CGSizeMake(w, h), it, focused);
        [m->_tiles setObject:art forKey:key cost:(NSUInteger)(w * h * 4)];
      }
    }
    // The full brand image already has its corners. As in 4.6, allow the
    // unmasked UIImageView to supply tvOS lift, shadow and remote tilt.
    if (art)
      mp_tile(art, x, y, w, h);
    else
      mp_filter_tile(it[@"name"], [it[@"chosen"] boolValue], focused, x, y, w, h);
  }
}
// One contextual toolbar replaces the global tabs inside a provider. All
// operations use the same provider model as the visible rows.
static NSArray *actions(void) {
  static NSArray *items;
  if (!items)
    items = @[ @"Buscar", @"Todo", @"Películas", @"Series", @"Géneros", @"Ordenar", @"Actualizar" ];
  return items;
}
void mpgc_header_focus(int index, int unused) {
  if (!mpgc_in_provider() || index < 0 || index >= actions().count)
    return;
  headerIndex = index;
  topnav_focus();
}
static void headerAction(int index, int unused) {
  if (mpgc_in_provider() && index >= 0 && index < actions().count)
    [catalog(0) navigate:actions()[index]];
}
int mpgc_header_key(int key) {
  if (key == K_LEFT && headerIndex > 0)
    --headerIndex;
  if (key == K_RIGHT && headerIndex + 1 < actions().count)
    ++headerIndex;
  if (key == K_OK)
    headerAction(headerIndex, 0);
  if (key == K_DOWN && catalog(0)->_rows.count > 1) {
    extern void board_from_bar(void);
    topnav_leave();
    board_from_bar();
  }
  return 1;
}
void mpgc_header(void) {
  MPCatalog *m = catalog(0);
  UIImage *logo = brand(m->_provider);
  if ([m->_provider[@"code"] isEqual:@"atp"]) {
    static UIImage *colourLogo;
    if (!colourLogo)
      colourLogo = tile(CGSizeMake(150, 90), m->_provider, NO);
    logo = colourLogo;
  }
  mp_brand(logo);
  CGFloat x = 320;
  const CGFloat widths[] = {360, 130, 208, 156, 202, 198, 214};
  NSString *search = [@"Buscar en " stringByAppendingString:m->_provider[@"name"]];
  for (int i = 0; i < actions().count; i++) {
    NSString *title = i ? actions()[i] : search;
    mp_destination(i, title.UTF8String, i ? "" : "magnifyingglass", x, widths[i], 0, topNav.active && i == headerIndex,
                   0);
    x += widths[i] + 10;
  }
  if (m->_rows.count <= 1) {
    NSString *status = m->_rows.firstObject[@"name"];
    mp_detail_block(MP_VIEW_NOTICE, 120, 380, 1680, 250,
                    (const char *[]){status.UTF8String ?: "", "", "rectangle.stack"}, 3, 0, !m->_movies || !m->_shows);
  }
}

void mpgc_profiles(void) {
  UIViewController *host = mp_presenter();
  if (!host || host.presentedViewController || app_overlay)
    return;
  NSMutableArray *options = [NSMutableArray array];
  if (!sb_signed_in())
    [options addObject:@"Vincular Stremio"];
  else {
    if (prof_count() > 0)
      [options addObject:@"Cambiar perfil"];
    if (!acct_is_nuvio() && prof_count() < SP_MAX)
      [options addObject:@"Añadir perfil"];
  }
  [options addObject:@"Ajustes"];
  if (sb_signed_in())
    [options addObject:@"Más opciones de la cuenta"];
  [catalog(0) menu:@"Perfiles y ajustes"
           choices:options
            select:^(NSString *name) {
              if ([name isEqual:@"Vincular Stremio"])
                app_go(SCR_LOGIN, NULL, 1);
              else if ([name isEqual:@"Cambiar perfil"])
                profiles_open(PF_SWITCH);
              else if ([name isEqual:@"Añadir perfil"])
                profiles_open_add();
              else if ([name isEqual:@"Ajustes"])
                app_open_settings();
              else
                profpanel_open();
            }];
}
void mpgc_tick(void) {
#if MPGC_OUTPACE
  tickAce();
#endif
  if (!app_splash_done || app_away())
    return;
  mp_shelf_tick();
  if (onGuide()) {
    MPCatalog *guide = catalog(1);
    NSMutableDictionary *spare = guide->_previous;
    guide->_previous = guide->_visible;
    guide->_visible = spare ?: [NSMutableDictionary dictionary];
    [guide->_visible removeAllObjects];
    guide->_visibleMinute = (NSInteger)(NSDate.date.timeIntervalSince1970 / 60);
  }
  mp_find_tick();
  if (mp_presenter().presentedViewController) {
    app_touch();
    return;
  }
  if (!mpgc_in_provider() && !onGuide())
    return;
  MPCatalog *m = catalog(SCR != SCR_COL);
  if (onGuide() && !app_overlay) [m loadOperators:NO];
  if (onGuide() && (!m->_kind || [m->_kind isEqual:@"Deportes"]) && !app_overlay)
    [m fixtures:NO];
  if (onGuide() && m->_guide && !m->_busy && !app_overlay && [m->_builtAt timeIntervalSinceNow] < -60) {
    [m rebuild];
    board_refresh_quiet();
  }
  if (m->_dirty && !app_overlay && !player_open())
    board_refresh_current();
}
