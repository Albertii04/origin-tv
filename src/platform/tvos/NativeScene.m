#import "NativeSheets.h"
#include "core/i18n.h"
#include "screens/confirmcard.h"
// UIKit presentation for Origin. The screen models still own layout, account state,
// playback and the destination of every action. No screen readback or rasterised UI.
#include "MPGCBoard.h"
#include "NativeScene.h"
#include "core/app.h"
#include "core/hit.h"
#include "core/keys.h"
#include "remote.h"
#include "screens/board.h"
#include "screens/player.h"
#include "screens/saver.h"
#include "ui/gfx.h"
#import <UIKit/UIKit.h>
extern UIWindow *mp_origin_window(void);
extern const Hit *mp_hit(int i);
extern int gfx_in_target(void);

static UIColor *rgb(uint32_t c) {
  return [UIColor colorWithRed:(c >> 16 & 255) / 255.
                         green:(c >> 8 & 255) / 255.
                          blue:(c & 255) / 255.
                         alpha:(c >> 24) / 255.];
}

// Keep original artwork and the alpha atlas, not per-frame copies of the screen.
@interface MPBitmap : NSObject {
@public
  int width, height, channels;
  NSMutableData *bytes;
  UIImage *photo;
  NSCache *symbols;
}
@end
@implementation MPBitmap
@end
static NSMutableDictionary<NSNumber *, MPBitmap *> *textures;
void mp_pixels_drop(unsigned t) {
  if (t)
    [textures removeObjectForKey:@(t)];
}
void mp_pixels(unsigned t, const unsigned char *p, int w, int h, int ch) {
  if (!t || w <= 0 || h <= 0 || (ch != 1 && ch != 3 && ch != 4))
    return;
  if (!textures)
    textures = [NSMutableDictionary dictionary];
  MPBitmap *b = [MPBitmap new];
  b->width = w;
  b->height = h;
  b->channels = ch;
  NSUInteger n = (NSUInteger)w * h * ch;
  b->bytes = p ? [NSMutableData dataWithBytes:p length:n] : [NSMutableData dataWithLength:n];
  textures[@(t)] = b;
}
void mp_pixels_write(unsigned t, const unsigned char *p, int x, int y, int w, int h, int ch) {
  MPBitmap *b = textures[@(t)];
  if (!p || !b || b->channels != ch || x < 0 || y < 0 || w <= 0 || h <= 0 || x + w > b->width || y + h > b->height)
    return;
  for (int row = 0; row < h; row++)
    memcpy((uint8_t *)b->bytes.mutableBytes + ((y + row) * b->width + x) * ch, p + row * w * ch, w * ch);
  b->photo = nil;
  [b->symbols removeAllObjects];
}
static UIImage *photo(MPBitmap *b) {
  if (b->photo)
    return b->photo;
  CGDataProviderRef data = CGDataProviderCreateWithCFData((__bridge CFDataRef)b->bytes);
  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGImageRef ref = CGImageCreate(b->width, b->height, 8, 8 * b->channels, b->width * b->channels, space,
                                 (CGBitmapInfo)(b->channels == 3 ? kCGImageAlphaNone : kCGImageAlphaLast), data, NULL,
                                 true, kCGRenderingIntentDefault);
  if (ref) {
    b->photo = [UIImage imageWithCGImage:ref];
    CGImageRelease(ref);
  }
  CGColorSpaceRelease(space);
  CGDataProviderRelease(data);
  return b->photo;
}
static UIImage *symbol(MPBitmap *b, CGRect uv) {
  int x = MAX(0, lround(uv.origin.x * b->width)), y = MAX(0, lround(uv.origin.y * b->height));
  int w = MIN(b->width - x, MAX(1, lround(uv.size.width * b->width))),
      h = MIN(b->height - y, MAX(1, lround(uv.size.height * b->height)));
  if (w <= 0 || h <= 0)
    return nil;
  if (!b->symbols) {
    b->symbols = [NSCache new];
    b->symbols.totalCostLimit = 6 * 1024 * 1024;
  }
  NSNumber *key = @(((uint64_t)x << 48) | ((uint64_t)y << 32) | ((uint64_t)w << 16) | h);
  UIImage *image = [b->symbols objectForKey:key];
  if (image)
    return image;
  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGContextRef ctx = CGBitmapContextCreate(NULL, w, h, 8, w * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  if (!ctx)
    return nil;
  uint8_t *dst = CGBitmapContextGetData(ctx);
  const uint8_t *src = b->bytes.bytes;
  for (int row = 0; row < h; row++)
    for (int col = 0; col < w; col++) {
      uint8_t a = src[(row + y) * b->width + x + col];
      memset(dst + 4 * (row * w + col), a, 4);
    }
  CGImageRef ref = CGBitmapContextCreateImage(ctx);
  image = [[UIImage imageWithCGImage:ref] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
  CGImageRelease(ref);
  CGContextRelease(ctx);
  if (image)
    [b->symbols setObject:image forKey:key cost:w * h * 4];
  return image;
}

@interface MPBlock : UIView
@end
@implementation MPBlock
+ (Class)layerClass {
  return CAGradientLayer.class;
}
@end
@interface MPMediaBlock : UIView
@property (nonatomic, readonly) UIImage *liftImage;
- (void)display:(NSInteger)kind parts:(NSArray *)parts artwork:(UIImage *)image value:(double)value;
@end
@interface MPFocusButton : UIButton
@property (nonatomic, strong) MPMediaBlock *source;
@property (nonatomic, assign) Hit binding;
@property (nonatomic, assign) BOOL selectedByModel;
@property (nonatomic, assign) int playerKind;
@property (nonatomic, assign) int playerIndex;
@property (nonatomic, assign) BOOL usedThisFrame;
@property (nonatomic, weak) UIImageView *art;
@property (nonatomic, copy) NSString *faceKey;
@end

@interface MPNavigationController : UIViewController
- (void)show:(UIView *)page movement:(NSInteger)movement origin:(CGPoint)origin;
- (void)update:(NSArray *)items
      identity:(NSArray *)identity
     selection:(NSInteger)selection
      provider:(BOOL)provider
       enabled:(BOOL)enabled
       command:(void (^)(int32_t, int32_t))command;
@end
@interface MPStage : UIViewController
@property (nonatomic, strong) MPNavigationController *navigationHost;
@property (nonatomic, strong) UIView *page;
@property (nonatomic, assign) BOOL navigating;
@property (nonatomic, strong) NSMutableArray<MPFocusButton *> *controls;
@property (nonatomic, strong) NSMutableArray *pool;
@property (nonatomic, strong) UIView *poster;
@property (nonatomic, weak) MPFocusButton *preferred;
@property (nonatomic, assign) int pressed;
@property (nonatomic, assign) BOOL synchronizing;
- (void)commit;
@end
static MPStage *stage;
static UIWindow *canvas;
static BOOL systemTyping;
int mp_scene_owns_remote(void) { return mp_scene_visible() && !systemTyping; }
void mp_keyboard(int active) {
  if (!stage)
    return;
  systemTyping = active;
  if (active)
    [mp_origin_window() makeKeyWindow];
  else
    [canvas makeKeyWindow];
}
UIViewController *mp_presenter(void) { return stage; }
static BOOL recording;
static int modalStart;
static int nodeCount;
static CGRect hole;
static float holeRadius;
static int bindCount;
typedef struct {
  int index;
  BOOL selected;
  char label[256], symbol[48];
  int styled, marked, disabled;
  float hold, opacity;
} Binding;
static Binding bindings[512];
typedef struct {
  CGRect rect;
  int kind, index;
  BOOL selected;
  char label[256], symbol[48];
  int styled, marked, disabled;
  float hold, opacity;
} Target;
static Target targets[256];
static int targetCount;
int mp_scene_visible(void) { return stage && canvas && !canvas.hidden; }
static BOOL drawing(void) { return recording && !gfx_in_target(); }

static BOOL routePending;
static NSInteger routeMotion;
static CGPoint routeOrigin;
static NSMutableArray *destinations;
static NSInteger destination;
static NSArray *previousMenu, *identity;
void mp_brand(UIImage *logo) { identity = @[ logo ?: NSNull.null, @"", @0, @NO ]; }
void mp_account(const char *name, unsigned color, unsigned texture, int guest) {
  MPBitmap *bitmap = texture ? textures[@(texture)] : nil;
  identity = @[ bitmap ? photo(bitmap) : NSNull.null, @(name ?: ""), @(color), @(!!guest) ];
}
void mp_navigate(int movement, float x, float y) {
  routePending = YES;
  routeMotion = movement;
  routeOrigin = CGPointMake(x, y);
}
void mp_destination(int i, const char *label, const char *symbol, float x, float width, int current, int focused,
                    int profile) {
  if (!drawing())
    return;
  if (focused)
    destination = i;
  [destinations addObject:@[ @(i), @(label ?: ""), @(symbol ?: ""), @(x), @(width), @(!!current), @(!!profile) ]];
}
static CGRect frame(float x, float y, float w, float h) {
  float r = x + w, b = y + h;
  gfx_xform_point(&x, &y);
  gfx_xform_point(&r, &b);
  gfx_mirror_span(&x, &r);
  return CGRectStandardize(CGRectMake(x, y, r - x, b - y));
}
static CGRect clip(void) {
  float x, y, w, h;
  CGRect c = CGRectMake(0, 0, 1920, 1080);
  if (gfx_clip_get(&x, &y, &w, &h))
    c = CGRectIntersection(c, CGRectMake(x, y, w, h));
  return c;
}
// Group the artwork, title, gradient and focus highlights so UIKit moves
// them together. The separate video plane stays still when a trailer starts.
static BOOL groupingPoster, inPreview;
static UIView *previewSlot;
@interface MPPreferencesController : UIViewController
- (void)display:(NSString *)title
       language:(NSString *)language
         active:(NSInteger)active
     categories:(NSArray *)categories
           rows:(NSArray *)rows
           hint:(NSString *)hint
        preview:(UIView *)preview
         height:(CGFloat)height
          press:(void (^)(int32_t))press;
@end
static MPPreferencesController *preferences;
static NSMutableArray *settingsPage;
static NSArray *lastPage;

void mp_poster_begin(void) {
  if (!drawing() || UIAccessibilityIsReduceMotionEnabled())
    return;
  if (!stage.poster) {
    UIView *group = [[UIView alloc] initWithFrame:stage.view.bounds];
    group.userInteractionEnabled = NO;
    UIInterpolatingMotionEffect *x =
        [[UIInterpolatingMotionEffect alloc] initWithKeyPath:@"center.x"
                                                        type:UIInterpolatingMotionEffectTypeTiltAlongHorizontalAxis];
    x.minimumRelativeValue = @(-9);
    x.maximumRelativeValue = @9;
    UIInterpolatingMotionEffect *y =
        [[UIInterpolatingMotionEffect alloc] initWithKeyPath:@"center.y"
                                                        type:UIInterpolatingMotionEffectTypeTiltAlongVerticalAxis];
    y.minimumRelativeValue = @(-5);
    y.maximumRelativeValue = @5;
    UIMotionEffectGroup *effect = [UIMotionEffectGroup new];
    effect.motionEffects = @[ x, y ];
    [group addMotionEffect:effect];
    [stage.page addSubview:group];
    stage.poster = group;
  }
  stage.poster.layer.zPosition = nodeCount;
  groupingPoster = YES;
}
void mp_poster_end(void) { groupingPoster = NO; }
static UIView *part(Class cls, CGRect rect, float opacity) {
  if (opacity < .003 || CGRectIsEmpty(rect) ||
      !isfinite(rect.origin.x + rect.origin.y + rect.size.width + rect.size.height))
    return nil;
  CGRect visible = CGRectIntersection(rect, clip());
  if (CGRectIsEmpty(visible))
    return nil;
  NSMutableArray *pool = stage.pool;
  UIView *v = nodeCount < pool.count ? pool[nodeCount] : nil;
  if (v.class != cls) {
    [v removeFromSuperview];
    v = [[cls alloc] initWithFrame:rect];
    v.userInteractionEnabled = NO;
    v.isAccessibilityElement = NO;
    if (nodeCount < pool.count)
      pool[nodeCount] = v;
    else
      [pool addObject:v];
    v.layer.zPosition = nodeCount;
  }
  UIView *container = inPreview ? previewSlot : groupingPoster ? stage.poster : stage.page;
  if (v.superview != container)
    [container addSubview:v];
  nodeCount++;
  v.hidden = NO;
  v.alpha = MIN(1, opacity);
  if (!CGAffineTransformIsIdentity(v.transform))
    v.transform = CGAffineTransformIdentity;
  if (!CGRectEqualToRect(rect, v.frame))
    v.frame = rect;
  if (!CGRectContainsRect(visible, rect)) {
    CALayer *mask = v.layer.mask;
    if (!mask) {
      mask = [CALayer layer];
      mask.backgroundColor = UIColor.blackColor.CGColor;
      v.layer.mask = mask;
    }
    mask.frame = CGRectOffset(visible, -rect.origin.x, -rect.origin.y);
  } else if (v.layer.mask)
    v.layer.mask = nil;
  return v;
}
void mp_tile(UIImage *image, float x, float y, float w, float h) {
  if (!drawing())
    return;
  UIImageView *view = (UIImageView *)part(UIImageView.class, frame(x, y, w, h), gfx_opacity_now());
  view.contentMode = UIViewContentModeScaleToFill;
  view.layer.contentsRect = CGRectMake(0, 0, 1, 1);
  view.layer.cornerRadius = 0;
  view.clipsToBounds = NO;
  // The pool reuses views in paint order. Never crossfade unrelated tiles when their draw order changes.
  if (view.image != image)
    view.image = image;
}
// Dedicated class so a recycled sheet cannot inherit the dock's glass style.
@interface MPDock : UIVisualEffectView
@end
@implementation MPDock
@end
void mp_dock(float x, float y, float w, float h) {
  if (!drawing())
    return;
  MPDock *dock = (MPDock *)part(MPDock.class, frame(x, y, w, h), gfx_opacity_now());
  if (!dock || dock.effect)
    return;
  if (@available(tvOS 26.0, *)) {
    dock.cornerConfiguration = [UICornerConfiguration configurationWithUniformRadius:[UICornerRadius fixedRadius:42]];
    dock.effect = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
  } else {
    dock.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleDark];
    dock.layer.cornerRadius = 42;
    dock.clipsToBounds = YES;
    dock.layer.borderWidth = 1;
    dock.layer.borderColor = [UIColor colorWithWhite:1 alpha:.16].CGColor;
    dock.contentView.backgroundColor = [UIColor colorWithWhite:1 alpha:.075];
  }
}
// Keep only the two source photos used during a screensaver dissolve.
// Offscreen GPU targets are not images that SwiftUI can present.
static UIImage *ambientPhotos[2];
int mp_ambient_store(int slot, unsigned texture) {
  if (slot < 0 || slot > 1)
    return 0;
  MPBitmap *bitmap = texture ? textures[@(texture)] : nil;
  ambientPhotos[slot] = bitmap ? photo(bitmap) : nil;
  return ambientPhotos[slot] != nil;
}
int mp_ambient_draw(int slot, float x, float y, float w, float h, float opacity) {
  if (!drawing() || slot < 0 || slot > 1 || !ambientPhotos[slot])
    return 0;
  CGRect box = UIAccessibilityIsReduceMotionEnabled() ? stage.view.bounds : frame(x, y, w, h);
  MPMediaBlock *art = (MPMediaBlock *)part(MPMediaBlock.class, box, opacity * gfx_opacity_now());
  [art display:MP_VIEW_BACKDROP parts:@[] artwork:ambientPhotos[slot] value:0];
  return 1;
}
int mp_material(float x, float y, float w, float h, float radius) {
  if (!drawing())
    return 0;
  UIVisualEffectView *panel =
      (UIVisualEffectView *)part(UIVisualEffectView.class, frame(x, y, w, h), gfx_opacity_now());
  if (!panel)
    return 1;
  if (!panel.effect)
    panel.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleDark];
  panel.layer.cornerRadius = radius;
  panel.clipsToBounds = YES;
  panel.contentView.backgroundColor = [UIColor colorWithWhite:.075 alpha:.74];
  return 1;
}
int mp_progress(float x, float y, float w, float h, float fraction, uint32_t color) {
  if (!drawing())
    return 0;
  CGRect f = frame(x, y, w, h);
  UIProgressView *bar = (UIProgressView *)part(UIProgressView.class, f, gfx_opacity_now());
  if (bar) {
    bar.trackTintColor = UIColor.clearColor;
    bar.progressTintColor = rgb(color);
    bar.center = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
    bar.transform = CGAffineTransformMakeScale(1, f.size.height / MAX(1, bar.bounds.size.height));
    [bar setProgress:MIN(1, MAX(0, fraction)) animated:NO];
  }
  return 1;
}
static NSString *symbolName(const char *key) {
  if (!key)
    return nil;
  static NSDictionary *names;
  if (!names)
    names = @{
      @"similar" : @"rectangle.stack",
      @"reviews" : @"star.bubble",
      @"info" : @"info.circle",
      @"eyeOff" : @"eye.slash.fill",
      @"p_play" : @"play.fill",
      @"p_pause" : @"pause.fill",
      @"p_skip" : @"forward.fill",
      @"p_next" : @"forward.end.fill",
      @"restart" : @"arrow.counterclockwise",
      @"p_eps" : @"rectangle.stack.fill",
      @"p_src" : @"square.3.layers.3d",
      @"p_aud" : @"speaker.wave.2.fill",
      @"p_subs" : @"captions.bubble.fill",
      @"p_asp" : @"arrow.up.left.and.arrow.down.right",
      @"play" : @"play.fill",
      @"trailer" : @"video.fill",
      @"shuffle" : @"shuffle",
      @"eye" : @"eye.fill",
      @"eye_off" : @"eye.slash.fill",
      @"plus" : @"plus",
      @"check" : @"checkmark",
      @"star" : @"star.fill",
      @"profile" : @"person.crop.circle.fill",
      @"list" : @"list.bullet"
    };
  return names[@(key)];
}
int mp_symbol(const char *key, float x, float y, float size, uint32_t color) {
  if (!key || !drawing())
    return 0;
  NSString *name = symbolName(key);
  if (!name)
    return 0;
  UIImage *glyph = [UIImage systemImageNamed:name];
  if (!glyph)
    return 0;
  UIImageView *v =
      (UIImageView *)part(UIImageView.class, frame(x, y, size, size), (color >> 24) / 255. * gfx_opacity_now());
  v.contentMode = UIViewContentModeScaleAspectFit;
  v.layer.contentsRect = CGRectMake(0, 0, 1, 1);
  v.layer.cornerRadius = 0;
  v.clipsToBounds = NO;
  v.image = glyph;
  v.tintColor = rgb(color | 0xff000000);
  return 1;
}
int mp_shape(float x, float y, float w, float h, float radius, uint32_t a, uint32_t b, int horizontal, float stroke,
             float blur) {
  if (!drawing())
    return 0;
  if (!((a | b) >> 24) || w <= 0 || h <= 0)
    return 1;
  CGRect rect = frame(x, y, w, h);
  MPBlock *v = (MPBlock *)part(MPBlock.class, rect, gfx_opacity_now());
  if (!v)
    return 1;
  CAGradientLayer *l = (CAGradientLayer *)v.layer;
  l.cornerRadius = MIN(MIN(rect.size.width, rect.size.height) / 2, MAX(0, radius * rect.size.width / w));
  l.borderWidth = stroke;
  l.borderColor = stroke ? rgb(a).CGColor : nil;
  l.shadowOpacity = blur ? 1 : 0;
  if (blur) {
    l.shadowColor = rgb(a).CGColor;
    l.shadowRadius = blur * .5;
    l.shadowOffset = CGSizeZero;
    l.shadowPath = [UIBezierPath bezierPathWithRoundedRect:v.bounds cornerRadius:l.cornerRadius].CGPath;
  }
  l.locations = nil;
  if (a == b) {
    l.colors = nil;
    l.backgroundColor = (stroke || blur) ? nil : rgb(a).CGColor;
  } else {
    l.backgroundColor = nil;
    l.colors = @[ (id)rgb(a).CGColor, (id)rgb(b).CGColor ];
    // A wide poster's overlay covers the full picture. Keep the sky clear
    // and build contrast only towards the bottom, under the title.
    if (!horizontal && a == 0 && !(b & 0xffffff) && h > 400 && radius > 0) {
      l.colors = @[ (id)rgb(a).CGColor, (id)rgb(a).CGColor, (id)rgb(b).CGColor ];
      l.locations = @[ @0, @.38, @1 ];
    }
    l.startPoint = CGPointZero;
    l.endPoint = horizontal ? CGPointMake(1, 0) : CGPointMake(0, 1);
  }
  return 1;
}
int mp_picture(unsigned t, float x, float y, float w, float h, float radius, uint32_t c, float u, float v, float u1,
               float v1, float angle) {
  if (!drawing())
    return 0;
  MPBitmap *bitmap = textures[@(t)];
  if (!bitmap)
    return 0; // Backend-owned video surfaces remain on their own plane.
  CGRect rect = frame(x, y, w, h);
  UIImageView *view = (UIImageView *)part(UIImageView.class, rect, (c >> 24) / 255. * gfx_opacity_now());
  if (!view)
    return 1;
  CGRect uv = CGRectStandardize(CGRectMake(u, v, u1 - u, v1 - v));
  BOOL alpha = bitmap->channels == 1;
  UIImage *image = alpha ? symbol(bitmap, uv) : photo(bitmap);
  view.contentMode = UIViewContentModeScaleToFill;
  if (view.image != image)
    view.image = image;
  if (alpha)
    view.tintColor = rgb(c | 0xff000000);
  view.layer.contentsRect = alpha ? CGRectMake(0, 0, 1, 1) : uv;
  view.layer.cornerRadius = MAX(0, radius);
  view.clipsToBounds = radius > 0;
  if (angle || u > u1 || v > v1)
    view.transform =
        CGAffineTransformScale(CGAffineTransformMakeRotation(angle * M_PI / 180.), u > u1 ? -1 : 1, v > v1 ? -1 : 1);
  return 1;
}
int mp_text(const char *text, float x, float y, float width, float height, float px, int weight, uint32_t color,
            float tracking, int align) {
  if (!drawing())
    return 0;
  if (!text || !*text || width <= 0 || height <= 0)
    return 1;
  CGRect f = frame(x, y, width + 2, height);
  UILabel *label = (UILabel *)part(UILabel.class, f, (color >> 24) / 255. * gfx_opacity_now());
  if (!label)
    return 1;
  NSString *title = [NSString stringWithUTF8String:text] ?: @"";
  CGFloat size = f.size.height / height * px;
  UIFontWeight fw = weight >= 800   ? UIFontWeightHeavy
                    : weight >= 700 ? UIFontWeightBold
                    : weight >= 600 ? UIFontWeightSemibold
                    : weight >= 500 ? UIFontWeightMedium
                                    : UIFontWeightRegular;
  label.font = [UIFont systemFontOfSize:MAX(1, size) weight:fw];
  label.textColor = rgb(color | 0xff000000);
  label.textAlignment = align == 1 ? NSTextAlignmentCenter : align == 2 ? NSTextAlignmentRight : NSTextAlignmentLeft;
  label.adjustsFontSizeToFitWidth = YES;
  label.minimumScaleFactor = .74;
  if (tracking || (label.attributedText.length && [label.attributedText attribute:NSKernAttributeName
                                                                          atIndex:0
                                                                   effectiveRange:nil]))
    label.attributedText = [[NSAttributedString alloc] initWithString:title
                                                           attributes:@{
                                                             NSFontAttributeName : label.font,
                                                             NSForegroundColorAttributeName : label.textColor,
                                                             NSKernAttributeName : @(tracking)
                                                           }];
  else
    label.text = title;
  return 1;
}
void mp_cutout(float x, float y, float w, float h, float r, float a) {
  if (!drawing() || a < .08)
    return;
  hole = frame(x, y, w, h);
  holeRadius = r;
}
void mp_scene_modal(void) { modalStart = hit_count(); }
void mp_binding(int selected, const char *label) {
  if (!recording || bindCount >= 512)
    return;
  Binding *b = &bindings[bindCount++];
  *b = (Binding){0};
  b->index = hit_count() - 1;
  b->selected = selected;
  snprintf(b->label, sizeof b->label, "%s", label ?: "");
}
void mp_player_target(float x, float y, float w, float h, int kind, int index, int selected, const char *label) {
  if (!drawing() || targetCount >= 256 || w <= 0 || h <= 0)
    return;
  Target *t = &targets[targetCount++];
  *t = (Target){0};
  t->rect = CGRectIntersection(clip(), frame(x, y, w, h));
  t->kind = kind;
  t->index = index;
  t->selected = selected;
  snprintf(t->label, sizeof t->label, "%s", label ?: "");
}

void mp_action(const char *symbol, int marked, float hold) {
  if (!drawing() || !bindCount)
    return;
  Binding *b = &bindings[bindCount - 1];
  if (b->index != hit_count() - 1)
    return;
  b->styled = 1;
  b->marked = marked;
  b->hold = hold;
  b->opacity = gfx_opacity_now();
  snprintf(b->symbol, sizeof b->symbol, "%s", symbol ?: "");
}
void mp_transport(float x, float y, float w, float h, int index, int selected, int enabled, const char *label,
                  const char *symbol) {
  int before = targetCount;
  mp_player_target(x, y, w, h, 1, index, selected, label);
  if (before == targetCount)
    return;
  Target *t = &targets[before];
  t->styled = 1;
  t->disabled = !enabled;
  t->opacity = gfx_opacity_now();
  snprintf(t->symbol, sizeof t->symbol, "%s", symbol ?: "");
}
void mp_prompt(float x, float y, float w, float h, int index, int selected, int enabled, const char *label,
               const char *symbol, float progress) {
  int before = targetCount;
  mp_transport(x, y, w, h, index, selected, enabled, label, symbol);
  if (before < targetCount) {
    targets[before].kind = 21;
    targets[before].hold = progress;
  }
}
static int direction(UIFocusHeading heading) {
  if (heading & UIFocusHeadingUp)
    return K_UP;
  if (heading & UIFocusHeadingDown)
    return K_DOWN;
  if (heading & UIFocusHeadingLeft)
    return K_LEFT;
  if (heading & UIFocusHeadingRight)
    return K_RIGHT;
  return 0;
}
static void step(int k) {
  if (!k || app_away())
    return;
  app_key(k, 1, 0);
  app_key(k, 0, 0);
}
static int command(UIPressType type) {
  switch (type) {
  case UIPressTypeSelect:
    return K_OK;
  case UIPressTypeMenu:
    return K_BACK;
  case UIPressTypePlayPause:
    return K_PLAYPAUSE;
  default:
    return 0;
  }
}
@implementation MPFocusButton
- (BOOL)canBecomeFocused {
  return !self.hidden && self.enabled && self.userInteractionEnabled && self.alpha > .02;
}
- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
  for (UIPress *p in presses) {
    int k = command(p.type);
    if (k) {
      if (!stage.pressed) {
        stage.pressed = k;
        app_key(k, 1, 0);
      }
      return;
    }
  }
  [super pressesBegan:presses withEvent:event];
}
- (void)pressesEnded:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
  for (UIPress *p in presses) {
    int k = command(p.type);
    if (k) {
      if (stage.pressed == k) {
        stage.pressed = 0;
        app_key(k, 0, 0);
      }
      return;
    }
  }
  [super pressesEnded:presses withEvent:event];
}
- (void)pressesCancelled:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
  if (stage.pressed) {
    int k = stage.pressed;
    stage.pressed = 0;
    app_key(k, 0, 0);
  }
  [super pressesCancelled:presses withEvent:event];
}
- (BOOL)accessibilityActivate {
  Hit h = self.binding;
  if (h.focus)
    h.focus(h.a, h.b);
  if (h.act)
    h.act(h.a, h.b);
  else
    step(K_OK);
  return YES;
}
@end

static void styleAction(MPFocusButton *b, const char *symbol, BOOL marked, float hold, float opacity,
                        BOOL interactive) {
  if (!b)
    return;
  b.alpha = opacity;
  b.userInteractionEnabled = interactive;
  BOOL selected = b.selectedByModel;
  b.layer.cornerRadius = b.bounds.size.height / 2;
  b.layer.cornerCurve = kCACornerCurveContinuous;
  b.clipsToBounds = YES;
  NSString *title = b.accessibilityLabel ?: @"";
  BOOL showText = !*symbol || b.playerKind == 21 || (selected && b.bounds.size.width > 110);
  if (!b.source) {
    b.source = [[MPMediaBlock alloc] initWithFrame:b.bounds];
    b.source.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    b.source.userInteractionEnabled = NO;
    [b addSubview:b.source];
  }
  [b.source display:MP_VIEW_ACTION
              parts:@[
                showText ? title : @"", *symbol ? (symbolName(symbol) ?: @"ellipsis") : @"", selected ? @"1" : @"0",
                marked ? @"1" : @"0", b.bounds.size.height > 90 ? @"1" : @"0"
              ]
            artwork:nil
              value:hold];
}

#include "NativeOptions.inc"
int mp_detail_block(int kind, float x, float y, float width, float height, const char *const *fields, int count,
                    unsigned texture, double value) {
  if (!drawing())
    return 0;
  MPMediaBlock *v = (MPMediaBlock *)part(MPMediaBlock.class, frame(x, y, width, height), gfx_opacity_now());
  if (!v)
    return 1;
  NSMutableArray *parts = [NSMutableArray array];
  for (int i = 0; i < count; i++)
    [parts addObject:mpString(fields[i])];
  MPBitmap *bitmap = texture ? textures[@(texture)] : nil;
  v.layer.cornerRadius = 0;
  UIImage *image = nil;
  if (bitmap)
    image = bitmap->channels == 1 ? symbol(bitmap, CGRectMake(0, 0, 1, 1)) : photo(bitmap);
  [v display:kind parts:parts artwork:image value:value];
  return 1;
}

int mp_tabs(float y, float height, const MPTab *tabs, int count, int focused) {
  if (!drawing())
    return 0;
  MPMediaBlock *bar = (MPMediaBlock *)part(MPMediaBlock.class, frame(0, y, 1920, height), gfx_opacity_now());
  if (!bar)
    return 1;
  NSMutableArray *fields = [NSMutableArray arrayWithCapacity:count * 5];
  for (int i = 0; i < count; ++i) {
    MPTab t = tabs[i];
    [fields addObjectsFromArray:@[
      mpString(t.label), mpString(t.symbol), @(t.x).stringValue, @(t.width).stringValue, t.current ? @"1" : @"0"
    ]];
  }
  [bar display:MP_VIEW_TABS parts:fields artwork:nil value:focused];
  return 1;
}
void mp_program(UIImage *background, NSArray *fields, BOOL focused, float x, float y, float w, float h) {
  if (!drawing())
    return;
  MPMediaBlock *v = (MPMediaBlock *)part(MPMediaBlock.class, frame(x, y, w, h), gfx_opacity_now());
  v.layer.cornerRadius = 0;
  [v display:MP_VIEW_PROGRAM parts:fields artwork:background value:focused ? 1.0 + app_hold_progress() : 0];
}
void mp_filter_tile(NSString *name, BOOL chosen, BOOL focused, float x, float y, float w, float h) {
  if (!drawing())
    return;
  MPMediaBlock *v = (MPMediaBlock *)part(MPMediaBlock.class, frame(x, y, w, h), gfx_opacity_now());
  [v display:MP_VIEW_FILTER parts:@[ name ?: @"", chosen ? @"1" : @"0" ] artwork:nil value:focused];
}

static MPSheetController *sheet;
static NSArray *sheetData, *shownSheet;
static MPSheetChoice sheetChoice;
static Screen *sheetOwner;
int mp_sheet(int menu, const char *title, const char *body, const char *const *labels, int count, int initial,
             MPSheetChoice select) {
  if (!drawing() || !app_overlay || !count || systemTyping)
    return 0;
  NSMutableArray *choices = [NSMutableArray arrayWithCapacity:count];
  for (int i = 0; i < count; ++i)
    [choices addObject:mpString(labels[i])];
  sheetData = @[ mpString(title), mpString(body), choices, @(menu), @(initial) ];
  sheetChoice = select;
  sheetOwner = app_overlay;
  return 1;
}
static void commitSheet(MPStage *owner) {
  if (sheetData == shownSheet || [sheetData isEqual:shownSheet])
    return;
  if (sheet) {
    [sheet willMoveToParentViewController:nil];
    [sheet.view removeFromSuperview];
    [sheet removeFromParentViewController];
    sheet = nil;
  }
  shownSheet = sheetData;
  if (sheetData) {
    sheet = [MPSheetController new];
    __weak MPSheetController *source = sheet;
    [owner addChildViewController:sheet];
    sheet.view.frame = owner.view.bounds;
    sheet.view.layer.zPosition = 20000;
    [sheet display:sheetData[0]
          subtitle:sheetData[1]
           choices:sheetData[2]
              menu:[sheetData[3] boolValue]
           initial:[sheetData[4] integerValue]
            choose:^(int32_t i) {
              if (!source || sheet != source || !sheetChoice || sheetOwner != app_overlay)
                return;
              app_touch();
              MPSheetChoice action = sheetChoice;
              sheetChoice = NULL;
              action(i);
            }];
    [owner.view addSubview:sheet.view];
    [sheet didMoveToParentViewController:owner];
  }
  preferences.view.userInteractionEnabled = !sheet;
  preferences.view.accessibilityElementsHidden = sheet != nil;
  [owner setNeedsFocusUpdate];
}

int mp_settings(const char *title, int active, const char *hint, float height) {
  if (!drawing() || (app_overlay && app_overlay != &confirmCard) || saver_covers() || player_open() || topNav.active ||
      systemTyping)
    return 0;
  settingsPage =
      [@[ mpString(title), @(active), [NSMutableArray array], [NSMutableArray array], mpString(hint), @(height) ]
          mutableCopy];
  if (height > 0) {
    if (!previewSlot)
      previewSlot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 980, height)];
    inPreview = YES;
  }
  return 1;
}
void mp_setting_row(int i, const char *label, const char *detail, const char *value, const char *symbol, int style) {
  [settingsPage[i < 1000 ? 2 : 3]
      addObject:@[ @(i), mpString(label), mpString(detail), mpString(value), mpString(symbol), @(style) ]];
}
void mp_settings_end(void) { inPreview = NO; }

static void commitPreferences(MPStage *owner) {
  if (!settingsPage) {
    if (preferences) {
      [preferences willMoveToParentViewController:nil];
      [preferences.view removeFromSuperview];
      [preferences removeFromParentViewController];
      preferences = nil;
      lastPage = nil;
      previewSlot = nil;
    }
    return;
  }
  if ([settingsPage isEqual:lastPage])
    return;
  lastPage = settingsPage;
  if (!preferences) {
    preferences = [MPPreferencesController new];
    [owner addChildViewController:preferences];
    preferences.view.frame = owner.view.bounds;
    preferences.view.backgroundColor = UIColor.clearColor;
    preferences.view.layer.zPosition = 15000;
    [owner.view addSubview:preferences.view];
    [preferences didMoveToParentViewController:owner];
  }
  CGFloat height = [settingsPage[5] doubleValue];
  [preferences display:settingsPage[0]
              language:mpString(i18n_lang())
                active:[settingsPage[1] integerValue]
            categories:settingsPage[2]
                  rows:settingsPage[3]
                  hint:settingsPage[4]
               preview:height > 0 ? previewSlot : nil
                height:height
                 press:^(int32_t i) {
                   const int keys[] = {K_UP, K_DOWN, K_LEFT, K_RIGHT, K_OK, K_BACK};
                   if (preferences && SCR == SCR_SET && !app_overlay && i >= 0 && i < 6)
                     step(keys[i]);
                   else if (preferences && i >= 10000)
                     tv_preferences_input(i);
                 }];
}

@interface MPTimelineController : UIViewController
- (void)display:(NSString *)elapsed
      remaining:(NSString *)remaining
         offset:(NSString *)offset
       fraction:(double)fraction
       buffered:(double)buffered
       segments:(NSArray *)segments
    highlighted:(BOOL)focused;
@end
static MPTimelineController *timeline;
static BOOL timelineUsed;
int mp_timeline(float center, double duration, double position, double buffered, int focus, const char *elapsed,
                const char *remaining, const char *offset, const double *marks) {
  if (!drawing())
    return 0;
  if (stage.presentedViewController)
    return 1;
  if (!timeline) {
    timeline = [MPTimelineController new];
    [stage addChildViewController:timeline];
    timeline.view.backgroundColor = UIColor.clearColor;
    [stage.view addSubview:timeline.view];
    [timeline didMoveToParentViewController:stage];
  }
  CGRect box = frame(60, center - 40, 1800, 80);
  timelineUsed = YES;
  timeline.view.layer.zPosition = 9000;
  timeline.view.frame = box;
  timeline.view.alpha = gfx_opacity_now();
  timeline.view.hidden = NO;
  NSMutableArray *segments = [NSMutableArray array];
  if (duration > 0) {
    for (int i = 0; i < 6; i += 2) {
      if (marks[i] >= 0 && marks[i] < duration && marks[i + 1] > marks[i]) {
        [segments addObject:@(marks[i] / duration)];
        [segments addObject:@(MIN(1, marks[i + 1] / duration))];
      }
    }
  }
  [timeline display:mpString(elapsed)
          remaining:mpString(remaining)
             offset:mpString(offset)
           fraction:duration > 0 ? fmin(1, fmax(0, position / duration)) : 0
           buffered:duration > 0 ? fmin(1, fmax(0, buffered / duration)) : 0
           segments:segments
        highlighted:focus];
  return 1;
}
static void finishTimeline(void) {
  if (timeline && !timelineUsed) {
    timeline.view.hidden = YES;
    if (!player_open() || !stage) {
      [timeline willMoveToParentViewController:nil];
      [timeline.view removeFromSuperview];
      [timeline removeFromParentViewController];
      timeline = nil;
    }
  }
}

@interface MPScrubPan : UIPanGestureRecognizer <UIGestureRecognizerDelegate>
@end
@implementation MPScrubPan
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
  CGPoint v = [self velocityInView:self.view];
  return mp_scrub_ready() && !stage.presentedViewController && fabs(v.x) > fabs(v.y) * 1.5;
}
@end

@implementation MPStage
- (void)scrub:(MPScrubPan *)pan {
  if (pan.state == UIGestureRecognizerStateBegan)
    mp_scrub(0, 0);
  else if (pan.state == UIGestureRecognizerStateChanged)
    mp_scrub(1, [pan translationInView:self.view].x);
  else if (pan.state == UIGestureRecognizerStateEnded)
    mp_scrub(2, [pan translationInView:self.view].x);
  else
    mp_scrub(3, 0);
}
- (void)viewDidLoad {
  [super viewDidLoad];
  MPScrubPan *pan = [[MPScrubPan alloc] initWithTarget:self action:@selector(scrub:)];
  pan.allowedTouchTypes = @[ @(UITouchTypeIndirect) ];
  pan.delegate = pan;
  [self.view addGestureRecognizer:pan];
  _navigationHost = [MPNavigationController new];
  [self addChildViewController:_navigationHost];
  _navigationHost.view.frame = self.view.bounds;
  _navigationHost.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  _navigationHost.view.backgroundColor = UIColor.clearColor;
  [self.view addSubview:_navigationHost.view];
  [_navigationHost didMoveToParentViewController:self];
  self.view.backgroundColor = UIColor.clearColor;
  self.view.opaque = NO;
  self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
  [NSNotificationCenter.defaultCenter addObserver:self
                                         selector:@selector(boundary:)
                                             name:UIFocusMovementDidFailNotification
                                           object:nil];
}
- (void)beginPage {
  if (_pressed) {
    int key = _pressed;
    _pressed = 0;
    app_key(key, 0, 0);
  }
  _synchronizing = YES;
  _page = [[UIView alloc] initWithFrame:self.view.bounds];
  _controls = [NSMutableArray array];
  _pool = [NSMutableArray array];
  _poster = nil;
  _preferred = nil;
  [_navigationHost show:_page movement:routeMotion origin:routeOrigin];
  _synchronizing = NO;
  routePending = NO;
}
- (void)updateNavigation {
  BOOL provider = mpgc_in_provider();
  BOOL active = topNav.active && destination >= 0 && !sheet && !preferences && !optionFrame && !app_overlay &&
                !player_open() && !saver_covers() && !systemTyping;
  NSArray *items = player_open() || saver_covers() || preferences || optionFrame ? @[] : destinations;
  NSArray *state = @[ items, identity, @(destination), @(provider), @(active) ];
  if ([state isEqual:previousMenu])
    return;
  previousMenu = state;
  BOOL changed = _navigating != active;
  _navigating = active;
  _page.userInteractionEnabled = !active;
  [_navigationHost update:items
                 identity:identity
                selection:destination
                 provider:provider
                  enabled:active
                  command:^(int32_t command, int32_t item) {
                    if (!stage.navigating || stage.presentedViewController || systemTyping || app_overlay ||
                        !topNav.active || provider != mpgc_in_provider())
                      return;
                    if (command < 2)
                      tv_nav_target(item, command);
                    else
                      step(command == 2 ? K_DOWN : command == 4 ? K_PLAYPAUSE : K_BACK);
                  }];
  if (changed)
    [self setNeedsFocusUpdate];
}
- (NSArray *)preferredFocusEnvironments {
  if (sheet)
    return @[ sheet ];
  if (preferences)
    return @[ preferences ];
  if (_navigating)
    return @[ _navigationHost ];
  return _preferred ? @[ _preferred ] : [super preferredFocusEnvironments];
}
- (void)boundary:(NSNotification *)note {
  UIFocusUpdateContext *ctx = note.userInfo[UIFocusUpdateContextKey];
  if (preferences && !sheet && !app_overlay && !systemTyping && !self.presentedViewController &&
      [ctx.previouslyFocusedView isDescendantOfView:preferences.view]) {
    // Let List own vertical focus. Keep the remote shortcuts when no
    // horizontal neighbour exists, including quick changes to a setting.
    int key = direction(ctx.focusHeading);
    if (key == K_LEFT || key == K_RIGHT)
      step(key);
    return;
  }
  if (!_synchronizing && mp_scene_visible() && [ctx.previouslyFocusedView isKindOfClass:MPFocusButton.class])
    step(direction(ctx.focusHeading));
}
- (void)didUpdateFocusInContext:(UIFocusUpdateContext *)ctx
       withAnimationCoordinator:(UIFocusAnimationCoordinator *)coordinator {
  [super didUpdateFocusInContext:ctx withAnimationCoordinator:coordinator];
  if (_synchronizing || !mp_scene_visible())
    return;
  MPFocusButton *b = (MPFocusButton *)ctx.nextFocusedView;
  if (![b isKindOfClass:MPFocusButton.class])
    return;
  int key = direction(ctx.focusHeading);
  if (!key)
    return;
  // Respect Origin's logical neighbours (sliding rows, wrapping tabs, pending holds).
  // UIKit chooses the target and supplies repeat, velocity and the tilt animation.
  if (b.playerKind || saver_on() || !b.binding.focus || b.binding.nav || _preferred.selectedByModel) {
    step(key);
  } else {
    Hit hit = b.binding;
    app_touch();
    hit.focus(hit.a, hit.b);
  }
}
- (MPFocusButton *)button:(CGRect)box
                      hit:(Hit)hit
                     kind:(int)kind
                    index:(int)index
                   active:(BOOL)active
                    label:(NSString *)label {
  CGRect visible = CGRectIntersection(box, self.view.bounds);
  if (visible.size.width < 8 || visible.size.height < 8 || CGRectIsEmpty(visible))
    return nil;
  MPFocusButton *button = nil;
  for (MPFocusButton *b in _controls) {
    Hit h = b.binding;
    if (!b.usedThisFrame && b.playerKind == kind && b.playerIndex == index && hit_same(&hit, &h)) {
      button = b;
      break;
    }
  }
  if (!button) {
    button = [MPFocusButton buttonWithType:UIButtonTypeCustom];
    button.clipsToBounds = NO;
    button.isAccessibilityElement = YES;
    button.accessibilityTraits = UIAccessibilityTraitButton;
    button.backgroundColor = UIColor.clearColor;
    [self.page addSubview:button];
    [_controls addObject:button];
  }
  button.hidden = NO;
  button.usedThisFrame = YES;
  button.playerKind = kind;
  button.playerIndex = index;
  button.binding = hit;
  button.selectedByModel = active;
  button.frame = visible;
  button.layer.zPosition = 10000;
  if (active || (!_preferred && !hit.nav))
    _preferred = button;
  if (hit.nav && hit.a == NAV_SET)
    label = mpString(T("Profiles"));
  if (hit.nav && hit.a == NAV_SEARCH)
    label = mpString(T("Search"));
  if (!label.length && SCR != SCR_LOGIN) {
    for (int i = nodeCount - 1; i >= 0; i--) {
      UILabel *v = _pool[i];
      if ([v isKindOfClass:UILabel.class] && CGRectContainsPoint(visible, v.center) && v.text.length) {
        label = v.text;
        break;
      }
    }
  }
  button.accessibilityLabel = label.length ? label : nil;
  button.accessibilityTraits = UIAccessibilityTraitButton | (active ? UIAccessibilityTraitSelected : 0);
  return button;
}
- (void)commit {
  for (NSUInteger i = nodeCount; i < _pool.count; i++) {
    UIView *v = _pool[i];
    v.hidden = YES;
    if ([v isKindOfClass:UIImageView.class])
      ((UIImageView *)v).image = nil;
  }
  while (_pool.count > nodeCount + 70) {
    [[_pool lastObject] removeFromSuperview];
    [_pool removeLastObject];
  }
  if (!CGRectIsEmpty(hole)) {
    CAShapeLayer *mask = (CAShapeLayer *)self.view.layer.mask;
    if (!mask) {
      mask = [CAShapeLayer layer];
      mask.fillRule = kCAFillRuleEvenOdd;
      self.view.layer.mask = mask;
    }
    mask.frame = self.view.bounds;
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:self.view.bounds];
    [path appendPath:[UIBezierPath bezierPathWithRoundedRect:hole cornerRadius:holeRadius]];
    mask.path = path.CGPath;
  } else
    self.view.layer.mask = nil;
  BOOL creatingSettings = settingsPage && !preferences;
  commitPreferences(self);
  commitSheet(self);
  [self updateNavigation];
  MPFocusButton *old = _preferred;
  _preferred = nil;
  for (MPFocusButton *b in _controls)
    b.usedThisFrame = NO;
  if (player_open()) {
    for (int i = 0; i < targetCount; i++) {
      Target *t = &targets[i];
      MPFocusButton *btn = [self button:t->rect
                                    hit:(Hit){0}
                                   kind:t->kind
                                  index:t->index
                                 active:t->selected
                                  label:@(t->label)];
      if (t->styled)
        styleAction(btn, t->symbol, NO, t->hold, t->opacity, !t->disabled);
    }
  } else if (!sheet && !preferences && !saver_covers()) {
    for (int i = optionFrame ? 0 : modalStart; i < hit_count(); i++) {
      const Hit *hit = mp_hit(i);
      if (!hit || hit->nav || hit->shield || (!hit->focus && !hit->act) || (hit->w > 1500 && hit->h > 450))
        continue;
      BOOL active = hit->nav && topNav.active && topNav.idx == hit->a;
      NSString *name = nil;
      Binding *binding = NULL;
      for (int j = bindCount - 1; j >= 0; j--)
        if (bindings[j].index == i) {
          binding = &bindings[j];
          active = bindings[j].selected;
          name = @(bindings[j].label);
          break;
        }
      if (i < modalStart && !(binding && binding->styled))
        continue;
      MPFocusButton *btn = [self button:CGRectMake(hit->x, hit->y, hit->w, hit->h)
                                    hit:*hit
                                   kind:0
                                  index:0
                                 active:active
                                  label:name];
      if (binding && binding->styled)
        styleAction(btn, binding->symbol, binding->marked, binding->hold, binding->opacity, i >= modalStart);
    }
  }
  MPFocusButton *choice = commitOptions(self);
  if (choice)
    _preferred = choice;
  if (!_preferred || !_preferred.userInteractionEnabled)
    for (MPFocusButton *b in _controls)
      if (b.usedThisFrame && b.userInteractionEnabled) {
        _preferred = b;
        break;
      }
  if (!sheet && !preferences && (!_preferred || !_preferred.userInteractionEnabled))
    [self button:CGRectMake(740, 480, 440, 120)
             hit:(Hit){0}
            kind:-1
           index:0
          active:YES
           label:player_open() ? @"Reproductor" : @"MPGC.TV"];
  for (NSInteger i = _controls.count - 1; i >= 0; i--) {
    MPFocusButton *b = _controls[i];
    if (!b.usedThisFrame) {
      if (b.focused && self.pressed) {
        int k = self.pressed;
        self.pressed = 0;
        dispatch_async(dispatch_get_main_queue(), ^{
          app_key(k, 0, 0);
        });
      }
      [b removeFromSuperview];
      [_controls removeObjectAtIndex:i];
      continue;
    }
    // A native UIImageView belongs to each poster control. tvOS supplies parallax
    // and the press animation. Keep labels and badges above their artwork.
    UIImageView *art = b.art;
    BOOL found = NO;
    // The expanded title is composed of artwork, a gradient, badges and a
    // video cutout. Never let tvOS scale its bitmap independently of the rest.
    BOOL cinematic = (b.bounds.size.height >= 350 && b.bounds.size.width > 300) ||
                     (SCR == SCR_HOME && b.bounds.size.height > 220 && b.bounds.size.width > 400) ||
                     (SCR == SCR_DISC && board_is_live());
    if (!cinematic && !b.playerKind && !b.binding.nav && b.bounds.size.height > 96 &&
        !CGRectIntersectsRect(b.frame, hole) && !UIAccessibilityIsReduceMotionEnabled()) {
      for (int j = nodeCount - 1; j >= 0; j--) {
        UIView *v = _pool[j];
        if (v.superview == self.poster || v.alpha < .85 || v.hidden)
          continue;
        UIImage *photo = [v isKindOfClass:UIImageView.class]    ? ((UIImageView *)v).image
                         : [v isKindOfClass:MPMediaBlock.class] ? ((MPMediaBlock *)v).liftImage
                                                                : nil;
        if (!photo || photo.renderingMode == UIImageRenderingModeAlwaysTemplate)
          continue;
        CGRect f = v.frame;
        if (!CGRectContainsPoint(b.frame, v.center) || f.size.width < .67 * b.bounds.size.width ||
            f.size.width > 1.3 * b.bounds.size.width || f.size.height < .51 * b.bounds.size.height ||
            f.size.height > 1.32 * b.bounds.size.height || v.layer.mask)
          continue;
        if (!art) {
          art = [[UIImageView alloc] init];
          art.adjustsImageWhenAncestorFocused = YES;
          art.masksFocusEffectToContents = YES;
          [b addSubview:art];
          b.art = art;
        }
        art.hidden = NO;
        art.bounds = (CGRect){CGPointZero, f.size};
        art.center = CGPointMake(v.center.x - b.frame.origin.x, v.center.y - b.frame.origin.y);
        if (art.image != photo)
          art.image = photo;
        art.layer.contentsRect = v.layer.contentsRect;
        art.layer.cornerRadius = v.layer.cornerRadius;
        art.clipsToBounds = v.clipsToBounds;
        v.hidden = YES;
        b.layer.zPosition = j + .2;
        found = YES;
        break;
      }
    }
    if (!found) {
      art.hidden = YES;
      art.image = nil;
    }
  }
  if (sheet || _navigating)
    return;
  if (preferences) {
    if (creatingSettings)
      [self setNeedsFocusUpdate];
    return;
  }
  if (!systemTyping && !self.presentedViewController && _preferred &&
      (old != _preferred || (_preferred.selectedByModel && !_preferred.focused) ||
       ![[UIFocusSystem focusSystemForEnvironment:self].focusedItem isKindOfClass:MPFocusButton.class])) {
    _synchronizing = YES;
    UIFocusSystem *system = [UIFocusSystem focusSystemForEnvironment:self];
    [system requestFocusUpdateToEnvironment:self];
    [system updateFocusIfNeeded];
    _synchronizing = NO;
  }
}
@end

void mp_scene_stop(void) {
  recording = NO;
  if (!stage)
    return;
  if (stage.pressed) {
    int k = stage.pressed;
    stage.pressed = 0;
    app_key(k, 0, 0);
  }
  optionFrame = nil;
  settingsPage = nil;
  sheetData = nil;
  commitPreferences(stage);
  commitSheet(stage);
  commitOptions(stage);
  timelineUsed = NO;
  [timeline willMoveToParentViewController:nil];
  [timeline.view removeFromSuperview];
  [timeline removeFromParentViewController];
  timeline = nil;
  previousMenu = identity = nil;
  destinations = nil;
  ambientPhotos[0] = ambientPhotos[1] = nil;
  routePending = NO;
  canvas.hidden = YES;
  canvas.rootViewController = nil;
  canvas = nil;
  stage = nil;
  systemTyping = NO;
  [mp_origin_window() makeKeyWindow];
  remote_pad_reset();
}
void mp_scene_begin(void) {
  recording = NO;
  UIViewController *host = mp_origin_window().rootViewController;
  if (!host || !mp_origin_window().windowScene || !app_splash_done || app_away()) {
    if (stage)
      mp_scene_stop();
    return;
  }
  if (!stage) {
    stage = [MPStage new];
    canvas = [[UIWindow alloc] initWithWindowScene:mp_origin_window().windowScene];
    canvas.opaque = NO;
    canvas.backgroundColor = UIColor.clearColor;
    canvas.windowLevel = UIWindowLevelNormal + 1;
    canvas.rootViewController = stage;
    [canvas makeKeyAndVisible];
    remote_pad_reset();
  }
  if (!stage.page || routePending) {
    [stage beginPage];
    previousMenu = nil;
  }
  identity = @[];
  destinations = [NSMutableArray array];
  destination = -1;
  stage.view.backgroundColor = player_open() ? UIColor.clearColor : rgb(PAGE);
  groupingPoster = inPreview = NO;
  settingsPage = nil;
  sheetData = nil;
  timelineUsed = NO;
  recording = YES;
  optionFrame = nil;
  nodeCount = modalStart = bindCount = targetCount = 0;
  hole = CGRectZero;
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
}
void mp_scene_end(void) {
  if (!recording)
    return;
  recording = NO;
  [stage commit];
  finishTimeline();
  [CATransaction commit];
}
