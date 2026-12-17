#import <UIKit/UIKit.h>
#include "NativeScene.h"
#include "remote.h"
#include "core/audiolang.h"

extern UIViewController *mp_presenter(void);

void mp_title_audio(const char *type, const char *identifier) {
  UIViewController *owner = mp_presenter();
  if (!owner || owner.presentedViewController || !type || !identifier || !*identifier)
    return;
  NSString *kind = @(type), *titleID = @(identifier);
  NSString *current = @(audiolang_override(type, identifier));
  BOOL movie = [kind isEqual:@"movie"];
  UIAlertController *sheet = [UIAlertController
    alertControllerWithTitle:@"Idioma de audio"
    message:movie ? @"Solo para esta película" : @"Para todos los episodios de esta serie"
    preferredStyle:UIAlertControllerStyleActionSheet];
  NSArray *codes = @[@"", @"spa", @"eng"];
  NSArray *labels = @[@"Usar ajustes generales", @"Español · preferir castellano", @"Inglés"];
  for (NSUInteger i = 0; i < codes.count; ++i) {
    NSString *code = codes[i];
    NSString *text = [current isEqual:code] ? [@"✓  " stringByAppendingString:labels[i]] : labels[i];
    UIAlertAction *option = [UIAlertAction actionWithTitle:text style:UIAlertActionStyleDefault
      handler:^(UIAlertAction *action) {
        remote_pad_reset();
        audiolang_set_override(kind.UTF8String, titleID.UTF8String, code.UTF8String);
      }];
    [sheet addAction:option];
    if ([current isEqual:code])
      sheet.preferredAction = option;
  }
  [sheet addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
  remote_pad_reset();
  [owner presentViewController:sheet animated:!tv_reduce_motion() completion:nil];
}
