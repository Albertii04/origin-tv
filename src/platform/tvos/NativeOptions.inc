// Private UIKit child of MPStage. C supplies an immutable snapshot, never coordinates or callbacks
// into transient stream objects. Navigation continues through the same press/hold/release path.
@interface MPOptionFrame : NSObject
@property NSInteger mode, columns;
@property BOOL interactive;
@property CGFloat opacity, offset;
@property (copy) NSString *title, *subtitle, *text;
@property (strong) NSMutableDictionary<NSNumber *, NSMutableArray *> *groups;
@end
@implementation MPOptionFrame
@end
static MPOptionFrame *optionFrame;

static NSString *mpString(const char *text) { return text ? [NSString stringWithUTF8String:text] ?: @"" : @""; }
int mp_options(int mode, const char *title, const char *subtitle, int columns, int interactive, float opacity) {
  if (!drawing())
    return 0;
  optionFrame = [MPOptionFrame new];
  optionFrame.mode = mode;
  optionFrame.columns = MAX(1, columns);
  optionFrame.interactive = interactive;
  optionFrame.opacity = opacity;
  optionFrame.title = mpString(title);
  optionFrame.subtitle = mpString(subtitle);
  optionFrame.groups = [NSMutableDictionary dictionary];
  return 1;
}
void mp_option(int column, const char *label, const char *detail, int active, int marked, int enabled) {
  if (!optionFrame)
    return;
  NSMutableArray *lane = optionFrame.groups[@(column)];
  if (!lane)
    optionFrame.groups[@(column)] = lane = [NSMutableArray array];
  [lane addObject:@[ mpString(label), mpString(detail), @(active), @(marked), @(enabled) ]];
}
void mp_option_art(int column, unsigned texture, uint32_t swatch) {
  NSMutableArray *lane = optionFrame.groups[@(column)];
  if (lane.count)
    lane[lane.count - 1] = [lane.lastObject arrayByAddingObjectsFromArray:@[ @(texture), @(swatch) ]];
}
void mp_option_text(const char *text, float offset) {
  optionFrame.text = mpString(text);
  optionFrame.offset = offset;
}
@interface MPOptionController : UIViewController
@property (strong) UIView *shade;
@property (strong) UIVisualEffectView *surface;
@property (strong) UILabel *heading, *subtitle, *body;
@property (strong) NSMutableDictionary<NSNumber *, UIScrollView *> *lanes;
@property (strong) NSMutableDictionary<NSString *, MPFocusButton *> *cells;
@property (strong) MPOptionFrame *last;
@property (weak) MPFocusButton *choice;
@end
@implementation MPOptionController
- (void)loadView {
  _surface = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
  self.view = _surface;
  _shade = [UIView new];
  _shade.userInteractionEnabled = NO;
  _shade.layer.zPosition = 19999;
  _shade.backgroundColor = UIColor.blackColor;
  self.view.clipsToBounds = YES;
  self.view.layer.cornerRadius = 38;
  self.view.layer.cornerCurve = kCACornerCurveContinuous;
  self.view.layer.borderWidth = 1;
  self.view.layer.borderColor = [UIColor colorWithWhite:1 alpha:.14].CGColor;
  self.view.layer.zPosition = 20000;
  self.view.accessibilityViewIsModal = YES;
  _surface.contentView.backgroundColor = [UIColor colorWithWhite:.035 alpha:.64];
  _heading = [UILabel new];
  _heading.font = [UIFont systemFontOfSize:38 weight:UIFontWeightBold];
  _heading.adjustsFontSizeToFitWidth = YES;
  _heading.minimumScaleFactor = .6;
  _subtitle = [UILabel new];
  _subtitle.font = [UIFont systemFontOfSize:25 weight:UIFontWeightMedium];
  _subtitle.textColor = UIColor.secondaryLabelColor;
  _lanes = [NSMutableDictionary dictionary];
  _cells = [NSMutableDictionary dictionary];
  [_surface.contentView addSubview:_heading];
  [_surface.contentView addSubview:_subtitle];
}
- (NSArray *)preferredFocusEnvironments {
  return _choice ? @[ _choice ] : [super preferredFocusEnvironments];
}
- (MPFocusButton *)show:(MPOptionFrame *)model {
  self.view.alpha = MIN(1, MAX(.04, model.opacity));
  self.view.userInteractionEnabled = model.interactive;
  _shade.frame = self.view.superview.bounds;
  _shade.alpha = (model.mode == MP_PLAYBACK ? .14 : .48) * self.view.alpha;
  if (_last && model.mode == _last.mode && model.interactive == _last.interactive && model.columns == _last.columns &&
      [model.title isEqual:_last.title] && [model.subtitle isEqual:_last.subtitle] &&
      (!model.text || ([model.text isEqual:_last.text] && model.offset == _last.offset)) &&
      [model.groups isEqual:_last.groups])
    return model.interactive ? _choice : nil;
  BOOL sheet = model.mode != MP_PLAYBACK;
  BOOL tabs = [model.groups[@(-1)] count] > 0;
  BOOL horizontal = [model.groups[@(-2)] count] > 0;
  BOOL episodes = [model.groups[@(-2)].firstObject count] > 5 && ![model.groups[@(-2)].firstObject[6] unsignedIntValue];
  CGFloat width = sheet ? 975 : horizontal || model.columns > 1 ? 1776 : 990;
  CGFloat height = sheet ? 976 : episodes ? 570 : horizontal ? 442 : 650;
  BOOL compact = horizontal && !episodes && !tabs && model.groups[@(-2)].count <= 4;
  if (compact) {
    width = MAX(530, 82 + model.groups[@(-2)].count * 304);
    height = 305;
  }
  self.view.frame = CGRectMake(1920 - width - (sheet ? 48 : 72), sheet ? 52 : 842 - height, width, height);
  _heading.text = model.title;
  _subtitle.text = model.subtitle;
  _heading.frame = CGRectMake(45, 29, width - 90, 53);
  _subtitle.frame = CGRectMake(46, 85, width - 92, 35);
  CGFloat top = model.subtitle.length ? 125 : 89;
  for (UIScrollView *lane in _lanes.allValues)
    lane.hidden = YES;
  NSMutableSet *unused = [NSMutableSet setWithArray:_cells.allKeys];
  _choice = nil;
  MPFocusButton *first = nil;
  for (NSInteger c = -1; c < model.columns; c++) {
    NSInteger slot = horizontal && c == 0 ? -2 : c;
    NSArray *rows = model.groups[@(slot)];
    if (!rows.count)
      continue;
    BOOL across = slot < 0;
    UIScrollView *lane = _lanes[@(slot)];
    if (!lane) {
      lane = [UIScrollView new];
      lane.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
      lane.showsHorizontalScrollIndicator = NO;
      lane.showsVerticalScrollIndicator = NO;
      lane.scrollEnabled = NO;
      _lanes[@(slot)] = lane;
      [_surface.contentView addSubview:lane];
    }
    lane.hidden = NO;
    CGFloat cw = across ? width - 48 : (width - 48) / model.columns;
    CGFloat y = top + (slot != -1 && tabs ? 92 : 0);
    lane.frame = CGRectMake(24 + MAX(0, c) * cw, y, cw, slot == -1 ? 92 : height - y - 18);
    CGFloat pos = 16;
    CGRect aim = CGRectNull;
    for (NSUInteger i = 0; i < rows.count; i++) {
      NSArray *item = rows[i];
      NSString *name = item[0], *detail = item[1];
      BOOL active = [item[2] boolValue], marked = [item[3] boolValue], enabled = [item[4] boolValue];
      NSString *key = [NSString stringWithFormat:@"%ld/%lu", (long)slot, (unsigned long)i];
      MPFocusButton *cell = _cells[key];
      if (!cell) {
        cell = [MPFocusButton buttonWithType:UIButtonTypeCustom];
        cell.playerKind = 30;
        cell.layer.cornerRadius = 21;
        cell.layer.cornerCurve = kCACornerCurveContinuous;
        cell.clipsToBounds = YES;
        cell.isAccessibilityElement = YES;
        [lane addSubview:cell];
        _cells[key] = cell;
      }
      [unused removeObject:key];
      BOOL changed = cell.selectedByModel != active;
      cell.selectedByModel = active;
      cell.userInteractionEnabled = enabled && model.interactive;
      cell.accessibilityLabel = detail.length ? [name stringByAppendingFormat:@". %@", detail] : name;
      cell.accessibilityTraits = (enabled ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText) |
                                 (marked ? UIAccessibilityTraitSelected : 0);
      UIFont *font = [UIFont systemFontOfSize:model.columns > 2 ? 23 : 26 weight:UIFontWeightSemibold];
      CGFloat w = across ? MIN(570, MAX(slot == -1 ? 116 : 226,
                                        78 + ceil([name sizeWithAttributes:@{NSFontAttributeName : font}].width)))
                         : cw - 32;
      if (compact)
        w = 290;
      if (episodes && slot == -2)
        w = 390;
      CGFloat h = slot == -1   ? 60
                  : slot == -2 ? lane.bounds.size.height - 32
                  : enabled    ? (detail.length ? 116 : 74)
                               : 58;
      if (!across && detail.length && model.columns == 1) {
        CGFloat lines = [detail boundingRectWithSize:CGSizeMake(w - 64, 178)
                                             options:NSStringDrawingUsesLineFragmentOrigin
                                          attributes:@{NSFontAttributeName : [UIFont systemFontOfSize:22]}
                                             context:nil]
                            .size.height;
        h = MAX(112, MIN(254, 78 + ceil(lines)));
      }
      cell.frame = CGRectMake(across ? pos : 16, across ? 16 : pos, w, h);
      pos += (across ? w : h) + 14;
      NSString *face = [NSString
          stringWithFormat:@"%@/%d/%d/%d/%ld", cell.accessibilityLabel, active, marked, enabled, (long)model.columns];
      face = [face stringByAppendingFormat:@"/%ld", (long)model.mode];
      if (item.count > 5)
        face = [face stringByAppendingFormat:@"/%@/%@", item[5], item[6]];
      if (changed || ![face isEqual:cell.faceKey]) {
        cell.faceKey = face;
        UIButtonConfiguration *style = [UIButtonConfiguration filledButtonConfiguration];
        style.cornerStyle =
            slot == -1 ? UIButtonConfigurationCornerStyleCapsule : UIButtonConfigurationCornerStyleFixed;
        style.background.cornerRadius = 21;
        style.baseBackgroundColor = active    ? UIColor.whiteColor
                                    : enabled ? [UIColor colorWithWhite:1 alpha:marked ? .22 : .09]
                                              : UIColor.clearColor;
        style.baseForegroundColor = active ? UIColor.blackColor : UIColor.whiteColor;
        style.contentInsets = NSDirectionalEdgeInsetsMake(5, 18, 5, 18);
        style.attributedTitle =
            [[NSAttributedString alloc] initWithString:name attributes:@{NSFontAttributeName : font}];
        if (detail.length) {
          style.attributedSubtitle =
              [[NSAttributedString alloc] initWithString:detail
                                              attributes:@{NSFontAttributeName : [UIFont systemFontOfSize:22]}];
          style.titlePadding = 6;
          style.subtitleLineBreakMode = NSLineBreakByWordWrapping;
        }
        style.titleAlignment =
            across ? UIButtonConfigurationTitleAlignmentCenter : UIButtonConfigurationTitleAlignmentLeading;
        MPBitmap *bitmap = item.count > 5 ? textures[item[5]] : nil;
        uint32_t swatch = item.count > 5 ? [item[6] unsignedIntValue] : 0;
        if (bitmap) {
          style.image = [photo(bitmap) imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
          style.imagePlacement = NSDirectionalRectEdgeTop;
          style.imagePadding = 9;
          if (marked)
            style.title = [@"✓ " stringByAppendingString:name];
        } else if (marked) {
          style.image = [UIImage systemImageNamed:@"checkmark.circle.fill"
                                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20]];
          style.imagePadding = 10;
        }
        cell.contentHorizontalAlignment =
            across ? UIControlContentHorizontalAlignmentCenter : UIControlContentHorizontalAlignmentLeading;
        style.background.strokeColor = swatch ? rgb(swatch) : nil;
        style.background.strokeWidth = swatch ? 5 : 0;
        BOOL source = sheet && slot == 0;
        if (source) {
          style.attributedTitle = nil;
          style.attributedSubtitle = nil;
          style.image = nil;
        }
        cell.configuration = style;
        if (source) {
          if (!cell.source) {
            cell.source = [[MPMediaBlock alloc] initWithFrame:cell.bounds];
            cell.source.userInteractionEnabled = NO;
            cell.source.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [cell addSubview:cell.source];
          }
          [cell.source display:4
                         parts:@[ marked ? [@"✓ " stringByAppendingString:name] : name, detail ]
                       artwork:nil
                         value:active];
        }
        cell.source.hidden = !source;
        cell.titleLabel.numberOfLines = across ? 2 : 1;
        cell.subtitleLabel.numberOfLines = bitmap ? 3 : 6;
        cell.titleLabel.adjustsFontSizeToFitWidth = YES;
        cell.titleLabel.minimumScaleFactor = .7;
      }
      if (enabled && !first)
        first = cell;
      if (active && enabled) {
        _choice = cell;
        aim = cell.frame;
      } else if (marked && CGRectIsNull(aim))
        aim = cell.frame;
    }
    lane.contentSize = across ? CGSizeMake(pos + 2, lane.bounds.size.height) : CGSizeMake(cw, pos + 2);
    if (!CGRectIsNull(aim)) {
      [lane scrollRectToVisible:CGRectInset(aim, -12, -12)
                       animated:_last != nil && !UIAccessibilityIsReduceMotionEnabled()];
    }
  }
  for (NSString *key in unused) {
    [_cells[key] removeFromSuperview];
    [_cells removeObjectForKey:key];
  }
  if (model.text.length) {
    if (!_body) {
      _body = [UILabel new];
      _body.numberOfLines = 0;
      _body.font = [UIFont systemFontOfSize:26];
      UIView *clip = [UIView new];
      clip.clipsToBounds = YES;
      [clip addSubview:_body];
      [_surface.contentView addSubview:clip];
    }
    _body.text = model.text;
    _body.hidden = NO;
    CGFloat h = [_body sizeThatFits:CGSizeMake(width - 96, CGFLOAT_MAX)].height;
    _body.superview.frame = CGRectMake(48, top + 18, width - 96, height - top - 42);
    _body.frame = CGRectMake(0, -MIN(model.offset, MAX(0, h - height + top + 42)), width - 96, h);
  } else
    _body.hidden = YES;
  if (!_choice)
    _choice = first;
  _last = model;
  return model.interactive ? _choice : nil;
}
@end

static MPFocusButton *commitOptions(MPStage *owner) {
  static MPOptionController *panel;
  if (!optionFrame) {
    if (panel) {
      if (owner.pressed && panel.choice.focused) {
        int key = owner.pressed;
        owner.pressed = 0;
        dispatch_async(dispatch_get_main_queue(), ^{
          app_key(key, 0, 0);
        });
      }
      [panel willMoveToParentViewController:nil];
      [panel.shade removeFromSuperview];
      [panel.view removeFromSuperview];
      [panel removeFromParentViewController];
      panel = nil;
    }
    return nil;
  }
  if (!panel) {
    panel = [MPOptionController new];
    [owner addChildViewController:panel];
    [owner.view addSubview:panel.view];
    [owner.view addSubview:panel.shade];
    [panel didMoveToParentViewController:owner];
  }
  return [panel show:optionFrame];
}
