#pragma once
#import <UIKit/UIKit.h>

@interface MPSheetController : UIViewController
- (void)display:(NSString *)title
       subtitle:(NSString *)subtitle
        choices:(NSArray<NSString *> *)choices
           menu:(BOOL)menu
        initial:(NSInteger)initial
         choose:(void (^)(int32_t))choose;
@end
