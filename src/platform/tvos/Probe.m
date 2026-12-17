#import <Foundation/Foundation.h>
#include "Probe.h"

// Only loopback URLs produced by the running engine enter this path. Replies from an
// earlier title or an expired slot cannot affect the current selection.
static NSURLSessionDataTask *requests[MP_PROBES];
static unsigned generations[MP_PROBES];
static int result[MP_PROBES];

void mp_sample_cancel(int slot) {
  ++generations[slot];
  [requests[slot] cancel];
  requests[slot] = nil;
  result[slot] = MP_WAIT;
}

int mp_sample_result(int slot) { return result[slot]; }

void mp_sample_start(int slot, const char *url, const char *primary, const char *fallback) {
  mp_sample_cancel(slot);
  unsigned generation = generations[slot];
  NSURL *local = [NSURL URLWithString:@(url)];
  if (![local.scheme isEqual:@"http"] ||
      !([local.host isEqual:@"127.0.0.1"] || [local.host isEqual:@"localhost"] ||
        [local.host isEqual:@"::1"] || [local.host isEqual:@"[::1]"]) || !local.port) {
    result[slot] = MP_UNAVAILABLE;
    return;
  }
  static NSURLSession *session;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForResource = 7;
    config.HTTPShouldSetCookies = NO;
    config.URLCache = nil;
    session = [NSURLSession sessionWithConfiguration:config];
  });
  NSString *wanted = @(primary), *second = @(fallback);
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:local];
  [request setValue:@"bytes=0-131071" forHTTPHeaderField:@"Range"];
  requests[slot] = [session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
    int answer = MP_UNAVAILABLE;
    if (!error && [(NSHTTPURLResponse *)response statusCode] == 206 && data.length >= 1024 && data.length <= 131072)
      answer = mp_sample_tracks(data.bytes, (long)data.length, wanted.UTF8String, second.UTF8String);
    dispatch_async(dispatch_get_main_queue(), ^{
      if (generations[slot] == generation) {
        requests[slot] = nil;
        result[slot] = answer;
      }
    });
  }];
  [requests[slot] resume];
}
