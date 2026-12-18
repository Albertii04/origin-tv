#pragma once
#import <UIKit/UIKit.h>

// Both targets render the same 5:3 tile from the bundled provider artwork.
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
static BOOL MPDrawPlatform(CGSize size, NSDictionary *item, CGContextRef context) {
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
          CGContextSaveGState(context);
          CGContextClipToRect(context, CGRectMake(start + margin, 0, side - 2 * margin, size.height));
          [icon drawInRect:CGRectMake(start, y, side, side)];
          CGContextRestoreGState(context);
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
          return YES;
        }
      }
      if ([code isEqual:@"dnp"]) {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        NSArray *colors = @[
          (id)ink(0x67eff5).CGColor, (id)ink(0x099fb4).CGColor, (id)ink(0x074f66).CGColor, (id)ink(0x042337).CGColor
        ];
        CGFloat stops[] = {0, .28, .62, 1};
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, stops);
        CGContextSaveGState(context);
        CGContextScaleCTM(context, 2.2, 1);
        CGPoint light = CGPointMake(0, size.height * 1.12);
        CGContextDrawRadialGradient(context, gradient, light, 0, light, size.height * 1.25,
                                    kCGGradientDrawsAfterEndLocation);
        CGContextRestoreGState(context);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
      }
      UIImage *logo = brand(item);
      if (logo) {
        CGFloat width = [code isEqual:@"amp"] ? .68 : .79;
        CGFloat factor = MIN(width * size.width / logo.size.width, .74 * size.height / logo.size.height);
        CGFloat w = logo.size.width * factor, h = logo.size.height * factor;
        [logo drawInRect:CGRectMake((size.width - w) / 2, (size.height - h) / 2, w, h)];
        return YES;
      }
    }
  return NO;
}
