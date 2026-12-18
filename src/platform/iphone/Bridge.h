#import <UIKit/UIKit.h>
#import "../tvos/MPGCData.h"
#import "../../core/sbengine.h"
const sbe_api *sbe_get(void);
void *mpgc_ace_start(const char *, const char *, int);
int mp_warp_active(void);
int mpgc_ace_status(void *);
void mpgc_ace_stop(void *);
UIImage * _Nullable MPPhoneBadge(NSString * _Nonnull code);
@interface PhoneSurface : UIView
@property(nonatomic) BOOL onDemand;
- (void)openURL:(NSURL *)url resume:(double)seconds language:(NSString *)language;
- (void)command:(NSString *)text;
- (double)number:(NSString *)key;
- (NSString *)text:(NSString *)key;
- (void)stop;
@end

@interface MPLaunchHost : UIView
@end
#include "Selector.h"
#include "core/AppleBuffer.h"
