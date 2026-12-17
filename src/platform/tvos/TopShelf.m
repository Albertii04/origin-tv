// Pass only the current profile's display metadata to the extension. Resolve
// actions against the live library here, never from a stream URL in a link.
#import <UIKit/UIKit.h>
#include "NativeScene.h"
#include "core/app.h"
#include "core/best.h"
#include "core/prof.h"
#include "core/store.h"
#include "core/stremio.h"
#include "screens/player.h"
#include "screens/saver.h"
#include "screens/welcome.h"

extern int board_saver_items(Item *, int);
extern UIViewController *mp_presenter(void);

@interface MPShelfPublisher : NSObject
+ (NSString *)token:(NSString *)identity;
+ (void)publish:(NSArray *)cards watching:(BOOL)watching;
@end

static NSString *pending;
static BOOL play;
static double expires;
static double nextUpdate;

void mp_shelf_link(const char *text) {
  if (!text || strlen(text) > 160)
    return;
  NSURL *url = [NSURL URLWithString:@(text)];
  NSString *scheme = [NSBundle.mainBundle objectForInfoDictionaryKey:@"MPGCShelfScheme"];
  if (![url.scheme isEqual:scheme] || (![url.host isEqual:@"play"] && ![url.host isEqual:@"detail"]) ||
      url.query || url.fragment || url.user || url.password || url.port || url.pathComponents.count != 2)
    return;
  NSString *token = url.lastPathComponent;
  if (token.length != 32 || [token rangeOfCharacterFromSet:
        [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"].invertedSet].location != NSNotFound)
    return;
  pending = token;
  play = [url.host isEqual:@"play"];
  expires = CACurrentMediaTime() + 30;
  nextUpdate = 0;
}

// Cold starts can deliver the launch URL before SDL has enabled drop events.
@interface MPShelfLaunch : NSObject
@end
@implementation MPShelfLaunch
+ (void)load {
  [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(launch:)
                                             name:UIApplicationDidFinishLaunchingNotification object:nil];
}
+ (void)launch:(NSNotification *)note {
  NSURL *url = note.userInfo[UIApplicationLaunchOptionsURLKey];
  if ([url isKindOfClass:NSURL.class])
    mp_shelf_link(url.absoluteString.UTF8String);
}
@end

static BOOL allowed(void) {
  if (!strcmp(store_get("mpTopShelf", "true"), "false") || SCR == SCR_LOGIN)
    return NO;
  int active = prof_current();
  if (!active)
    return prof_count() == 0;
  NvProfile p;
  for (int i = 0; i < prof_count(); ++i)
    if (prof_get(i, &p) && p.index == active)
      return !p.pin;
  return NO;
}

void mp_shelf_tick(void) {
  static int lastProfile = -1;
  static unsigned version, serial;
  static BOOL enabled;
  double now = CACurrentMediaTime();
  if (pending && now > expires)
    pending = nil;
  if (now < nextUpdate && lastProfile == prof_current() && serial == store_serial() && version == lib_version())
    return;
  BOOL show = allowed();
  serial = store_serial();
  if (show == enabled && now < nextUpdate && lastProfile == prof_current() && version == lib_version())
    return;
  lastProfile = prof_current();
  version = lib_version();
  enabled = show;
  nextUpdate = now + (pending ? 0.5 : 12);
  if (!show) {
    pending = nil;
    [MPShelfPublisher publish:@[] watching:NO];
    return;
  }

  ItemList list = {0};
  BOOL watching = lib_cw_items(&list) > 0;
  Item featured[12];
  int count = watching ? MIN(12, list.n) : board_saver_items(featured, 12);
  if (!count)
    nextUpdate = now + 1;
  NSMutableArray *cards = [NSMutableArray array];
  Item selected = {0};
  for (int i = 0; i < count; ++i) {
    const Item *it = watching ? &list.items[i] : &featured[i];
    if (!it->id[0] || !it->name[0] || sb_is_channel(it) || (!watching && it->cw))
      continue;
    NSString *token = [MPShelfPublisher token:[NSString stringWithFormat:@"%s/%d/%s/%s/%s",
       sb_user_id(), lastProfile, it->type, it->id, watching ? it->videoId : ""]];
    char bg[1024] = {0};
    sb_bg_card(it, bg, sizeof bg);
    NSString *name = @(it->name);
    if (it->up && it->upSe > 0 && it->upEp > 0)
      name = [name stringByAppendingFormat:@" · T%d E%d", it->upSe, it->upEp];
    [cards addObject:@{@"token":token, @"id":@(it->id), @"title":name, @"image":@(bg),
                       @"pct":@(watching && isfinite(it->progress) ? (int)lround(it->progress * 100) : 0)}];
    if ([token isEqual:pending])
      selected = *it;
  }
  itemlist_clear(&list);
  [MPShelfPublisher publish:cards watching:watching];

  if (!pending || !selected.id[0] || app_overlay || player_open() || welcome_is_open() ||
      mp_presenter().presentedViewController)
    return;
  pending = nil;
  saver_stop();
  app_touch();
  topnav_leave();
  if (play && best_on() && (*selected.videoId || !strcmp(selected.type, "movie"))) {
    player_choose_best(selected.type, selected.id, *selected.videoId ? selected.videoId : selected.id);
    return;
  }
  if (play && selected.cw && !selected.up) {
    Stream stream;
    if (sb_resume_stream(selected.id, selected.videoId, &stream)) {
      app_play_auto(&stream, selected.type, selected.id, selected.videoId, 0);
      return;
    }
  }
  DetailParams detail = {0};
  detail.it = selected;
  detail.openStreams = play;
  app_go(SCR_DETAIL, &detail, 0);
}
