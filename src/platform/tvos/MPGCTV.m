// MPGC.TV primary collection views. NativeScene hosts the Origin screens in the same scene.
#import "MPGCData.h"
#include "NativeScene.h"
#include "core/app.h"
#include "core/bgtrailer.h"
#include "core/store.h"
#include "core/trailer.h"
#include "remote.h"
#include "screens/player.h"
#include "screens/profiles.h"
#include "screens/streams.h"
#import <AVKit/AVKit.h>
#import <UIKit/UIKit.h>
static void closePreview(void);

static __weak UIWindow *origin;
UIWindow *mp_origin_window(void) { return origin; }
static UIWindow *shell;
static BOOL linking, classic;
void mpgc_back(void) { linking = classic = NO; }
void mpgc_bind(UIWindow *window) { origin = window; }
int mpgc_visible(void) { return shell && !shell.hidden; }
static void returnToEngine(void) {
  closePreview();
  shell.hidden = YES;
  [origin makeKeyAndVisible];
  remote_pad_reset();
  app_touch();
}

static UIColor *ink(unsigned hex) {
  return [UIColor colorWithRed:(hex >> 16) / 255. green:((hex >> 8) & 255) / 255. blue:(hex & 255) / 255. alpha:1];
}
static UILabel *label(CGRect frame, CGFloat size, UIFontWeight weight) {
  UILabel *l = [[UILabel alloc] initWithFrame:frame];
  l.font = [UIFont systemFontOfSize:size weight:weight];
  l.textColor = UIColor.whiteColor;
  return l;
}
static NSArray *platforms(void) {
  return @[
    @{@"name" : @"Netflix",
      @"word" : @"NETFLIX",
      @"code" : @"nfx",
      @"fg" : @0xff2439,
      @"bg" : @0x180d15},
    @{@"name" : @"Disney+",
      @"word" : @"Disney+",
      @"code" : @"dnp",
      @"fg" : @0xe2ffff,
      @"bg" : @0x00646a},
    @{@"name" : @"HBO Max",
      @"word" : @"HBO Max",
      @"code" : @"hbm",
      @"fg" : @0xffffff,
      @"bg" : @0x161724},
    @{@"name" : @"Apple TV+",
      @"word" : @"Apple TV+",
      @"code" : @"atp",
      @"fg" : @0xffffff,
      @"bg" : @0x23252c},
    @{@"name" : @"Prime Video",
      @"word" : @"prime video",
      @"code" : @"amp",
      @"fg" : @0x39caff,
      @"bg" : @0x03244b}
  ];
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
static UIImage *tile(CGSize size, NSDictionary *item, UIImage *art) {
  return [[[UIGraphicsImageRenderer alloc] initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
    CGRect rect = (CGRect){CGPointZero, size};
    [[UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:19] addClip];
    [ink([item[@"bg"] unsignedIntValue] ?: 0x1b2840) setFill];
    UIRectFill(rect);
    if (art && art.size.width && art.size.height) {
      CGFloat factor = MAX(size.width / art.size.width, size.height / art.size.height);
      CGFloat w = art.size.width * factor, h = art.size.height * factor;
      [art drawInRect:CGRectMake((size.width - w) / 2, (size.height - h) / 2, w, h)];
      return;
    }
    BOOL channel = item[@"sources"] != nil;
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.alignment = channel ? NSTextAlignmentLeft : NSTextAlignmentCenter;
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    NSString *word = item[@"word"] ?: item[@"name"];
    CGFloat fontSize = item[@"word"] ? 44 : 30;
    UIFont *font = [UIFont systemFontOfSize:fontSize weight:UIFontWeightBold];
    while (fontSize > 26 && [word sizeWithAttributes:@{NSFontAttributeName : font}].width > size.width - 36)
      font = [UIFont systemFontOfSize:--fontSize weight:UIFontWeightBold];
    [word drawInRect:CGRectMake(18, channel ? 64 : (size.height - font.lineHeight) / 2, size.width - 36,
                                font.lineHeight + 2)
        withAttributes:@{
          NSParagraphStyleAttributeName : style,
          NSFontAttributeName : font,
          NSForegroundColorAttributeName : ink([item[@"fg"] unsignedIntValue] ?: 0xffffff)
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

@interface MPCard : UICollectionViewCell
@property (nonatomic, strong) UIImageView *art;
@property (nonatomic, strong) UIImageView *landscape;
@property (nonatomic, strong) AVPlayerLayer *video;
@property (nonatomic, strong) NSURLSessionTask *task;
@end
// Delayed previews use a single player. A generation prevents an answer for
// a previous focus from being attached to a reused cell.
static __weak MPCard *peek;
static unsigned trailerToken;
static NSUInteger previewGeneration;
static void closePreview(void) {
  ++previewGeneration;
  if (trailerToken)
    trailer_cancel(trailerToken);
  trailerToken = 0;
  [peek.video.player pause];
  [peek.video removeFromSuperlayer];
  peek.video = nil;
  [peek.landscape removeFromSuperview];
  peek.landscape = nil;
  peek.art.hidden = NO;
  peek.layer.zPosition = 0;
  peek = nil;
}
static void trailerReady(const Trailer *result, const char *error, void *context) {
  if ((uintptr_t)context != previewGeneration)
    return;
  trailerToken = 0;
  if (!result || !peek.focused || !mpgc_visible() || app_away())
    return;
  NSURL *url = [NSURL URLWithString:@(result->url)];
  if (![url.scheme isEqual:@"https"])
    return;
  AVPlayer *player = [AVPlayer playerWithURL:url];
  player.muted = YES;
  AVPlayerLayer *video = [AVPlayerLayer playerLayerWithPlayer:player];
  video.videoGravity = AVLayerVideoGravityResizeAspectFill;
  video.frame = peek.landscape.bounds;
  video.cornerRadius = 19;
  video.masksToBounds = YES;
  [peek.landscape.layer addSublayer:video];
  peek.video = video;
  [player play];
}
static void openPreview(MPCard *card, NSDictionary *item) {
  closePreview();
  NSString *identity = item[@"id"];
  if (!card || !identity.length || item[@"sources"] || UIAccessibilityIsReduceMotionEnabled())
    return;
  NSUInteger gen = previewGeneration;
  __weak MPCard *weakCard = card;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
    MPCard *cell = weakCard;
    if (gen != previewGeneration || !cell.focused || !mpgc_visible() || app_away())
      return;
    peek = cell;
    CGRect start = cell.contentView.bounds;
    CGRect end = start;
    end.size.width = floor(start.size.height * 16 / 9);
    CGRect screen = [cell convertRect:start toView:shell];
    CGFloat right = CGRectGetWidth(shell.bounds) - 70;
    end.origin.x = MIN(0, right - screen.origin.x - end.size.width);
    cell.layer.zPosition = 4;
    UIImageView *wide = [[UIImageView alloc] initWithFrame:start];
    wide.image = cell.art.image;
    wide.clipsToBounds = YES;
    wide.contentMode = UIViewContentModeScaleAspectFill;
    wide.layer.cornerRadius = 19;
    wide.backgroundColor = ink(0x121722);
    wide.adjustsImageWhenAncestorFocused = YES;
    wide.masksFocusEffectToContents = YES;
    cell.landscape = wide;
    [cell.contentView addSubview:wide];
    cell.art.hidden = YES;
    [UIView animateWithDuration:.32
                          delay:0
         usingSpringWithDamping:.92
          initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                       wide.frame = end;
                     }
                     completion:nil];
    NSString *url = item[@"background"];
    if (url.length)
      download([NSURL URLWithString:url], 8, ^(NSData *data) {
        if (gen != previewGeneration || !data.length)
          return;
        UIImage *photo = [UIImage imageWithData:data];
        if (photo)
          [UIView transitionWithView:wide
                            duration:.24
                             options:UIViewAnimationOptionTransitionCrossDissolve
                          animations:^{
                            wide.image = photo;
                          }
                          completion:nil];
      });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1200 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
      if (gen != previewGeneration || !weakCard.focused || !mpgc_visible() || app_away())
        return;
      const char *pref = store_get("bgPreview", "");
      if (!strcmp(pref, "off") || (!*pref && !strcmp(store_get("bgTrailer", bgt_default_on()), "false")))
        return;
      if (trailer_available(NULL, identity.UTF8String))
        trailerToken = trailer_find_meta(NULL, identity.UTF8String, 1, trailerReady, (void *)(uintptr_t)gen);
    });
  });
}

@implementation MPCard
- (void)prepareForReuse {
  if (peek == self)
    closePreview();
  [_task cancel];
  _task = nil;
  [super prepareForReuse];
}
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) {
    _art = [[UIImageView alloc] initWithFrame:self.contentView.bounds];
    _art.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _art.adjustsImageWhenAncestorFocused = YES;
    _art.masksFocusEffectToContents = YES;
    self.clipsToBounds = self.contentView.clipsToBounds = NO;
    [self.contentView addSubview:_art];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
  }
  return self;
}
- (void)show:(NSDictionary *)item {
  if (peek == self)
    closePreview();
  [_task cancel];
  _task = nil;
  self.accessibilityLabel = item[@"sources"] ? [NSString stringWithFormat:@"%@, %@, %@", item[@"name"],
                                                                          item[@"station"] ?: @"", airtime(item)]
                                             : item[@"name"];
  NSString *poster = item[@"poster"];
  CGSize size = self.bounds.size;
  static NSCache *cache;
  if (!cache) {
    cache = [NSCache new];
    cache.totalCostLimit = 48 * 1024 * 1024;
  }
  UIImage *hit = poster.length ? [cache objectForKey:poster] : nil;
  _art.image = hit ?: tile(size, item, nil);
  if (!poster.length || hit)
    return;
  __weak MPCard *weakSelf = self;
  __block __weak NSURLSessionTask *current = nil;
  _task = download([NSURL URLWithString:poster], 12, ^(NSData *data) {
    if (!data.length || !current || weakSelf.task != current)
      return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      UIImage *art = [UIImage imageWithData:data];
      if (!art)
        return;
      UIImage *image = tile(size, item, art);
      [cache setObject:image forKey:poster cost:size.width * size.height * 4];
      dispatch_async(dispatch_get_main_queue(), ^{
        if (current && weakSelf.task == current)
          weakSelf.art.image = image;
      });
    });
  });
  current = _task;
}
@end

@interface MPGCController : UIViewController <UICollectionViewDataSource, UICollectionViewDelegate>
@end
@implementation MPGCController {
  UICollectionView *_shelves;
  UIStackView *_nav;
  UILabel *_brand, *_hint;
  NSArray *_rows, *_movies, *_shows, *_events, *_resume;
  NSDictionary *_provider;
  NSMutableDictionary *_cache;
  MPGCGuide *_guide;
  NSDate *_guideTime;
  BOOL _live, _account, _busy;
  NSString *_kind, *_query, *_genre, *_order;
  NSUInteger _revision;
}
- (void)viewDidLoad {
  [super viewDidLoad];
  [NSNotificationCenter.defaultCenter addObserver:self
                                         selector:@selector(rest:)
                                             name:UIApplicationWillResignActiveNotification
                                           object:nil];
  _cache = [NSMutableDictionary dictionary];
  self.view.backgroundColor = ink(0x080e1a);
  self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
  CAGradientLayer *layer = [CAGradientLayer layer];
  layer.frame = self.view.bounds;
  layer.colors = @[ (id)ink(0x192644).CGColor, (id)ink(0x080e1a).CGColor, (id)ink(0x080e1a).CGColor ];
  layer.startPoint = CGPointMake(0, 0);
  layer.endPoint = CGPointMake(.85, 1);
  [self.view.layer insertSublayer:layer atIndex:0];
  _brand = label(CGRectMake(82, 50, 232, 72), 42, UIFontWeightBlack);
  _brand.text = @"MPGC.TV";
  _brand.textColor = UIColor.whiteColor;
  [self.view addSubview:_brand];
  _nav = [[UIStackView alloc] initWithFrame:CGRectMake(325, 55, self.view.bounds.size.width - 410, 64)];
  _nav.distribution = UIStackViewDistributionFillProportionally;
  _nav.spacing = 14;
  [self.view addSubview:_nav];
  _hint = label(CGRectMake(86, 143, self.view.bounds.size.width - 172, 44), 30, UIFontWeightMedium);
  _hint.textColor = ink(0xb9c9e6);
  [self.view addSubview:_hint];
  __weak MPGCController *weakSelf = self;
  UICollectionViewCompositionalLayout *layout = [[UICollectionViewCompositionalLayout alloc]
      initWithSectionProvider:^NSCollectionLayoutSection *(NSInteger index, id<NSCollectionLayoutEnvironment> env) {
        MPGCController *vc = weakSelf;
        if (!vc || index >= vc->_rows.count)
          return nil;
        NSString *kind = vc->_rows[index][@"kind"];
        CGFloat width = env.container.effectiveContentSize.width - 172;
        BOOL poster = [kind isEqual:@"poster"];
        NSInteger count = poster ? 7 : ([kind isEqual:@"dock"] ? 5 : 4);
        CGFloat gap = poster ? 36 : 32;
        CGFloat w = floor((width - (count - 1) * gap) / count);
        NSCollectionLayoutSize *size = [NSCollectionLayoutSize
            sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:w]
                   heightDimension:[NSCollectionLayoutDimension absoluteDimension:poster ? floor(w * 1.5) : 176]];
        NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:size];
        NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:size
                                                                                       subitems:@[ item ]];
        NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithGroup:group];
        section.orthogonalScrollingBehavior =
            UICollectionLayoutSectionOrthogonalScrollingBehaviorContinuousGroupLeadingBoundary;
        section.interGroupSpacing = gap;
        section.contentInsets = NSDirectionalEdgeInsetsMake(22, 86, 40, 86);
        NSCollectionLayoutSize *hs =
            [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1]
                                           heightDimension:[NSCollectionLayoutDimension absoluteDimension:58]];
        section.boundarySupplementaryItems = @[ [NSCollectionLayoutBoundarySupplementaryItem
            boundarySupplementaryItemWithLayoutSize:hs
                                        elementKind:UICollectionElementKindSectionHeader
                                          alignment:NSRectAlignmentTop] ];
        return section;
      }];
  CGRect frame = self.view.bounds;
  frame.origin.y = 199;
  frame.size.height -= 199;
  UICollectionViewCompositionalLayoutConfiguration *cfg = layout.configuration;
  cfg.contentInsetsReference = UIContentInsetsReferenceNone;
  layout.configuration = cfg;
  _shelves = [[UICollectionView alloc] initWithFrame:frame collectionViewLayout:layout];
  _shelves.backgroundColor = UIColor.clearColor;
  _shelves.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
  _shelves.contentInset = UIEdgeInsetsMake(0, 0, 85, 0);
  _shelves.remembersLastFocusedIndexPath = YES;
  _shelves.dataSource = self;
  _shelves.delegate = self;
  [_shelves registerClass:MPCard.class forCellWithReuseIdentifier:@"card"];
  [_shelves registerClass:UICollectionReusableView.class
      forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
             withReuseIdentifier:@"heading"];
  [self.view addSubview:_shelves];
  // Update stale schedules when tvOS brings the app to the foreground.
  [NSNotificationCenter.defaultCenter addObserver:self
                                         selector:@selector(refreshIfNeeded:)
                                             name:UIApplicationDidBecomeActiveNotification
                                           object:nil];
}
- (void)rest:(NSNotification *)note {
  closePreview();
}
- (void)refreshIfNeeded:(NSNotification *)note {
  if (_live && !_busy && mpgc_visible())
    [self loadGuide:++_revision];
}
- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)v {
  return _rows.count;
}
- (NSInteger)collectionView:(UICollectionView *)v numberOfItemsInSection:(NSInteger)i {
  return [_rows[i][@"items"] count];
}
- (UICollectionReusableView *)collectionView:(UICollectionView *)v
           viewForSupplementaryElementOfKind:(NSString *)kind
                                 atIndexPath:(NSIndexPath *)ip {
  UICollectionReusableView *header = [v dequeueReusableSupplementaryViewOfKind:kind
                                                           withReuseIdentifier:@"heading"
                                                                  forIndexPath:ip];
  UILabel *l = [header viewWithTag:17];
  if (!l) {
    l = label(CGRectMake(0, 0, 1650, 58), 36, UIFontWeightBold);
    l.tag = 17;
    [header addSubview:l];
  }
  l.text = _rows[ip.section][@"name"];
  return header;
}
- (UICollectionViewCell *)collectionView:(UICollectionView *)v cellForItemAtIndexPath:(NSIndexPath *)ip {
  MPCard *card = (MPCard *)[v dequeueReusableCellWithReuseIdentifier:@"card" forIndexPath:ip];
  [card show:_rows[ip.section][@"items"][ip.item]];
  return card;
}
- (void)collectionView:(UICollectionView *)v
     didUpdateFocusInContext:(UICollectionViewFocusUpdateContext *)context
    withAnimationCoordinator:(UIFocusAnimationCoordinator *)coordinator {
  NSIndexPath *ip = context.nextFocusedIndexPath;
  if (!ip || ip.section >= _rows.count || ip.item >= [_rows[ip.section][@"items"] count]) {
    closePreview();
    return;
  }
  NSDictionary *item = _rows[ip.section][@"items"][ip.item];
  openPreview((MPCard *)[v cellForItemAtIndexPath:ip], item);
  NSMutableArray *contextParts = [NSMutableArray array];
  for (NSString *s in @[ _provider[@"name"] ?: @"", _kind ?: @"", _genre ?: @"", _query ?: @"", _order ?: @"" ])
    if (s.length)
      [contextParts addObject:s];
  NSString *prefix = contextParts.count
                         ? [[contextParts componentsJoinedByString:@"   ·   "] stringByAppendingString:@"   ·   "]
                         : @"";
  NSString *name = item[@"name"];
  if (item[@"station"])
    name = [NSString stringWithFormat:@"%@   ·   %@", item[@"station"], name];
  _hint.text = [prefix stringByAppendingString:name];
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
  [self presentViewController:a animated:YES completion:nil];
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
  [self presentViewController:a animated:YES completion:nil];
}
- (void)navigate:(NSString *)action {
  if (_busy)
    return;
  if ([action isEqual:@"Inicio"] && _account && !_live && !_provider) {
    [self menu:@"Inicio"
        choices:@[ @"Actualizar", @"Filas de mis complementos" ]
         select:^(NSString *option) {
           if ([option isEqual:@"Actualizar"])
             [self navigate:option];
           else {
             classic = YES;
             returnToEngine();
             topnav_leave();
           }
         }];
    return;
  }
  if ([action isEqual:@"Inicio"]) {
    [self open:nil live:NO];
    return;
  }
  if ([action isEqual:@"En directo"]) {
    [self open:nil live:YES];
    return;
  }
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
    if (![action isEqual:@"Mis canales"]) {
      if ([action isEqual:@"Todo"]) {
        _kind = _query = _genre = _order = nil;
      } else
        _kind = action;
      [self rebuild];
      return;
    }
  }
  if (!sb_signed_in()) {
    linking = YES;
    returnToEngine();
    return;
  }
  if ([action isEqual:@"Ajustes"]) {
    returnToEngine();
    app_open_settings();
    return;
  }
  if ([action isEqual:@"Mis canales"])
    store_set("liveTab", "true");
  NSDictionary *map = @{
    @"Películas" : @(NAV_MOVIES),
    @"Series" : @(NAV_SHOWS),
    @"Anime" : @(NAV_ANIME),
    @"Mi lista" : @(NAV_LIB),
    @"Buscar" : @(NAV_SEARCH),
    @"Mis canales" : @(NAV_LIVE)
  };
  if (map[action]) {
    returnToEngine();
    topnav_switch([map[action] intValue]);
    topnav_leave();
  }
}
- (void)navigation {
  for (UIView *v in _nav.arrangedSubviews)
    [v removeFromSuperview];
  NSMutableArray *actions;
  if (_live) {
    actions = [@[ @"Inicio", @"Todo", @"Deportes", @"Canales", @"Categorías", @"Buscar", @"Actualizar" ] mutableCopy];
    if (_account && sb_live_available())
      [actions addObject:@"Mis canales"];
  } else if (_provider)
    actions = [@[ @"Inicio", @"Todo", @"Películas", @"Series", @"Géneros", @"Ordenar", @"Buscar", @"Actualizar" ]
        mutableCopy];
  else if (_account) {
    actions = [@[ @"Inicio", @"Películas", @"Series", @"Anime", @"En directo", @"Mi lista", @"Buscar", @"Ajustes" ]
        mutableCopy];
    if (!app_disc_tab_on(2))
      [actions removeObject:@"Películas"];
    if (!app_disc_tab_on(1))
      [actions removeObject:@"Series"];
  } else
    actions = [@[ @"Inicio", @"En directo", @"Actualizar", @"Vincular Stremio" ] mutableCopy];
  __weak MPGCController *weakSelf = self;
  for (NSString *name in actions) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:name forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:28 weight:UIFontWeightSemibold];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = .75;
    [b addAction:[UIAction actionWithHandler:^(UIAction *a) {
         [weakSelf navigate:name];
       }]
        forControlEvents:UIControlEventPrimaryActionTriggered];
    [_nav addArrangedSubview:b];
  }
}
- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
  for (UIPress *press in presses)
    if (press.type == UIPressTypeMenu && (_live || _provider)) {
      [self open:nil live:NO];
      return;
    }
  [super pressesBegan:presses withEvent:event];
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
    if (![_kind isEqual:@"Canales"]) {
      add(sports ? @"Deportes en emisión" : @"En emisión", @"tv", live);
      [later sortUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"start" ascending:YES] ]];
      add(@"A continuación", @"tv", later);
    }
    add(@"Canales", @"tv", channels);
    if (_guide && !_guide.schedule.count)
      [status addObject:@"Guía no disponible"];
    if (!_guide.channels.count)
      [status addObject:@"Sin conexión a los canales. Pulsa Actualizar."];
  } else {
    if (!_provider) {
      add(@"Plataformas", @"dock", platforms());
      add(@"Seguir viendo", @"poster", _resume);
      [status addObject:_account ? @"Inicio" : @"Explora o vincula tu cuenta para abrir una película o serie"];
    } else
      [status addObject:_provider[@"name"]];
    if (![_kind isEqual:@"Series"])
      add(_provider ? @"Películas" : @"Películas populares", @"poster", [self sorted:_movies]);
    if (![_kind isEqual:@"Películas"])
      add(_provider ? @"Series" : @"Series populares", @"poster", [self sorted:_shows]);
    if (!_movies || !_shows)
      [status addObject:@"Cargando…"];
    else if (!_movies.count || !_shows.count)
      [status addObject:@"Faltan títulos. Vuelve a cargar la sección."];
  }
  for (NSString *s in @[ _kind ?: @"", _genre ?: @"", _query ?: @"", _order ?: @"" ])
    if (s.length)
      [status addObject:s];
  if (!rows.count && (_live || (_movies && _shows)))
    [status addObject:@"Sin resultados"];
  _hint.text = [status componentsJoinedByString:@"   ·   "];
  _rows = rows;
  [_shelves reloadData];
  [_shelves setContentOffset:CGPointZero animated:NO];
}
- (void)catalog:(NSString *)kind revision:(NSUInteger)revision {
  NSString *path =
      _provider
          ? [NSString stringWithFormat:
                          @"https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/catalog/%@/%@.json",
                          kind, _provider[@"code"]]
          : [NSString stringWithFormat:@"https://v3-cinemeta.strem.io/catalog/%@/top.json", kind];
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
  _hint.text = @"Cargando canales y programación…";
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
  closePreview();
  _revision++;
  _busy = NO;
  _provider = provider;
  _live = live;
  _query = _kind = _genre = _order = nil;
  _movies = _shows = _rows = nil;
  [_shelves reloadData];
  [self navigation];
  if (live)
    [self loadGuide:_revision];
  else {
    [self rebuild];
    [self catalog:@"movie" revision:_revision];
    [self catalog:@"series" revision:_revision];
  }
  if (!UIAccessibilityIsReduceMotionEnabled()) {
    _shelves.alpha = .25;
    [UIView animateWithDuration:.32
                     animations:^{
                       self->_shelves.alpha = 1;
                     }];
  }
}
- (void)activate {
  BOOL change = _account != !!sb_signed_in();
  _account = !!sb_signed_in();
  NSMutableArray *resume = [NSMutableArray array];
  if (_account) {
    ItemList l = {0};
    lib_cw_items(&l);
    for (int i = 0; i < l.n; i++) {
      Item it = l.items[i];
      [resume addObject:@{
        @"name" : [NSString stringWithUTF8String:it.name] ?: @"",
        @"id" : [NSString stringWithUTF8String:it.id] ?: @"",
        @"background" : [NSString stringWithUTF8String:it.background] ?: @"",
        @"poster" : [NSString stringWithUTF8String:it.poster] ?: @"",
        @"item" : [NSData dataWithBytes:&it length:sizeof it]
      }];
    }
    itemlist_clear(&l);
  }
  BOOL changed = ![_resume isEqual:resume];
  _resume = resume;
  if (change || !_rows)
    [self open:nil live:NO];
  else if (_live)
    [self loadGuide:_revision];
  else if (!_provider && changed)
    [self rebuild];
}

// Direct HLS can use Apple's full transport. The alternate action retains the
// advanced player features (including its audio and subtitle tools).
- (void)presentChannel:(NSDictionary *)entry url:(NSURL *)url {
  closePreview();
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
                                if (!mpgc_visible() || app_away())
                                  return;
                                Stream stream = {0};
                                snprintf(stream.url, sizeof stream.url, "%s", url.absoluteString.UTF8String);
                                snprintf(stream.title, sizeof stream.title, "%s", [entry[@"name"] UTF8String]);
                                snprintf(stream.name, sizeof stream.name, "%s",
                                         [(entry[@"station"] ?: entry[@"name"]) UTF8String]);
                                const char *ident = [entry[@"id"] UTF8String];
                                returnToEngine();
                                app_play_auto(&stream, "tv", ident, ident, 0);
                              }];
  };
  vc.transportBarCustomMenuItems = @[ [UIAction actionWithTitle:@"Abrir con controles avanzados"
                                                          image:[UIImage systemImageNamed:@"slider.horizontal.3"]
                                                     identifier:nil
                                                        handler:^(UIAction *action) {
                                                          compatibility();
                                                        }] ];
  [self presentViewController:vc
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
    _hint.text =
        [NSString stringWithFormat:@"%@   ·   %@", entry[@"name"],
                                   [entry[@"start"] timeIntervalSinceNow] > 0 ? airtime(entry) : @"Emisión terminada"];
    return;
  }
  NSArray *sources = entry[@"sources"];
  __block NSUInteger left = MIN(sources.count, 4);
  if (!left)
    return;
  NSUInteger revision = _revision;
  _busy = YES;
  _hint.text = @"Comprobando las emisiones disponibles…";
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
      if (!mpgc_visible() || app_away())
        return;
      if (!winner) {
        self->_hint.text = @"No hay señal disponible. Prueba otro canal.";
        return;
      }
      [self presentChannel:entry url:winner];
    });
  }
}
- (void)collectionView:(UICollectionView *)v didSelectItemAtIndexPath:(NSIndexPath *)ip {
  if (_busy || ip.section >= _rows.count || ip.item >= [_rows[ip.section][@"items"] count])
    return;
  NSDictionary *it = _rows[ip.section][@"items"][ip.item];
  if (it[@"code"]) {
    [self open:it live:NO];
    return;
  }
  if (it[@"sources"]) {
    [self play:it];
    return;
  }
  if (!sb_signed_in()) {
    linking = YES;
    returnToEngine();
    return;
  }
  Item item = {0};
  if (it[@"item"])
    [it[@"item"] getBytes:&item length:sizeof item];
  else {
#define COPY_FIELD(field) snprintf(item.field, sizeof item.field, "%s", [it[@ #field] UTF8String] ?: "")
    COPY_FIELD(id);
    COPY_FIELD(type);
    COPY_FIELD(name);
    COPY_FIELD(poster);
    COPY_FIELD(background);
    COPY_FIELD(description);
#undef COPY_FIELD
  }
  returnToEngine();
  app_open_item(&item);
}
@end

void mpgc_tick(void) {
  if (!origin || !app_splash_done || app_away())
    return;
  if (sb_signed_in())
    linking = NO;
  if (SCR != SCR_HOME)
    classic = NO;
  BOOL active = !classic && (SCR == SCR_HOME || (SCR == SCR_LOGIN && !linking)) && !player_open() && !app_overlay &&
                !profiles_is_open() && !streams_open();
  if (!active) {
    if (mpgc_visible())
      returnToEngine();
    return;
  }
  app_touch();
  if (mpgc_visible())
    return;
  remote_pad_reset();
  if (!shell) {
    shell = origin.windowScene ? [[UIWindow alloc] initWithWindowScene:origin.windowScene]
                               : [[UIWindow alloc] initWithFrame:origin.bounds];
    shell.windowLevel = UIWindowLevelNormal + 1;
    shell.rootViewController = [MPGCController new];
  }
  MPGCController *vc = (MPGCController *)shell.rootViewController;

  mp_scene_stop();
  [vc loadViewIfNeeded];
  [vc activate];
  [shell makeKeyAndVisible];
  [vc setNeedsFocusUpdate];
  [vc updateFocusIfNeeded];
}
