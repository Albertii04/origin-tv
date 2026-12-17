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

@interface MPResultCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *art;
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) NSURLSessionDataTask *download;
@end
@implementation MPResultCell
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) {
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    _art = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 208, 302)];
    _art.adjustsImageWhenAncestorFocused = YES;
    _art.contentMode = UIViewContentModeScaleAspectFill;
    _art.clipsToBounds = YES;
    _art.layer.cornerRadius = 15;
    _art.layer.cornerCurve = kCACornerCurveContinuous;
    _art.backgroundColor = [UIColor colorWithWhite:1 alpha:.12];
    [self.contentView addSubview:_art];
    _label = [[UILabel alloc] initWithFrame:CGRectMake(-5, 323, 218, 64)];
    _label.font = [UIFont systemFontOfSize:24 weight:UIFontWeightMedium];
    _label.numberOfLines = 2;
    _label.textAlignment = NSTextAlignmentCenter;
    [self.contentView addSubview:_label];
  }
  return self;
}
- (void)prepareForReuse {
  [super prepareForReuse];
  [_download cancel];
  _download = nil;
  _art.image = nil;
}
- (void)configure:(NSDictionary *)entry {
  NSString *title = entry[@"name"] ?: @"";
  BOOL channel = entry[@"sources"] != nil || [entry[@"type"] isEqual:@"tv"];
  if ([entry[@"station"] length])
    title = [title stringByAppendingFormat:@" · %@", entry[@"station"]];
  _label.text = title;
  self.accessibilityLabel = title;
  _art.contentMode = UIViewContentModeCenter;
  _art.image = [UIImage systemImageNamed:channel ? @"tv" : @"film"];
  NSURL *url = [NSURL URLWithString:entry[@"poster"] ?: entry[@"logo"] ?: @""];
  if (![url.scheme.lowercaseString isEqual:@"https"])
    return;
  __weak MPResultCell *weakSelf = self;
  _download = [NSURLSession.sharedSession dataTaskWithURL:url
                                        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                                          if (error || !data.length)
                                            return;
                                          UIImage *image = [UIImage imageWithData:data];
                                          if (!image)
                                            return;
                                          dispatch_async(dispatch_get_main_queue(), ^{
                                            MPResultCell *cell = weakSelf;
                                            if (![cell.download.originalRequest.URL isEqual:url])
                                              return;
                                            cell.art.contentMode = channel ? UIViewContentModeScaleAspectFit
                                                                           : UIViewContentModeScaleAspectFill;
                                            cell.art.image = image;
                                          });
                                        }];
  [_download resume];
}
@end

@interface MPResults : UIViewController <UISearchResultsUpdating, UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) UICollectionView *grid;
@property (nonatomic, strong) UILabel *status;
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
  UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
  layout.itemSize = CGSizeMake(208, 390);
  layout.minimumInteritemSpacing = 32;
  layout.minimumLineSpacing = 44;
  layout.sectionInset = UIEdgeInsetsMake(46, 45, 54, 45);
  _grid = [[UICollectionView alloc] initWithFrame:self.view.bounds collectionViewLayout:layout];
  _grid.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  _grid.backgroundColor = UIColor.clearColor;
  [_grid registerClass:MPResultCell.class forCellWithReuseIdentifier:@"poster"];
  _grid.dataSource = self;
  _grid.delegate = self;
  [self.view addSubview:_grid];
  _status = [[UILabel alloc] initWithFrame:CGRectMake(0, 54, self.view.bounds.size.width, 60)];
  _status.autoresizingMask = UIViewAutoresizingFlexibleWidth;
  _status.font = [UIFont systemFontOfSize:30 weight:UIFontWeightMedium];
  _status.textColor = UIColor.secondaryLabelColor;
  _status.textAlignment = NSTextAlignmentCenter;
  [self.view addSubview:_status];
}
- (NSInteger)collectionView:(UICollectionView *)view numberOfItemsInSection:(NSInteger)section {
  return _items.count;
}
- (UICollectionViewCell *)collectionView:(UICollectionView *)view cellForItemAtIndexPath:(NSIndexPath *)path {
  MPResultCell *cell = [view dequeueReusableCellWithReuseIdentifier:@"poster" forIndexPath:path];
  [cell configure:_items[path.item]];
  return cell;
}
- (void)collectionView:(UICollectionView *)view didSelectItemAtIndexPath:(NSIndexPath *)path {
  if (_picked || path.item >= _items.count)
    return;
  _picked = _items[path.item];
  [host dismissViewControllerAnimated:YES completion:nil];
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
  [_grid reloadData];
  [_grid setContentOffset:CGPointZero animated:NO];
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
  if (_source) {
    NSArray *found = _source(_query);
    if (![_items isEqual:found]) {
      _items = found;
      [_grid reloadData];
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
          @"poster" : @(poster),
          @"item" : [NSData dataWithBytes:it length:sizeof *it]
        }];
      }];
      _items = rows;
      [_grid reloadData];
    }
  }
  _status.text = _items.count                  ? nil
                 : !_query.length              ? @"Escribe o usa el dictado"
                 : !_source && search_busy()   ? @"Buscando…"
                 : !_source && search_failed() ? @"No se pudo completar la búsqueda"
                                               : @"Sin resultados";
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
