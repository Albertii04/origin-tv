// Platform catalogs and live guide supply data to the same UIKit stage as Movies.
#include "MPGCBoard.h"
#import "MPGCData.h"
#include "NativeScene.h"
#include "core/app.h"
#include "core/hit.h"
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
  NSString *prefix = [item[@"live"] boolValue]
                         ? @"EN DIRECTO"
                         : ([NSCalendar.currentCalendar isDateInTomorrow:item[@"start"]] ? @"MAÑANA" : @"HOY");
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
    BOOL channel = item[@"sources"] != nil;
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.alignment = channel ? NSTextAlignmentLeft : NSTextAlignmentCenter;
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    NSString *word = item[@"name"];
    CGFloat fontSize = filter ? 27 : 30;
    UIFont *font = [UIFont systemFontOfSize:fontSize weight:UIFontWeightBold];
    while (fontSize > 26 && [word sizeWithAttributes:@{NSFontAttributeName : font}].width > size.width - 36)
      font = [UIFont systemFontOfSize:--fontSize weight:UIFontWeightBold];
    [word drawInRect:CGRectMake(18, channel ? 64 : (size.height - font.lineHeight) / 2, size.width - 36,
                                font.lineHeight + 2)
        withAttributes:@{
          NSParagraphStyleAttributeName : style,
          NSFontAttributeName : font,
          NSForegroundColorAttributeName : filter && focused ? UIColor.blackColor : UIColor.whiteColor
        }];
    if (channel) {
      [airtime(item) drawInRect:CGRectMake(18, 19, size.width - 36, 35)
                 withAttributes:@{
                   NSFontAttributeName : [UIFont systemFontOfSize:22 weight:UIFontWeightSemibold],
                   NSForegroundColorAttributeName : ink(0x76ece0),
                   NSParagraphStyleAttributeName : style
                 }];
      NSString *station = item[@"station"] ?: @"Abrir canal";
      [station drawInRect:CGRectMake(18, 119, size.width - 36, 38)
           withAttributes:@{
             NSFontAttributeName : [UIFont systemFontOfSize:25 weight:UIFontWeightMedium],
             NSForegroundColorAttributeName : ink(0xc3cde4),
             NSParagraphStyleAttributeName : style
           }];
    }
  }];
}

@interface MPCatalog : NSObject {
@public
  NSArray *_rows, *_movies, *_shows, *_events;
  NSDictionary *_provider;
  NSMutableDictionary *_cache;
  MPGCGuide *_guide;
  NSDate *_guideTime;
  BOOL _live, _busy, _dirty;
  NSString *_kind, *_query, *_genre, *_order;
  NSUInteger _revision;
  NSCache *_tiles;
}
- (void)rebuild;
- (void)open:(NSDictionary *)provider live:(BOOL)live;
@end
@implementation MPCatalog
- (instancetype)init {
  if ((self = [super init])) {
    _cache = [NSMutableDictionary dictionary];
    _tiles = [NSCache new];
    _tiles.totalCostLimit = 16 * 1024 * 1024;
  }
  return self;
}
- (void)menu:(NSString *)title choices:(NSArray *)choices select:(void (^)(NSString *))select {
  UIAlertController *a = [UIAlertController alertControllerWithTitle:title
                                                             message:nil
                                                      preferredStyle:UIAlertControllerStyleActionSheet];
  for (NSString *choice in choices)
    [a addAction:[UIAlertAction actionWithTitle:choice
                                          style:UIAlertActionStyleDefault
                                        handler:^(UIAlertAction *action) {
                                          select(choice);
                                        }]];
  [a addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
  [mp_presenter() presentViewController:a animated:YES completion:nil];
}
- (void)query {
  UIAlertController *a =
      [UIAlertController alertControllerWithTitle:_live ? @"Buscar programa o canal"
                                                        : [@"Buscar en " stringByAppendingString:_provider[@"name"]]
                                          message:nil
                                   preferredStyle:UIAlertControllerStyleAlert];
  [a addTextFieldWithConfigurationHandler:^(UITextField *field) {
    field.text = self->_query;
    field.placeholder = @"Escribe o usa el dictado";
  }];
  __weak UIAlertController *alert = a;
  [a addAction:[UIAlertAction
                   actionWithTitle:@"Buscar"
                             style:UIAlertActionStyleDefault
                           handler:^(UIAlertAction *action) {
                             self->_query = [alert.textFields.firstObject.text
                                 stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                             [self rebuild];
                           }]];
  [a addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
  [mp_presenter() presentViewController:a animated:YES completion:nil];
}
- (void)navigate:(NSString *)action {
  if (_busy)
    return;
  if ([action isEqual:@"Actualizar"]) {
    [_cache removeAllObjects];
    _guide = nil;
    [self open:_provider live:_live];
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
        for (NSDictionary *ch in _guide.channels)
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
    if (![action isEqual:@"Todo"])
      _kind = action;
    [self rebuild];
  }
}
- (NSArray *)sorted:(NSArray *)items {
  NSArray *result = MPGCFilter(items, _query, nil, _genre);
  NSString *key = @{@"Estreno" : @"release", @"Valoración" : @"rating", @"Título" : @"name"}[_order ?: @""];
  return key ? [result sortedArrayUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:key
                                                                                    ascending:[key isEqual:@"name"]] ]]
             : result;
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
    _events = [_guide eventsAt:now];
    NSMutableArray *live = [NSMutableArray array], *later = [NSMutableArray array], *channels = [NSMutableArray array];
    BOOL sports = [_kind isEqual:@"Deportes"];
    for (NSDictionary *e in MPGCFilter(_events, _query, nil, nil)) {
      if (!e[@"start"] || (sports && ![e[@"sport"] boolValue]) || (_genre && ![e[@"group"] isEqual:_genre]))
        continue;
      [([e[@"live"] boolValue] ? live : later) addObject:e];
    }
    for (NSDictionary *ch in MPGCFilter(_guide.channels, _query, nil, nil)) {
      if ((!sports || [ch[@"group"] isEqual:@"Deportivos"]) && (!_genre || [ch[@"group"] isEqual:_genre]))
        [channels addObject:ch];
    }
    if (![_kind isEqual:@"Canales"] && ![_kind isEqual:@"Mis canales"]) {
      add(sports ? @"Deportes en emisión" : @"En emisión", @"tv", live);
      [later sortUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"start" ascending:YES] ]];
      add(@"A continuación", @"tv", later);
    }
    if (![_kind isEqual:@"Mis canales"])
      add(@"Canales", @"tv", channels);
    if (_guide && !_guide.schedule.count)
      [status addObject:@"Guía no disponible"];
    if (!_guide)
      [status addObject:@"Cargando…"];
    else if (!_guide.channels.count)
      [status addObject:@"Sin conexión a los canales. Pulsa Actualizar."];
  } else {
    [status addObject:_provider[@"name"]];
    if (![_kind isEqual:@"Series"])
      add(@"Películas", @"poster", [self sorted:_movies]);
    if (![_kind isEqual:@"Películas"])
      add(@"Series", @"poster", [self sorted:_shows]);
    if (!_movies || !_shows)
      [status addObject:@"Cargando…"];
    else if (!_movies.count || !_shows.count)
      [status addObject:@"Faltan títulos. Vuelve a cargar la sección."];
  }
  for (NSString *s in @[ _kind ?: @"", _genre ?: @"", _query ?: @"", _order ?: @"" ])
    if (s.length)
      [status addObject:s];
  if (![_kind isEqual:@"Mis canales"] && !rows.count && (!_live || _guide) && (_live || (_movies && _shows)))
    [status addObject:@"Sin resultados"];
  if (!_live && _kind.length && rows.count)
    [status removeObject:_kind];
  if (!_live && status.count > 1 && rows.count) {
    NSString *filters = [[status subarrayWithRange:NSMakeRange(1, status.count - 1)] componentsJoinedByString:@" · "];
    for (NSInteger n = 0; n < rows.count; n++) {
      NSMutableDictionary *r = [rows[n] mutableCopy];
      r[@"name"] = [NSString stringWithFormat:@"%@   ·   %@", r[@"name"], filters];
      rows[n] = r;
    }
  }
  NSMutableArray *actions =
      _live ? [@[ @"Todo", @"Deportes", @"Canales", @"Categorías", @"Buscar", @"Actualizar" ] mutableCopy] : nil;
  if (_live && sb_live_available())
    [actions addObject:@"Mis canales"];
  NSMutableArray *buttons = [NSMutableArray array];
  for (NSString *action in actions)
    [buttons addObject:@{@"action" : action, @"name" : action}];
  [rows insertObject:@{@"name" : [status componentsJoinedByString:@"   ·   "], @"kind" : @"filter", @"items" : buttons}
             atIndex:0];
  _rows = rows;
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
  if (entry[@"start"] && ([entry[@"start"] timeIntervalSinceNow] > 0 || [entry[@"end"] timeIntervalSinceNow] <= 0)) {
    [self rebuild];
    NSString *message =
        [NSString stringWithFormat:@"%@   ·   %@", entry[@"name"],
                                   [entry[@"start"] timeIntervalSinceNow] > 0 ? airtime(entry) : @"Emisión terminada"];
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
static NSArray *dock(void) {
  static NSArray *guest;
  if (!guest)
    guest = [platforms() arrayByAddingObject:@{@"name" : @"Vincular Stremio"}];
  return sb_signed_in() ? platforms() : guest;
}
static NSDictionary *entry(int live, int section, int index) {
  NSArray *rows = catalog(live)->_rows;
  NSArray *items = section < 0 ? dock() : (section < rows.count ? rows[section][@"items"] : nil);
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
    add(board, "Plataformas", MP_DOCK, -1, (int)dock().count);
    return;
  }
  MPCatalog *m = catalog(live);
  m->_dirty = NO;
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
    NSString *title = it[@"sources"]
                          ? [NSString stringWithFormat:@"%@ %@ %@", it[@"station"] ?: @"", it[@"name"], airtime(it)]
                          : it[@"name"];
    snprintf(folder->title, sizeof folder->title, "%s", title.UTF8String ?: "");
    return;
  }
#define COPY_FIELD(field) snprintf(out->field, sizeof out->field, "%s", [it[@ #field] UTF8String] ?: "")
  COPY_FIELD(id);
  COPY_FIELD(type);
  COPY_FIELD(name);
  COPY_FIELD(poster);
  COPY_FIELD(background);
  COPY_FIELD(description);
#undef COPY_FIELD
}
static int headerIndex;
void mpgc_choose(int live, int section, int index) {
  NSDictionary *it = entry(live, section, index);
  if (!it)
    return;
  MPCatalog *m = catalog(live);
  if (section < 0) {
    if (!it[@"code"]) {
      app_go(SCR_LOGIN, NULL, 1);
      return;
    }
    [m open:it live:NO];
    const ColFolder *f = mpgc_provider();
    app_go(SCR_COL, &f, 0);
    headerIndex = 0;
    topnav_focus();
  } else if (it[@"action"])
    [m navigate:it[@"action"]];
  else if (it[@"sources"] && !m->_busy)
    [m play:it];
}
void mpgc_draw(int live, int section, int index, int focused, float x, float y, float w, float h) {
  MPCatalog *m = catalog(live);
  NSDictionary *it = entry(live, section, index);
  if (!it)
    return;
  NSString *key = [NSString stringWithFormat:@"%d/%d/%d/%g", section, index, section == 0 && focused, w];
  UIImage *art = [m->_tiles objectForKey:key];
  if (!art) {
    art = tile(CGSizeMake(w, h), it, focused);
    [m->_tiles setObject:art forKey:key cost:(NSUInteger)(w * h * 4)];
  }
  mp_tile(art, x, y, w, h);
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
  if (!mpgc_in_provider())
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
    mp_tile(colourLogo, 58, 11, 150, 90);
  } else if (logo) {
    CGFloat scale = MIN(208 / logo.size.width, 74 / logo.size.height);
    CGFloat w = logo.size.width * scale, h = logo.size.height * scale;
    mp_tile(logo, 58, 56 - h / 2, w, h);
  }
  CGFloat x = 320;
  const CGFloat widths[] = {360, 130, 208, 156, 202, 198, 214};
  for (int i = 0; i < actions().count; i++) {
    NSString *title = actions()[i];
    if (i == 0)
      title = [@"Buscar en " stringByAppendingString:m->_provider[@"name"]];
    hit_control(topNav.active && i == headerIndex, title.UTF8String, x, 26, widths[i], 60, mpgc_header_focus,
                headerAction, i, 0);
    x += widths[i] + 10;
  }
  if (m->_rows.count <= 1) {
    NSString *status = m->_rows.firstObject[@"name"];
    text_draw(status.UTF8String ?: "", 960, 490, 32, 500, 0xffeeeeee, 0, 1680, ALIGN_CENTER);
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
  if (!app_splash_done || app_away())
    return;
  if (mp_presenter().presentedViewController) {
    app_touch();
    return;
  }
  if (!mpgc_in_provider() && !onGuide())
    return;
  MPCatalog *m = catalog(SCR != SCR_COL);
  if (m->_dirty && !app_overlay && !player_open())
    board_refresh_current();
}
