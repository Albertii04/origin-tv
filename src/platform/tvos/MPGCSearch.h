#pragma once
#import <Foundation/Foundation.h>

typedef NSArray * (^MPFindSource)(NSString *);
typedef void (^MPFindSelect)(NSDictionary *);
void mp_find(NSString *title, NSString *query, MPFindSource source, MPFindSelect select);
void mp_find_tick(void);
