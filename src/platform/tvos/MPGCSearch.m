// UIKit owns text input, dictation and remote focus. Origin still owns its asynchronous search.
#import "MPGCSearch.h"
#include "MPGCBoard.h"
#include "core/app.h"
#include "core/keys.h"
#include "core/stremio.h"
#include "screens/player.h"
#include "screens/search.h"
#import <UIKit/UIKit.h>
extern UIViewController *mp_presenter(void);

@interface MPResultGridController : UIViewController
- (void)display:(NSArray *)rows status:(NSString *)status reset:(BOOL)reset select:(void (^)(NSDictionary *))select;
@end

@interface MPResults : UIViewController <UISearchResultsUpdating>
@property (nonatomic, strong) MPResultGridController *grid;
@property (nonatomic, copy) NSString *status;
@property (nonatomic, assign) BOOL reset;
@property (nonatomic, copy) NSArray *items;
@property (nonatomic, copy) NSString *query;
@property (nonatomic, copy) MPFindSource source;
@property (nonatomic, copy) MPFindSelect selectItem;
@property (nonatomic, strong) NSDictionary *picked;
@property (nonatomic, weak) UISearchController *search;
@property (nonatomic, copy) NSArray *previous;
@property (nonatomic, assign) double nextRefresh;
@property (nonatomic, assign) NSInteger scope;
@end
static UINavigationController *host;
static MPResults *current;
static NSInteger initialScope;
void mpgc_search_from(int tab) { initialScope = tab == NAV_MOVIES ? 1 : tab == NAV_SHOWS ? 2 : 0; }
@implementation MPResults
- (void)viewDidLoad {
  [super viewDidLoad];
  _grid = [MPResultGridController new];
  [self addChildViewController:_grid];
  _grid.view.frame = self.view.bounds;
  _grid.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [self.view addSubview:_grid.view];
  [_grid didMoveToParentViewController:self];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)controller {
  NSString *q = [controller.searchBar.text ?: @""
      stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  NSInteger scope = controller.searchBar.selectedScopeButtonIndex;
  if ([q isEqual:_query] && scope == _scope)
    return;
  [self loadViewIfNeeded];
  _scope = scope;
  _query = q;
  _previous = nil;
  _nextRefresh = 0;
  if (!_source) {
    initialScope = scope;
    search_set_live_only(scope == 3);
    if (strcmp(search_query(), q.UTF8String))
      search_set_query(q.UTF8String);
  }
  _items = @[];
  _reset = YES;
  [self refresh];
}
- (void)refresh {
  if (!_query || _picked)
    return;
  NSInteger scope = _search.searchBar.selectedScopeButtonIndex;
  if (scope != _scope) {
    [self updateSearchResultsForSearchController:_search];
    return;
  }
  if (app_now() < _nextRefresh)
    return;
  _nextRefresh = app_now() + .18;
  BOOL changed = _reset;
  if (_source) {
    NSArray *found = _source(_query);
    if (![_items isEqual:found]) {
      _items = found;
      changed = YES;
    }
  } else {
    const ItemList *list = search_results();
    NSMutableArray *keys = [NSMutableArray array];
    NSMutableIndexSet *matched = [NSMutableIndexSet indexSet];
    for (int i = 0; _query.length && i < list->n; i++) {
      const Item *it = &list->items[i];
      if ((_scope == 1 && strcmp(it->type, "movie")) || (_scope == 2 && strcmp(it->type, "series")))
        continue;
      [matched addIndex:i];
      [keys addObject:@[ @(it->type), @(it->id), @(it->name), @(it->poster) ]];
    }
    if (![_previous isEqual:keys]) {
      _previous = keys;
      NSMutableArray *rows = [NSMutableArray array];
      [matched enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) {
        const Item *it = &list->items[i];
        char poster[1024] = {0};
        sb_poster_of(it, poster, sizeof poster);
        [rows addObject:@{
          @"name" : @(it->name),
          @"type" : @(it->type),
          @"id" : @(it->id),
          @"poster" : @(poster),
          @"item" : [NSData dataWithBytes:it length:sizeof *it]
        }];
      }];
      _items = rows;
      changed = YES;
    }
  }
  NSString *status = _items.count                  ? @""
                     : !_query.length              ? @"Escribe o usa el dictado"
                     : !_source && search_busy()   ? @"Buscando…"
                     : !_source && search_failed() ? @"No se pudo completar la búsqueda"
                                                   : @"Sin resultados";
  if (!changed && [status isEqual:_status])
    return;
  _status = status;
  __weak MPResults *weakSelf = self;
  [_grid display:_items ?: @[]
          status:status
           reset:_reset
          select:^(NSDictionary *entry) {
            MPResults *owner = weakSelf;
            if (!owner || current != owner || owner.picked || ![owner.items containsObject:entry])
              return;
            owner.picked = entry;
            [host dismissViewControllerAnimated:YES completion:nil];
          }];
  _reset = NO;
}
@end

void mp_find(NSString *title, NSString *query, MPFindSource source, MPFindSelect select) {
  if (current || !mp_presenter().view.window || mp_presenter().presentedViewController)
    return;
  current = [MPResults new];
  current.source = source;
  current.selectItem = select;
  UISearchController *search = [[UISearchController alloc] initWithSearchResultsController:current];
  current.search = search;
  search.obscuresBackgroundDuringPresentation = NO;
  search.searchBar.placeholder = title;
  if (!source) {
    search.searchBar.scopeButtonTitles = @[ @"Todo", @"Películas", @"Series", @"TV en directo" ];
    search.searchBar.selectedScopeButtonIndex = search_live_only() ? 3 : initialScope;
    search.searchBar.showsScopeBar = YES;
  }
  search.searchBar.text = query ?: @"";
  search.searchResultsUpdater = current;
  UISearchContainerViewController *container =
      [[UISearchContainerViewController alloc] initWithSearchController:search];
  host = [[UINavigationController alloc] initWithRootViewController:container];
  host.navigationBarHidden = YES;
  host.modalPresentationStyle = UIModalPresentationFullScreen;
  [mp_presenter() presentViewController:host animated:YES completion:nil];
  [current updateSearchResultsForSearchController:search];
}

void mp_find_tick(void) {
  if (current) {
    if (host.presentingViewController || host.isBeingPresented) {
      [current refresh];
      return;
    }
    MPResults *done = current;
    current = nil;
    host = nil;
    if (done.picked)
      done.selectItem(done.picked);
    else if (!done.source && SCR == SCR_SEARCH) {
      app_color_key(K_GREEN);
      if (SCR == SCR_SEARCH) {
        topnav_switch(NAV_HOME);
        topnav_leave();
      }
    }
    return;
  }
  if (SCR == SCR_SEARCH && !app_overlay && !player_open()) {
    mp_find(@"Buscar películas, series y canales", @(search_query()), nil, ^(NSDictionary *entry) {
      Item item = {0};
      [entry[@"item"] getBytes:&item length:sizeof item];
      app_open_item(&item);
    });
  }
}
